-- Checks 20261222011 (trip facts, seats, the bus list and the day-before trip push).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_going  uuid := gen_random_uuid();  -- answered «جاي»
  v_not    uuid := gen_random_uuid();  -- answered «مش جاي»
  v_lead   uuid := gen_random_uuid();
  v_c1     uuid := gen_random_uuid();
  v_c2     uuid := gen_random_uuid();
  v_c3     uuid := gen_random_uuid();
  v_u      uuid;
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  v_trip   uuid;
  v_later  uuid;
  v_conf   uuid;
  v_list   jsonb;
  v_sum    jsonb;
  v_n      int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_going, v_not, v_lead] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_going, v_not, v_lead);

  insert into public.children (id, class_id, full_name, gender, is_active)
  select x.id, (select id from public.classes limit 1), x.n, 'boy', true
  from (values (v_c1, 'طفل ١'), (v_c2, 'طفل ٢'), (v_c3, 'طفل ٣')) as x(id, n);

  -- A trip today with two seats, and one in eleven days.
  insert into public.events (title, event_date, cost, created_by, kind, place,
                             meet_time, return_time, capacity, leader_id)
  values ('رحلة الدير', v_today, 100, v_admin, 'trip', 'دير الأنبا بيشوي',
          '07:00', '18:30', 2, v_lead)
  returning id into v_trip;
  insert into public.events (title, event_date, cost, created_by, kind, place, meet_time)
  values ('دوري الكرة', v_today + 11, 20, v_admin, 'activity', 'ملعب الكنيسة', '16:00')
  returning id into v_later;

  -- A conference that started two days ago and comes back tomorrow.
  insert into public.events (title, event_date, return_date, cost, created_by,
                             kind, leader_id)
  values ('مؤتمر الشتاء', v_today - 2, v_today + 1, 300, v_admin, 'conference', v_lead)
  returning id into v_conf;
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_conf, v_c3, v_admin);

  -- A spiritual day is a kind; a return day before the start is refused.
  update public.events set kind = 'spiritual' where id = v_later;
  update public.events set kind = 'activity' where id = v_later;
  v_denied := false;
  begin
    update public.events set return_date = v_today - 3 where id = v_conf;
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'accepted a return day before the start';

  -- Bad kind and zero seats are refused.
  v_denied := false;
  begin
    update public.events set kind = 'party' where id = v_trip;
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'accepted an unknown kind';
  v_denied := false;
  begin
    update public.events set capacity = 0 where id = v_trip;
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'accepted zero seats';

  -- Seats: two booked (a reservation and a payment), the third is refused.
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_trip, v_c1, v_admin);
  insert into public.event_payments (event_id, child_id, amount, paid_by)
  values (v_trip, v_c2, 50, v_admin);
  -- A second payment of a booked child still goes in.
  insert into public.event_payments (event_id, child_id, amount, paid_by)
  values (v_trip, v_c2, 50, v_admin);
  -- And a reservation of a child who already paid.
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_trip, v_c2, v_admin);
  assert public.event_booked_count(v_trip) = 2, 'booked count';
  v_denied := false;
  begin
    insert into public.event_reservations (event_id, child_id, reserved_by)
    values (v_trip, v_c3, v_admin);
  exception when others then
    v_denied := sqlerrm like '%الأماكن كملت%';
  end;
  assert v_denied, 'a third child got a seat';
  v_denied := false;
  begin
    insert into public.event_payments (event_id, child_id, amount, paid_by)
    values (v_trip, v_c3, 10, v_admin);
  exception when others then
    v_denied := sqlerrm like '%الأماكن كملت%';
  end;
  assert v_denied, 'a third child paid into a full trip';

  -- Since 20261222018 the whole list is for the admin, the leader and the
  -- servants on «توزيع الأتوبيسات»: the servant going is put on it.
  insert into public.event_responsibilities (event_id, title, kind, created_by)
  select e, 'توزيع الأتوبيسات', 'bus', v_admin from unnest(array[v_trip, v_later]) e
  where not exists (select 1 from public.event_responsibilities
                     where event_id = e and kind = 'bus');
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  select id, v_going from public.event_responsibilities
   where event_id in (v_trip, v_later) and kind = 'bus';

  -- RSVPs.
  insert into public.event_rsvps (event_id, user_id, choice)
  values (v_trip, v_going, 0), (v_trip, v_not, 1),
         (v_later, v_going, 0), (v_later, v_not, 1);

  -- The servant not going may not tick anyone, nor see the list.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_not, 'role', 'authenticated')::text, true);
  assert jsonb_array_length(public.event_checkin_list(v_trip)) = 0, 'not going sees the list';
  v_denied := false;
  begin
    perform public.set_event_checkin(v_trip, v_c1, true);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant not going ticked a child';

  -- The servant going (on the bus job) ticks a booked child, not an unbooked one.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_going, 'role', 'authenticated')::text, true);
  v_list := public.event_checkin_list(v_trip);
  assert jsonb_array_length(v_list) = 2, 'list should have the 2 booked, got ' || v_list;
  perform public.set_event_checkin(v_trip, v_c1, true);
  perform public.set_event_checkin(v_trip, v_c1, true);  -- twice is fine
  v_denied := false;
  begin
    perform public.set_event_checkin(v_trip, v_c3, true);
  exception when others then v_denied := sqlerrm like '%مش حاجز%';
  end;
  assert v_denied, 'ticked a child not booked';
  -- Not on a day far from the activity.
  v_denied := false;
  begin
    perform public.set_event_checkin(v_later, v_c1, true);
  exception when others then v_denied := sqlerrm like '%يوم الرحلة%';
  end;
  assert v_denied, 'ticked eleven days early';

  -- The leader unticks and reticks; the summary counts it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_lead, 'role', 'authenticated')::text, true);
  perform public.set_event_checkin(v_trip, v_c2, true);
  perform public.set_event_checkin(v_trip, v_c2, false);
  -- The conference's bus list is still open on its third day.
  perform public.set_event_checkin(v_conf, v_c3, true);
  v_sum := public.event_hub_summary(v_trip);
  assert (v_sum ->> 'checked_in')::int = 1, 'summary bus count ' || v_sum;
  assert (v_sum ->> 'can_check_in')::boolean, 'leader may tick';
  assert (v_sum ->> 'i_lead')::boolean, 'leader not flagged';
  v_sum := public.event_hub_summaries() -> v_trip::text;
  assert (v_sum ->> 'i_lead')::boolean, 'summaries: leader not flagged';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_going, 'role', 'authenticated')::text, true);
  v_sum := public.event_hub_summaries() -> v_later::text;
  assert (v_sum ->> 'my_rsvp')::int = 0, 'summaries: my answer ' || v_sum;
  assert not (v_sum ->> 'i_lead')::boolean, 'summaries: not the leader';
  reset role;

  -- The day before «دوري الكرة»: the servant going hears it once, the other not.
  v_n := public.notify_event_due(true, v_today + 10);
  assert v_n = 1, 'expected one trip push, got ' || v_n;
  assert exists (select 1 from public.notifications
                  where kind = 'event_tomorrow' and user_id = v_going and ref_id = v_later
                    and body like '%ملعب الكنيسة%' and body like '%04:00%'),
    'going servant not told with place and time';
  assert not exists (select 1 from public.notifications
                      where kind = 'event_tomorrow' and user_id = v_not),
    'told a servant not going';
  assert public.notify_event_due(true, v_today + 10) = 0, 'told twice';

  -- The day before the trip: the leader and the servant going.
  perform public.notify_event_due(true, v_today - 1);
  select count(*) into v_n from public.notifications
   where kind = 'event_tomorrow' and ref_id = v_trip;
  assert v_n = 2, 'expected leader and going servant, got ' || v_n;

  raise exception 'ALL CHECKS PASSED';
end $$;
