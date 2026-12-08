-- Checks the bus helpers and permissions of 20261222014_event_buses on a
-- database with at least one active admin and two active classes.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_helper  uuid := gen_random_uuid();  -- picked as a bus helper
  v_leader  uuid := gen_random_uuid();  -- leads bus 1
  v_cls     uuid := gen_random_uuid();  -- servant of class A (on bus 1)
  v_nobus   uuid := gen_random_uuid();  -- servant of class B (on no bus)
  v_a       uuid;
  v_b       uuid;
  v_kid_a   uuid := gen_random_uuid();
  v_kid_b   uuid := gen_random_uuid();
  v_event   uuid;
  v_bus1    uuid;
  v_count   int;
  v_ok      boolean;
  v_state   jsonb;
  v_list    jsonb;
  v_today   date := (now() at time zone 'Africa/Cairo')::date;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active and not is_hidden limit 1;
  select id into v_a from public.classes where is_active order by name limit 1;
  select id into v_b from public.classes where is_active and id <> v_a
   order by name limit 1;
  assert v_admin is not null and v_a is not null and v_b is not null,
    'needs an admin and two classes';

  -- Made-up servants.
  insert into auth.users (id, email, raw_user_meta_data) values
    (v_helper, v_helper || '@sabtawya.test', '{"full_name": "مساعد"}'),
    (v_leader, v_leader || '@sabtawya.test', '{"full_name": "قائد أتوبيس"}'),
    (v_cls,    v_cls    || '@sabtawya.test', '{"full_name": "خادم فصل"}'),
    (v_nobus,  v_nobus  || '@sabtawya.test', '{"full_name": "خادم بلا أتوبيس"}');
  update public.profiles set is_active = true, is_hidden = false, role = 'servant'
   where id in (v_helper, v_leader, v_cls, v_nobus);
  delete from public.class_servants where servant_id in (v_cls, v_nobus);
  insert into public.class_servants (class_id, servant_id)
  values (v_a, v_cls), (v_b, v_nobus);

  insert into public.children (id, full_name, class_id, gender) values
    (v_kid_a, 'طفل أ اختبار', v_a, 'boy'),
    (v_kid_b, 'طفل ب اختبار', v_b, 'boy');

  insert into public.events (title, event_date, cost, created_by, kind, needs_buses)
  values ('اختبار الأتوبيسات', v_today, 100, v_admin, 'trip', false)
  returning id into v_event;
  insert into public.event_reservations (event_id, child_id) values
    (v_event, v_kid_a), (v_event, v_kid_b);

  -- No special jobs any more.
  update public.events set needs_buses = true where id = v_event;
  select count(*) into v_count from public.event_responsibilities
   where event_id = v_event;
  assert v_count = 0, 'needs_buses made jobs';
  select count(*) into v_count from information_schema.columns
   where table_schema = 'public' and table_name = 'event_responsibilities'
     and column_name = 'kind';
  assert v_count = 0, 'event_responsibilities.kind still there';

  -- ------------------------------------------------ a servant who is no one
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_helper, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_ok := false;
  begin
    perform public.set_event_bus_count(v_event, 2);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a plain servant set the buses';
  select public.event_bus_state(v_event) into v_state;
  assert not (v_state ->> 'sees_buses')::boolean, 'plain servant sees buses';
  reset role;

  -- ------------------------------------------------ the admin picks a helper
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_bus_helpers(v_event, array[v_helper, v_admin]);
  reset role;
  select count(*) into v_count from public.notifications
   where user_id = v_helper and kind = 'event_leader' and ref_id = v_event;
  assert v_count = 1, format('helper notices: %s', v_count);
  select count(*) into v_count from public.notifications
   where user_id = v_admin and kind = 'event_leader' and ref_id = v_event;
  assert v_count = 0, 'the admin was told about themself';

  -- ------------------------------------------------ the helper runs the buses
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_helper, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_bus_count(v_event, 2);
  select id into v_bus1 from public.event_buses
   where event_id = v_event and number = 1;
  perform public.set_event_bus_classes(v_bus1, array[v_a]);
  perform public.set_event_bus_leader(v_bus1, v_leader);
  perform public.set_event_checkin(v_event, v_kid_b, true);
  select public.event_bus_list(v_event) into v_list;
  assert jsonb_array_length(v_list -> 'helpers') = 2, 'helpers listed';
  assert jsonb_array_length(v_list -> 'buses') = 2, 'helper sees every bus';
  select public.event_bus_state(v_event) into v_state;
  assert (v_state ->> 'can_edit_buses')::boolean, 'helper can edit';
  assert (v_state ->> 'sees_buses')::boolean, 'helper sees buses';
  v_ok := false;
  begin
    perform public.set_event_bus_helpers(v_event, array[v_helper, v_leader]);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a helper changed the helpers';
  reset role;

  -- ------------------------------------------------ the bus leader
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_leader, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_checkin(v_event, v_kid_a, true);
  v_ok := false;
  begin
    perform public.set_event_checkin(v_event, v_kid_b, false);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a bus leader ticked a child of no bus of theirs';
  -- The group call keeps the same rule: one child off their bus refuses all.
  v_ok := false;
  begin
    perform public.set_event_checkins(v_event, array[v_kid_a, v_kid_b], false);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a bus leader ticked a group with a child of another bus';
  perform public.set_event_checkins(v_event, array[v_kid_a], false);
  reset role;
  select count(*) into v_count from public.event_checkins
   where event_id = v_event and child_id = v_kid_b;
  assert v_count = 1, 'the refused group call changed another bus';

  -- ------------------------------------------------ class servants
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_cls, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select public.event_bus_state(v_event) into v_state;
  assert (v_state ->> 'sees_buses')::boolean, 'class servant sees own bus';
  assert not (v_state ->> 'can_edit_buses')::boolean, 'class servant edits';
  select public.event_bus_list(v_event) into v_list;
  assert jsonb_array_length(v_list -> 'buses') = 1, 'class servant: one bus';
  reset role;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_nobus, 'role', 'authenticated')::text, true);
  set local role authenticated;
  select public.event_bus_state(v_event) into v_state;
  assert not (v_state ->> 'sees_buses')::boolean,
    'servant of a class on no bus sees buses';
  reset role;

  -- ------------------------------------------------ helper removed
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  perform public.set_event_bus_helpers(v_event, '{}');
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_helper, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_ok := false;
  begin
    perform public.set_event_bus_count(v_event, 3);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a removed helper still set the buses';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
