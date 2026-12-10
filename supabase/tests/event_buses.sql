-- Checks 20261222014_event_buses on a database with an admin, two active
-- servants, two classes with children and a current year.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin uuid;
  v_s1    uuid;   -- leads bus 1
  v_s2    uuid;   -- a servant with nothing to do with the trip
  v_year  uuid;
  v_event uuid;
  v_ca    uuid;   -- class on bus 1
  v_cb    uuid;   -- class on bus 2
  v_ka    uuid;   -- a child of class a
  v_kb    uuid;   -- a child of class b
  v_b1    uuid;
  v_b2    uuid;
  v_ok    boolean;
  v_list  jsonb;
  v_state jsonb;
  v_today date := (now() at time zone 'Africa/Cairo')::date;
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
  select c.class_id into v_ca from public.children c
   where c.class_id is not null group by c.class_id order by c.class_id limit 1;
  select c.class_id into v_cb from public.children c
   where c.class_id is not null and c.class_id <> v_ca
   group by c.class_id order by c.class_id limit 1;
  select id into v_ka from public.children where class_id = v_ca limit 1;
  select id into v_kb from public.children where class_id = v_cb limit 1;
  assert v_admin is not null and v_s1 is not null and v_s2 is not null
     and v_year is not null and v_kb is not null,
     'needs an admin, two servants, a year and two classes with children';

  -- Neither serves a class here: a servant also ticks their own class
  -- (20261227001). Rolled back at the end.
  delete from public.class_servants where servant_id in (v_s1, v_s2);

  -- The trip is today, so boarding is open.
  insert into public.events (title, event_date, cost, year_id, created_by)
  values ('t-buses', v_today, 10, v_year, v_admin) returning id into v_event;
  insert into public.event_reservations (event_id, child_id) values
    (v_event, v_ka), (v_event, v_kb);

  -- ── A servant may not set the buses up ──────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s2, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_ok := true;
  begin
    perform public.set_event_bus_count(v_event, 2);
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a servant set the bus count';
  reset role;

  -- ── The admin: two buses, a class on each, a leader on bus 1 ────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_bus_count(v_event, 2);
  select id into v_b1 from public.event_buses where event_id = v_event and number = 1;
  select id into v_b2 from public.event_buses where event_id = v_event and number = 2;
  assert v_b1 is not null and v_b2 is not null, 'the two buses were not made';

  v_state := public.event_bus_state(v_event);
  assert (v_state->>'buses_total')::int = 2, 'buses_total is not 2';
  assert (v_state->>'classes_no_bus')::int = 2, 'two booked classes should wait';
  assert (v_state->>'buses_no_leader')::int = 2, 'two buses should have no leader';

  perform public.set_event_bus_classes(v_b1, array[v_ca, v_cb]);
  -- Choosing class b for bus 2 moves it off bus 1.
  perform public.set_event_bus_classes(v_b2, array[v_cb]);
  assert (select bus_id from public.event_bus_classes
           where event_id = v_event and class_id = v_cb) = v_b2,
    'class b did not move to bus 2';
  assert (select count(*) from public.event_bus_classes where bus_id = v_b1) = 1,
    'bus 1 should keep class a only';

  perform public.set_event_bus_leader(v_b1, v_s1);
  v_state := public.event_bus_state(v_event);
  assert (v_state->>'classes_no_bus')::int = 0, 'every class should have a bus';
  assert (v_state->>'buses_no_leader')::int = 1, 'bus 2 still has no leader';

  v_list := public.event_bus_list(v_event);
  assert jsonb_array_length(v_list->'buses') = 2, 'event_bus_list lost a bus';
  reset role;
  assert exists (select 1 from public.notifications n
                  where n.user_id = v_s1 and n.body like '%أتوبيس 1%'),
    'the bus leader was not told';

  -- ── The bus 1 leader: sees and ticks bus 1 only ─────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s1, 'role', 'authenticated')::text, true);
  set local role authenticated;
  assert public.can_check_in(v_event), 'the bus leader may not open the list';
  v_list := public.event_checkin_list(v_event);
  assert jsonb_array_length(v_list) >= 1
     and not exists (select 1 from jsonb_array_elements(v_list) x
                      where (x->>'bus_number')::int is distinct from 1),
    'the bus leader sees another bus';
  perform public.set_event_checkin(v_event, v_ka, true);
  v_list := public.event_bus_list(v_event);
  assert jsonb_array_length(v_list->'buses') = 1
     and (v_list->'buses'->0->>'number')::int = 1,
    'the bus leader sees another bus in the setup';
  assert jsonb_array_length(v_list->'classes') = 1,
    'the bus leader sees classes off their bus';
  v_ok := true;
  begin
    perform public.set_event_checkin(v_event, v_kb, true);
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'the bus leader ticked a child of another bus';
  reset role;

  -- ── A servant with nothing to do with it: no list ───────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s2, 'role', 'authenticated')::text, true);
  set local role authenticated;
  assert not public.can_check_in(v_event), 'an outsider may open the list';
  assert jsonb_array_length(public.event_checkin_list(v_event)) = 0,
    'an outsider sees the list';
  assert jsonb_array_length(public.event_bus_list(v_event)->'buses') = 0,
    'an outsider sees the buses';
  reset role;

  -- ── A servant of class b sees bus 2 only, and cannot change it ──────────
  insert into public.class_servants (class_id, servant_id) values (v_cb, v_s2)
  on conflict do nothing;
  set local role authenticated;
  v_list := public.event_bus_list(v_event);
  assert jsonb_array_length(v_list->'buses') = 1
     and (v_list->'buses'->0->>'number')::int = 2,
    'the class servant does not see just their class''s bus';
  v_ok := true;
  begin
    perform public.set_event_bus_leader(v_b2, v_s2);
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'the class servant changed the bus';
  reset role;

  -- ── Fewer buses: bus 2 goes, its class is on no bus ─────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_bus_count(v_event, 1);
  v_state := public.event_bus_state(v_event);
  assert (v_state->>'buses_total')::int = 1, 'bus 2 was not taken off';
  assert (v_state->>'classes_no_bus')::int = 1, 'class b should be on no bus';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
