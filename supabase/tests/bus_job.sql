-- Checks 20261222015_bus_job and 20261222016_bus_job_by_choice on a database with an admin, two active
-- servants and a current year.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin uuid;
  v_s1    uuid;   -- on the bus job
  v_s2    uuid;   -- not on it
  v_year  uuid;
  v_trip  uuid;
  v_act   uuid;
  v_job   uuid;
  v_ok    boolean;
  v_list  jsonb;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_s1 from public.profiles
   where role::text = 'servant' and is_active and not is_hidden
   order by id limit 1;
  select id into v_s2 from public.profiles
   where role::text in ('servant', 'general_servant') and is_active
     and not is_hidden and id <> v_s1
   order by id limit 1;
  select id into v_year from public.attendance_years where is_current;
  assert v_admin is not null and v_s1 is not null and v_s2 is not null
     and v_year is not null, 'needs an admin, two servants and a year';

  insert into public.events (title, event_date, cost, year_id, created_by, kind)
  values ('t-trip', date '2031-03-08', 10, v_year, v_admin, 'trip')
  returning id into v_trip;

  -- No bus job on its own: the admin picks it as a type.
  assert not exists (select 1 from public.event_responsibilities
                      where event_id = v_trip and kind = 'bus'),
    'a new trip got a bus job on its own';
  insert into public.event_responsibilities (event_id, title, created_by)
  values (v_trip, 'توزيع الباصات', v_admin) returning id into v_job;

  insert into public.event_responsibilities (event_id, title, created_by)
  values (v_trip, 'باصات تاني', v_admin) returning id into v_act;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_responsibility_kind(v_job, 'bus');
  -- A second bus job on the same trip is refused.
  v_ok := true;
  begin
    perform public.set_responsibility_kind(v_act, 'bus');
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a second bus job was allowed';
  reset role;
  assert (select kind from public.event_responsibilities where id = v_job) = 'bus',
    'the job did not become the bus job';

  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  values (v_job, v_s1);

  -- ── The servant on the bus job sets the buses up ────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s1, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_bus_count(v_trip, 2);
  assert (select count(*) from public.event_buses where event_id = v_trip) = 2,
    'the bus job servant could not add buses';
  v_list := public.event_job_list(v_trip);
  assert v_list->0->>'kind' = 'bus', 'event_job_list does not mark the bus job first';
  reset role;

  -- ── A servant not on it may not ─────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s2, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_ok := true;
  begin
    perform public.set_event_bus_count(v_trip, 3);
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a servant off the bus job changed the buses';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
