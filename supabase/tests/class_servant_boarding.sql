-- Checks 20261227001_class_servant_boarding. Run on DEV only. It always ends
-- with an error, so everything it did is rolled back: «ALL CHECKS PASSED»
-- means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_srv    uuid := gen_random_uuid();  -- serves class A (on bus 1)
  v_nobus  uuid := gen_random_uuid();  -- serves class B (on no bus)
  v_none   uuid := gen_random_uuid();  -- serves class C (nobody booked)
  v_both   uuid := gen_random_uuid();  -- serves class B and leads bus 1
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();
  v_c      uuid := gen_random_uuid();
  v_kid_a  uuid := gen_random_uuid();
  v_kid_a2 uuid := gen_random_uuid();  -- of class A, not booked
  v_kid_b  uuid := gen_random_uuid();
  v_kid_c  uuid := gen_random_uuid();
  v_event  uuid;
  v_later  uuid;
  v_bus    uuid;
  v_list   jsonb;
  v_n      int;
  v_ok     boolean;
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active and not is_hidden limit 1;
  assert v_admin is not null, 'needs an admin';

  insert into auth.users (id, email, raw_user_meta_data)
  select x, x || '@sabtawya.test', '{"full_name": "اختبار"}'
  from unnest(array[v_srv, v_nobus, v_none, v_both]) x;
  update public.profiles set is_active = true, is_hidden = false, role = 'servant'
   where id in (v_srv, v_nobus, v_none, v_both);
  insert into public.classes (id, name) values
    (v_a, 't-a'), (v_b, 't-b'), (v_c, 't-c');
  delete from public.class_servants where servant_id in (v_srv, v_nobus, v_none, v_both);
  insert into public.class_servants (class_id, servant_id) values
    (v_a, v_srv), (v_b, v_nobus), (v_c, v_none), (v_b, v_both);
  insert into public.children (id, full_name, class_id, gender) values
    (v_kid_a, 'طفل أ', v_a, 'boy'), (v_kid_a2, 'طفل أ ٢', v_a, 'boy'),
    (v_kid_b, 'طفل ب', v_b, 'boy'), (v_kid_c, 'طفل ج', v_c, 'boy');

  insert into public.events (title, event_date, cost, created_by, kind, needs_buses)
  values ('اختبار', v_today, 100, v_admin, 'trip', true) returning id into v_event;
  insert into public.events (title, event_date, cost, created_by, kind, needs_buses)
  values ('بعدين', v_today + 9, 100, v_admin, 'trip', true) returning id into v_later;
  insert into public.event_reservations (event_id, child_id) values
    (v_event, v_kid_a), (v_event, v_kid_b), (v_later, v_kid_a);
  insert into public.event_buses (event_id, number, leader_id)
  values (v_event, 1, v_both) returning id into v_bus;
  insert into public.event_bus_classes (event_id, class_id, bus_id)
  values (v_event, v_a, v_bus);

  set local role authenticated;

  -- ── The servant of class A: their own booked children, no one else ─────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_srv, 'role', 'authenticated')::text, true);
  assert public.can_check_in(v_event), 'a class servant may not open the list';
  assert (public.event_hub_summary(v_event) ->> 'can_check_in')::boolean,
    'the trip page does not offer it to the class servant';
  v_list := public.event_checkin_list(v_event);
  assert jsonb_array_length(v_list) = 1
     and (v_list -> 0 ->> 'child_id')::uuid = v_kid_a
     and (v_list -> 0 ->> 'bus_number')::int = 1,
    'class servant list: ' || v_list;
  perform public.set_event_checkins(v_event, array[v_kid_a], true);
  -- Older app builds send one child at a time.
  perform public.set_event_checkin(v_event, v_kid_a, false);
  perform public.set_event_checkin(v_event, v_kid_a, true);
  v_ok := false;
  begin
    perform public.set_event_checkins(v_event, array[v_kid_a, v_kid_b], false);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a class servant changed a child of another class';
  assert (public.event_checkin_list(v_event) -> 0 ->> 'checked')::boolean,
    'part of a refused group was saved';
  v_ok := false;
  begin
    perform public.set_event_checkins(v_event, array[v_kid_a2], true);
  exception when others then v_ok := sqlerrm like '%مش حاجز%';
  end;
  assert v_ok, 'ticked a child who is not booked';
  v_ok := false;
  begin
    perform public.set_event_checkins(v_later, array[v_kid_a], true);
  exception when others then v_ok := sqlerrm like '%يوم الرحلة%';
  end;
  assert v_ok, 'a class servant ticked nine days early';
  -- The buses themselves are still not theirs to change.
  assert not public.can_edit_buses(v_event), 'a class servant edits the buses';

  -- ── A class on no bus: its servant records it all the same ─────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_nobus, 'role', 'authenticated')::text, true);
  v_list := public.event_checkin_list(v_event);
  assert jsonb_array_length(v_list) = 1
     and (v_list -> 0 ->> 'child_id')::uuid = v_kid_b, 'no-bus class: ' || v_list;
  perform public.set_event_checkins(v_event, array[v_kid_b], true);

  -- ── Nobody booked in the class: nothing to record ──────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_none, 'role', 'authenticated')::text, true);
  assert not public.can_check_in(v_event), 'a class with no bookings opens the list';
  v_ok := false;
  begin
    perform public.set_event_checkins(v_event, array[v_kid_c], true);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a class with no bookings was recorded';

  -- ── A bus leader who serves another class: their bus and their class ───
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_both, 'role', 'authenticated')::text, true);
  assert jsonb_array_length(public.event_checkin_list(v_event)) = 2,
    'a bus leader sees their bus and their class';
  perform public.set_event_checkins(v_event, array[v_kid_a, v_kid_b], false);

  -- ── A servant no longer active: nothing ────────────────────────────────
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  update public.profiles set is_active = false where id = v_srv;
  set local role authenticated;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_srv, 'role', 'authenticated')::text, true);
  assert not public.can_check_in(v_event)
     and jsonb_array_length(public.event_checkin_list(v_event)) = 0,
    'a stopped servant still sees the list';
  reset role;
  select count(*) into v_n from public.event_checkins where event_id = v_event;
  assert v_n = 0, 'ticks left: ' || v_n;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
