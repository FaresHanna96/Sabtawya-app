-- Checks 20261223001 (معارض الطايو tables, with the rules of 20261225001) on a database with at least one active admin.
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_plain  uuid := gen_random_uuid();  -- a servant with no switch
  v_mgr    uuid := gen_random_uuid();  -- a servant with «إدارة معارض الطايو»
  v_gen    uuid := gen_random_uuid();  -- a general servant
  v_u      uuid;
  v_year   uuid;
  v_class  uuid;
  v_child  uuid;
  v_fair   uuid;
  v_fair2  uuid;
  v_denied boolean;
  v_n      int;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';

  foreach v_u in array array[v_plain, v_mgr, v_gen] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant' where id in (v_plain, v_mgr);
  update public.profiles set permissions = array['view_all_classes', 'tayio_fairs']
   where id = v_mgr;
  update public.profiles set is_active = true, role = 'general_servant' where id = v_gen;

  insert into public.attendance_years (name, start_date, end_date)
  values ('سنة اختبار المعارض', date '2030-09-01', date '2031-06-30')
  returning id into v_year;
  select id into v_class from public.classes limit 1;
  insert into public.children (full_name, class_id, gender)
  values ('مخدوم اختبار', v_class, 'boy') returning id into v_child;

  -- A plain servant can't create a fair.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_plain, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_denied := false;
  begin
    insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
    values (v_year, 'لا', date '2030-10-01', date '2030-10-10', v_plain);
  exception when insufficient_privilege then v_denied := true;
  end;
  reset role;
  assert v_denied, 'a plain servant created a fair';

  -- A servant with the switch can.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mgr, 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
  values (v_year, 'الأول', date '2030-10-01', date '2030-10-10', v_mgr)
  returning id into v_fair;
  reset role;

  -- So can a general servant, on the next day (adjacent ranges are fine).
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_gen, 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
  values (v_year, 'التاني', date '2030-10-11', date '2030-10-20', v_gen)
  returning id into v_fair2;
  reset role;

  -- من after لحد.
  v_denied := false;
  begin
    insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
    values (v_year, 'مقلوب', date '2030-12-10', date '2030-12-01', v_admin);
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'a reversed range was saved';

  -- Outside the year.
  v_denied := false;
  begin
    insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
    values (v_year, 'برا', date '2031-06-20', date '2031-07-05', v_admin);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'a range outside the year was saved';

  -- Sharing one day with «الأول».
  v_denied := false;
  begin
    insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
    values (v_year, 'داخل', date '2030-09-20', date '2030-10-01', v_admin);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'an overlapping range was saved';

  -- من/لحد only say whose طايو counts, so the end can move before a recorded
  -- spend, which stays.
  insert into public.tayio_spends (fair_id, child_id, class_id, amount, recorded_by, created_at)
  values (v_fair, v_child, v_class, 5, v_admin, timestamptz '2030-10-08 12:00+02');
  update public.tayio_fairs set ends_on = date '2030-10-05' where id = v_fair;
  assert (select ends_on from public.tayio_fairs where id = v_fair) = date '2030-10-05',
    'the period did not move';
  assert (select amount from public.tayio_spends where fair_id = v_fair) = 5,
    'a spend was lost when the period moved';

  -- Close, then reopen, as the switch holder.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mgr, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.tayio_fairs set closed_at = now() where id = v_fair;
  update public.tayio_fairs set closed_at = null where id = v_fair;
  reset role;
  assert (select closed_at from public.tayio_fairs where id = v_fair) is null,
    'reopen did not clear closed_at';

  -- A manager who didn't create it can't close it; an admin can.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_gen, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.tayio_fairs set closed_at = now() where id = v_fair;
  reset role;
  assert (select closed_at from public.tayio_fairs where id = v_fair) is null,
    'someone else''s fair was closed';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.tayio_fairs set closed_at = now() where id = v_fair;
  reset role;
  assert (select closed_at from public.tayio_fairs where id = v_fair) is not null,
    'an admin could not close a fair';
  update public.tayio_fairs set closed_at = null where id = v_fair;

  -- A plain servant reads fairs but can't close one.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_plain, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select count(*) into v_n from public.tayio_fairs where year_id = v_year;
  update public.tayio_fairs set closed_at = now() where id = v_fair;
  reset role;
  assert v_n = 2, 'a servant does not see the fairs';
  assert (select closed_at from public.tayio_fairs where id = v_fair) is null,
    'a plain servant closed a fair';

  -- Nobody writes spends directly.
  set local role authenticated;
  v_denied := false;
  begin
    insert into public.tayio_spends (fair_id, child_id, class_id, amount, recorded_by)
    values (v_fair, v_child, v_class, 5, v_plain);
  exception when insufficient_privilege then v_denied := true;
  end;
  reset role;
  assert v_denied, 'a spend was written without the RPC';

  -- The helpers.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mgr, 'role', 'authenticated')::text, true);
  assert public.can_manage_fairs(), 'switch holder is not a manager';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_plain, 'role', 'authenticated')::text, true);
  assert not public.can_manage_fairs(), 'plain servant is a manager';
  assert not public.fair_is_open(v_fair), 'a 2030 fair is open today';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
