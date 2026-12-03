-- Checks 20261214001 and 20261214002 (duty roster and its history) on a database with an active admin and a
-- current year that has at least five attendance days left. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();
  v_c      uuid := gen_random_uuid();
  v_u      uuid;
  v_role   uuid;
  v_day    date;
  v_next   date;
  v_got    uuid[];
  v_board  jsonb;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';

  foreach v_u in array array[v_a, v_b, v_c] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b, v_c);

  select public.duty_next_day(session_weekday) into v_day
    from public.attendance_years where is_current;
  assert v_day is not null, 'needs a current year';
  delete from public.duty_roles;
  delete from public.lesson_breaks where break_date between v_day and v_day + 28;
  -- The second day is a holiday.
  insert into public.lesson_breaks (break_date) values (v_day + 7);

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_role := public.save_duty_role(null, 'تجربة', null, array[v_a, v_b, v_c]);
  perform public.generate_duty_roster(5);

  select array_agg(servant_id order by session_date) into v_got
    from public.duty_assignments where role_id = v_role;
  assert v_got = array[v_a, v_b, v_c, v_a],
    'rotation, skipping the holiday';

  -- A name changed by hand stays, and the turns go on as before.
  perform public.set_duty_servant(v_role, v_day + 14, v_c);
  perform public.generate_duty_roster(5);
  select array_agg(servant_id order by session_date) into v_got
    from public.duty_assignments where role_id = v_role;
  assert v_got = array[v_a, v_c, v_c, v_a], 'hand edit overwritten';

  -- Choosing the person whose turn it is clears the mark.
  perform public.set_duty_servant(v_role, v_day + 14, v_b);
  assert not exists (select 1 from public.duty_assignments
                      where role_id = v_role and edited_by is not null),
    'still marked as edited';

  v_board := public.duty_board(5);
  assert (v_board -> 1 ->> 'is_break')::boolean, 'holiday not marked';
  assert jsonb_array_length(v_board -> 1 -> 'jobs') = 0, 'jobs on a holiday';
  assert (v_board -> 0 -> 'jobs' -> 0 ->> 'servant_id')::uuid = v_a, 'board';

  -- The reminder goes once to whoever is on: today when today is Saturday,
  -- otherwise tomorrow.
  v_next := (now() at time zone 'Africa/Cairo')::date;
  if extract(isodow from v_next) <> 6 then
    v_next := v_next + 1;
  end if;
  delete from public.duty_assignments
   where role_id = v_role and session_date = v_next and session_date <> v_day;
  update public.duty_assignments set session_date = v_next
   where role_id = v_role and session_date = v_day;
  delete from public.lesson_breaks where break_date = v_next;
  assert public.notify_duty(true) = 1, 'reminder';
  assert public.notify_duty(true) = 0, 'reminded twice';
  assert exists (select 1 from public.notifications
                  where user_id = v_a and kind = 'duty_reminder'
                    and title like '% عليك: تجربة'), 'reminder text';

  -- A servant reads the roster but changes nothing.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  assert jsonb_array_length(public.duty_board(5)) = 5, 'servant reads';
  v_denied := false;
  begin
    perform public.set_duty_servant(v_role, v_day, v_b);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'servant changed a name';
  v_denied := false;
  begin
    perform public.generate_duty_roster(5);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'servant filled the roster';
  v_denied := false;
  begin
    perform public.save_duty_role(v_role, 'x', null, '{}');
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'servant edited a job';
  v_denied := false;
  begin
    perform public.delete_duty_role(v_role);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'servant deleted a job';

  -- History: past Saturdays stay, also after the job is deleted.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  delete from public.duty_assignments where role_id = v_role;
  perform public.set_duty_servant(v_role, v_day - 7, v_a);
  perform public.set_duty_servant(v_role, v_day + 14, v_b);
  delete from public.lesson_breaks where break_date = v_day - 7;
  perform public.delete_duty_role(v_role);
  v_board := public.duty_history();
  assert (v_board -> 0 ->> 'date')::date = v_day - 7, 'history date';
  assert (v_board -> 0 -> 'jobs' -> 0 ->> 'servant_id')::uuid = v_a, 'history name';
  assert not exists (select 1 from public.duty_assignments
                      where role_id = v_role and session_date > v_day),
    'future days left';
  assert jsonb_array_length(public.duty_board(1) -> 0 -> 'jobs') = 0,
    'deleted job still on the roster';
  assert not has_table_privilege('authenticated', 'public.duty_roles', 'delete'),
    'direct delete allowed';

  assert not has_table_privilege('authenticated', 'public.duty_assignments', 'insert'),
    'direct writes allowed';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
