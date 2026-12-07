-- Checks 20261222008 (the admin changes who is on a job) and, since
-- 20261222010, who a prep is asked of (set_event_prep_servants).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();
  v_c      uuid := gen_random_uuid();
  v_u      uuid;
  v_event  uuid;
  v_job    uuid;
  v_prep   uuid;
  v_count  int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_c] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b, v_c);
  update public.profiles set full_name = 'سارة' where id = v_a;
  update public.profiles set full_name = 'مينا' where id = v_b;

  insert into public.events (title, event_date, cost, created_by)
  values ('رحلة', current_date + 7, 10, v_admin) returning id into v_event;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_job := public.assign_responsibility(v_event, 'الأكل', null, null, array[v_a]);
  v_prep := public.assign_event_prep(v_event, array[v_a], 'كلمة', null, null);

  -- ------------------------------------------------------------- jobs

  -- A servant on the job cannot set who is on it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_responsibility_assignees(v_job, array[v_a, v_b]);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant set the assignees';

  -- The admin swaps a for b and c: b and c told, a told it was taken off.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.set_responsibility_assignees(v_job, array[v_b, v_c, v_b]);
  select count(*) into v_count from public.event_responsibility_assignees
   where responsibility_id = v_job;
  assert v_count = 2, 'not exactly b and c';
  assert not exists (select 1 from public.event_responsibility_assignees
                      where responsibility_id = v_job and servant_id = v_a),
    'a still on the job';
  assert (select count(*) from public.notifications
           where kind = 'resp_handover' and user_id in (v_b, v_c)
             and ref_id = v_event) = 2, 'b and c not told';
  assert (select count(*) from public.notifications
           where kind = 'resp_changed' and user_id = v_a
             and ref_id = v_event) = 1, 'a not told';

  -- The same set again changes nothing and tells no one.
  perform public.set_responsibility_assignees(v_job, array[v_c, v_b]);
  assert (select count(*) from public.notifications
           where kind = 'resp_handover' and ref_id = v_event) = 2,
    'told again for no change';

  -- Empty leaves it with no one.
  perform public.set_responsibility_assignees(v_job, '{}');
  assert not exists (select 1 from public.event_responsibility_assignees
                      where responsibility_id = v_job), 'not emptied';

  -- A servant who is not active cannot be put on it.
  update public.profiles set is_active = false where id = v_c;
  v_denied := false;
  begin
    perform public.set_responsibility_assignees(v_job, array[v_c]);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'inactive servant put on a job';
  update public.profiles set is_active = true where id = v_c;

  -- ------------------------------------------------------------ preps

  -- A servant cannot change a prep's servants.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_event_prep_servants(v_prep, array[v_b]);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant moved a prep';

  -- The admin moves it from a to b: b told, a told, a timeline line.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.set_event_prep_servants(v_prep, array[v_b]);
  assert (select array_agg(servant_id) from public.event_prep_servants
           where prep_id = v_prep) = array[v_b], 'prep not with b';
  assert (select count(*) from public.notifications
           where kind = 'prep_assigned' and user_id = v_b) = 1, 'b not told';
  assert exists (select 1 from public.notifications
                  where kind = 'resp_changed' and user_id = v_a
                    and title = 'اتشال منك تحضير'), 'a not told of the prep';
  assert (select body from public.event_prep_events
           where prep_id = v_prep and kind = 'reassigned') = 'سارة ← مينا',
    'no timeline line';

  -- The same servants again changes nothing; nobody at all is refused.
  perform public.set_event_prep_servants(v_prep, array[v_b]);
  assert (select count(*) from public.event_prep_events
           where prep_id = v_prep and kind = 'reassigned') = 1, 'no-op logged';
  v_denied := false;
  begin
    perform public.set_event_prep_servants(v_prep, '{}');
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'prep left with nobody';

  -- Adding a helper to a prep sent back keeps its comment.
  update public.event_preps set status = 'commented', admin_comment = 'زوّد'
   where id = v_prep;
  perform public.set_event_prep_servants(v_prep, array[v_b, v_c]);
  assert (select status = 'commented' from public.event_preps where id = v_prep),
    'a helper restarted the prep';
  assert (select count(*) from public.event_prep_servants where prep_id = v_prep) = 2,
    'helper not added';

  -- All new hands: it starts again as asked.
  perform public.set_event_prep_servants(v_prep, array[v_a]);
  assert (select status = 'assigned' and admin_comment is null
            from public.event_preps where id = v_prep), 'did not start again';

  -- A prep waiting for review cannot change.
  update public.event_preps set status = 'pending' where id = v_prep;
  v_denied := false;
  begin
    perform public.set_event_prep_servants(v_prep, array[v_b]);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'a sent prep moved';

  delete from public.events where id = v_event;
  raise exception 'ALL CHECKS PASSED';
end;
$$;
