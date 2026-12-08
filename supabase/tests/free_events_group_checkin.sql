-- Checks 20261222015 (free activities, boarding a group in one call).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_lead   uuid := gen_random_uuid();
  v_other  uuid := gen_random_uuid();
  v_c1     uuid := gen_random_uuid();
  v_c2     uuid := gen_random_uuid();
  v_c3     uuid := gen_random_uuid();
  v_u      uuid;
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  v_free   uuid;
  v_trip   uuid;
  v_n      int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';

  foreach v_u in array array[v_lead, v_other] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_lead, v_other);

  insert into public.children (id, class_id, full_name, gender, is_active)
  select x.id, (select id from public.classes limit 1), x.n, 'boy', true
  from (values (v_c1, 'طفل ١'), (v_c2, 'طفل ٢'), (v_c3, 'طفل ٣')) as x(id, n);

  -- 1. A free spiritual day goes in; a negative cost does not.
  insert into public.events (title, event_date, cost, created_by, kind, leader_id)
  values ('يوم روحي', v_today, 0, v_admin, 'spiritual', v_lead)
  returning id into v_free;
  v_denied := false;
  begin
    insert into public.events (title, event_date, cost, created_by, kind)
    values ('سالب', v_today, -5, v_admin, 'activity');
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'a negative cost went in';
  -- Children book a free day without paying.
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_free, v_c1, v_admin), (v_free, v_c2, v_admin);
  assert public.event_booked_count(v_free) = 2, 'free day booked count';

  -- 2. A trip today, led by v_lead, with two booked children.
  insert into public.events (title, event_date, cost, created_by, kind, leader_id)
  values ('رحلة', v_today, 100, v_admin, 'trip', v_lead)
  returning id into v_trip;
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_trip, v_c1, v_admin), (v_trip, v_c2, v_admin);

  set local role authenticated;

  -- Someone not running it may not tick a group.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_other, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_event_checkins(v_trip, array[v_c1, v_c2], true);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant not running it ticked a group';

  -- The leader ticks both in one call, twice is fine.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_lead, 'role', 'authenticated')::text, true);
  perform public.set_event_checkins(v_trip, array[v_c1, v_c2], true);
  perform public.set_event_checkins(v_trip, array[v_c1, v_c2], true);
  select count(*) into v_n from public.event_checkins where event_id = v_trip;
  assert v_n = 2, 'group tick saved ' || v_n;

  -- One child not booked: nothing at all is saved.
  perform public.set_event_checkins(v_trip, array[v_c1, v_c2], false);
  v_denied := false;
  begin
    perform public.set_event_checkins(v_trip, array[v_c1, v_c3], true);
  exception when others then v_denied := sqlerrm like '%مش حاجز%';
  end;
  assert v_denied, 'a group with an unbooked child went in';
  select count(*) into v_n from public.event_checkins where event_id = v_trip;
  assert v_n = 0, 'part of a refused group was saved';

  -- Untick a group; an empty group does nothing.
  perform public.set_event_checkins(v_trip, array[v_c1, v_c2], true);
  perform public.set_event_checkins(v_trip, array[v_c2], false);
  perform public.set_event_checkins(v_trip, array[]::uuid[], true);
  select count(*) into v_n from public.event_checkins where event_id = v_trip;
  assert v_n = 1, 'untick left ' || v_n;

  raise exception 'ALL CHECKS PASSED';
end $$;
