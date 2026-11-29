-- Checks 20261130001_servant_visit_activity on a database with at least one
-- child, one servant and one admin. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_servant uuid;
  v_admin   uuid;
  v_child   uuid;
  -- Far from real data: Saturdays 2031-03-08 and 2031-03-15.
  v_sat     date := date '2031-03-08';
  v_sat2    date := date '2031-03-15';
  v_a       uuid;
  v_b       uuid;
  v_count   int;

  -- Marks of the servant on one Saturday.
  v_q constant text :=
    'select count(*) from public.servant_attendances
      where servant_id = $1 and activity_type = ''visit'' and date = $2';
begin
  select id into v_servant from public.profiles
   where role::text = 'servant' and is_active
     and not coalesce(is_hidden, false) limit 1;
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_child from public.children limit 1;
  assert v_servant is not null and v_admin is not null and v_child is not null,
    'needs a servant, an admin and a child';
  assert extract(dow from v_sat) = 6, 'v_sat is not a Saturday';

  assert public.visit_saturday(v_sat - 6) = v_sat, 'Sunday goes to its Saturday';
  assert public.visit_saturday(v_sat) = v_sat, 'Saturday stays';
  assert public.visit_saturday(v_sat + 1) = v_sat2, 'next Sunday moves on';
  assert not exists (select 1 from public.servant_attendances
                      where activity_type = 'mass'), 'old mass marks remain';

  -- One automatic mark for a week, however many visits.
  insert into public.child_visit_logs (child_id, visit_type, visit_date, recorded_by)
  values (v_child, 'phone', v_sat - 6, v_servant) returning id into v_a;
  execute v_q into v_count using v_servant, v_sat;
  assert v_count = 1, 'a visit makes a mark';
  assert (select from_visit_log from public.servant_attendances
           where servant_id = v_servant and activity_type = 'visit'
             and date = v_sat), 'the mark is automatic';
  insert into public.child_visit_logs (child_id, visit_type, visit_date, recorded_by)
  values (v_child, 'home', v_sat, v_servant) returning id into v_b;
  execute v_q into v_count using v_servant, v_sat;
  assert v_count = 1, 'two visits, one mark';

  -- The mark stays while one visit is left, then goes.
  delete from public.child_visit_logs where id = v_a;
  execute v_q into v_count using v_servant, v_sat;
  assert v_count = 1, 'kept while a visit remains';

  -- Moving the visit to the next week moves the mark.
  update public.child_visit_logs set visit_date = v_sat + 2 where id = v_b;
  execute v_q into v_count using v_servant, v_sat;
  assert v_count = 0, 'old week cleared';
  execute v_q into v_count using v_servant, v_sat2;
  assert v_count = 1, 'new week marked';

  -- A mark the admin removed stays off when only the notes change.
  delete from public.servant_attendances
   where servant_id = v_servant and activity_type = 'visit' and date = v_sat2;
  update public.child_visit_logs set notes = 'x', visit_date = visit_date
   where id = v_b;
  execute v_q into v_count using v_servant, v_sat2;
  assert v_count = 0, 'notes do not bring the mark back';

  -- A mark the admin ticked is never taken away by the visit log.
  delete from public.child_visit_logs where id = v_b;
  insert into public.servant_attendances (servant_id, activity_type, date, recorded_by)
  values (v_servant, 'visit', v_sat, v_admin);
  insert into public.child_visit_logs (child_id, visit_type, visit_date, recorded_by)
  values (v_child, 'phone', v_sat - 1, v_servant) returning id into v_a;
  delete from public.child_visit_logs where id = v_a;
  execute v_q into v_count using v_servant, v_sat;
  assert v_count = 1, 'the admin tick survives';

  -- An admin's visit marks nobody.
  insert into public.child_visit_logs (child_id, visit_type, visit_date, recorded_by)
  values (v_child, 'phone', v_sat, v_admin);
  execute v_q into v_count using v_admin, v_sat;
  assert v_count = 0, 'admin visits are ignored';

  -- An old app's قداس save is still accepted, and not counted.
  insert into public.servant_attendances (servant_id, activity_type, date, recorded_by)
  values (v_servant, 'mass', v_sat, v_admin);

  -- The summary: `visit` counted, a coming Saturday not.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  select s.visit into v_count
    from public.servant_activity_summary(v_sat, v_sat) s
   where s.servant_id = v_servant;
  assert v_count = 0, 'a coming Saturday is not counted';
  insert into public.servant_attendances (servant_id, activity_type, date, recorded_by)
  values (v_servant, 'visit', date '2020-03-07', v_admin);
  select s.visit into v_count
    from public.servant_activity_summary(date '2020-03-07', date '2020-03-07') s
   where s.servant_id = v_servant;
  assert v_count = 1, 'a past Saturday is counted';

  -- Deleting a child keeps the work that was done.
  insert into public.child_visit_logs (child_id, visit_type, visit_date, recorded_by)
  values (v_child, 'home', v_sat2, v_servant);
  delete from public.children where id = v_child;
  execute v_q into v_count using v_servant, v_sat2;
  assert v_count = 1, 'the mark stays when the child is deleted';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
