-- Checks 20261222006 (day-before reminders and the nudge).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();
  v_d      uuid := gen_random_uuid();  -- deactivated
  v_c1     uuid := gen_random_uuid();
  v_c2     uuid := gen_random_uuid();
  v_u      uuid;
  v_event  uuid;
  v_past   uuid;
  v_job    uuid;
  v_job2   uuid;
  v_prep   uuid;
  v_prep2  uuid;
  v_day    date := current_date + 10;
  v_n      int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_d] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant' where id in (v_a, v_b);
  update public.profiles set is_active = false, role = 'servant' where id = v_d;

  insert into public.events (title, event_date, cost, created_by, payment_deadline)
  values ('رحلة', v_day + 5, 100, v_admin, v_day + 1) returning id into v_event;
  insert into public.events (title, event_date, cost, created_by)
  values ('قديمة', v_day - 20, 10, v_admin) returning id into v_past;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  -- Items due the day after v_day.
  v_job := public.assign_responsibility(v_event, 'الأكل', null, v_day + 1, array[v_a, v_d]);
  v_job2 := public.assign_responsibility(v_event, 'المواصلات', null, v_day + 1, array[v_b]);
  update public.event_responsibilities set state = 'done' where id = v_job2;
  perform public.assign_responsibility(v_past, 'قديم', null, v_day + 1, array[v_a]);
  v_prep := public.assign_event_prep(v_event, array[v_a], 'كلمة الرحلة', null, v_day + 1);
  v_prep2 := public.assign_event_prep(v_event, array[v_b], 'تأمل', null, v_day + 1);
  update public.event_preps set status = 'pending' where id = v_prep2;

  -- Two children booked, one paid in full.
  insert into public.children (id, class_id, full_name, gender, is_active)
  select x.id, (select id from public.classes limit 1), x.n, 'boy', true
  from (values (v_c1, 'طفل ١'), (v_c2, 'طفل ٢')) as x(id, n);
  insert into public.event_payments (event_id, child_id, amount, paid_by)
  values (v_event, v_c1, 100, v_admin), (v_event, v_c2, 40, v_admin);

  -- Not in Cairo's 5 PM hour: nothing, unless forced.
  -- (The check below forces it; the hour gate is the same one the lesson reminder uses.)
  v_n := public.notify_event_due(true, v_day);
  assert v_n = 3, 'expected job a, prep a and the admin payment line, got ' || v_n;
  assert exists (select 1 from public.notifications
                  where kind = 'event_due' and user_id = v_a and body like '%الأكل%'),
    'a not told of the job';
  assert exists (select 1 from public.notifications
                  where kind = 'event_due' and user_id = v_a and body like '%كلمة الرحلة%'),
    'a not told of the prep';
  assert not exists (select 1 from public.notifications
                      where kind = 'event_due' and user_id in (v_b, v_d)),
    'told a done job, a pending prep or an inactive servant';
  assert not exists (select 1 from public.notifications
                      where kind = 'event_due' and body like '%قديم%'),
    'told about an event already over';
  assert exists (select 1 from public.notifications
                  where kind = 'event_due' and user_id = v_admin
                    and body like '%1%'), 'admin not told one child still owes';

  -- Again right away: nobody twice.
  assert public.notify_event_due(true, v_day) = 0, 'told twice';

  -- The nudge: only the admin, only an unanswered prep, not twice in 6 hours.
  v_denied := false;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  begin
    perform public.nudge_event_prep(v_prep);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant nudged';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.nudge_event_prep(v_prep);
  assert exists (select 1 from public.notifications
                  where kind = 'event_prep_nudge' and user_id = v_a), 'nudge not sent';
  v_denied := false;
  begin
    perform public.nudge_event_prep(v_prep);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'nudged twice within 6 hours';
  v_denied := false;
  begin
    perform public.nudge_event_prep(v_prep2);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'nudged a prep that is already sent';

  delete from public.events where id in (v_event, v_past);
  raise exception 'ALL CHECKS PASSED';
end;
$$;
