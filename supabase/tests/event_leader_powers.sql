-- Checks 20261222012 (the leader runs their activity like the admin, and hears
-- what the admin changes). Run on DEV only. It always ends with an error, so
-- everything it did is rolled back: «ALL CHECKS PASSED» means it passed, any
-- other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_lead   uuid := gen_random_uuid();  -- leads the activity, serves class A
  v_plain  uuid := gen_random_uuid();  -- a servant of class A, nothing more
  v_old    uuid := gen_random_uuid();  -- led an activity that ended long ago
  v_u      uuid;
  v_cls_a  uuid := gen_random_uuid();
  v_cls_b  uuid := gen_random_uuid();
  v_kid_a  uuid := gen_random_uuid();
  v_kid_b  uuid := gen_random_uuid();
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  v_event  uuid;
  v_past   uuid;
  v_job    uuid;
  v_job2   uuid;
  v_prep   uuid;
  v_pay    uuid;
  v_n      int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_lead, v_plain, v_old] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant', permissions = '{}'
   where id in (v_lead, v_plain, v_old);

  insert into public.classes (id, name) values (v_cls_a, 'فصل أ'), (v_cls_b, 'فصل ب');
  insert into public.class_servants (class_id, servant_id)
  values (v_cls_a, v_lead), (v_cls_a, v_plain);
  insert into public.children (id, class_id, full_name, gender, is_active)
  values (v_kid_a, v_cls_a, 'طفل أ', 'boy', true),
         (v_kid_b, v_cls_b, 'طفل ب', 'boy', true);

  insert into public.events (title, event_date, cost, created_by, kind, leader_id,
                             payment_deadline)
  values ('رحلة القائد', v_today + 5, 100, v_admin, 'trip', v_lead, v_today + 1)
  returning id into v_event;
  insert into public.events (title, event_date, cost, created_by, leader_id)
  values ('نشاط قديم', v_today - 20, 50, v_admin, v_old)
  returning id into v_past;

  -- A job the admin gave the plain servant.
  insert into public.event_responsibilities (event_id, title, created_by)
  values (v_event, 'الأكل', v_admin) returning id into v_job2;
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  values (v_job2, v_plain);

  set local role authenticated;

  -- ---------------------------------------------------------------- the leader
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_lead, 'role', 'authenticated')::text, true);

  -- Jobs: gives one, changes who is on it, works on someone else's, removes it.
  v_job := public.assign_responsibility(v_event, 'الألعاب', null, null, array[v_plain]);
  perform public.set_responsibility_assignees(v_job, array[v_plain, v_lead]);
  perform public.set_responsibility_state(v_job2, 'doing');
  perform public.hand_over_responsibility(v_job2, v_old, 'transfer');
  assert not exists (select 1 from public.event_responsibility_assignees
                      where responsibility_id = v_job2 and servant_id = v_plain),
    'a leader transfer should move the job off everyone';
  perform public.remove_responsibility(v_job);
  assert not exists (select 1 from public.event_responsibilities where id = v_job),
    'leader could not remove a job';

  -- Preps: asks for one, moves it, cancels it.
  v_prep := public.assign_event_prep(v_event, array[v_plain], 'الكلمة', null, null);
  perform public.set_event_prep_servants(v_prep, array[v_lead]);
  perform public.cancel_event_prep(v_prep);
  assert not exists (select 1 from public.event_preps where id = v_prep),
    'leader could not cancel a prep';

  -- The activity: edits it, but neither its leader nor deleting it.
  update public.events set place = 'الدير' where id = v_event;
  get diagnostics v_n = row_count;
  assert v_n = 1, 'leader could not edit the activity';
  v_denied := false;
  begin
    update public.events set leader_id = v_plain where id = v_event;
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'leader changed the leader';
  delete from public.events where id = v_event;
  get diagnostics v_n = row_count;
  assert v_n = 0, 'leader deleted the activity';

  -- Money of every class: sees and books a child of another class.
  assert (select count(*) from public.children where id = v_kid_b) = 1,
    'leader does not see the other class';
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_event, v_kid_b, v_lead);
  assert public.is_event_leader(v_event), 'still the leader';

  -- ---------------------------------------------------------------- a plain servant
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_plain, 'role', 'authenticated')::text, true);
  insert into public.event_payments (event_id, child_id, amount, paid_by)
  values (v_event, v_kid_a, 30, v_plain) returning id into v_pay;
  v_denied := false;
  begin
    perform public.assign_responsibility(v_event, 'x', null, null, array[v_plain]);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a plain servant assigned a job';
  update public.events set place = 'x' where id = v_event;
  get diagnostics v_n = row_count;
  assert v_n = 0, 'a plain servant edited the activity';
  assert (select count(*) from public.children where id = v_kid_b) = 0,
    'a plain servant sees the other class';
  v_denied := false;
  begin
    insert into public.event_reservations (event_id, child_id, reserved_by)
    values (v_event, v_kid_b, v_plain);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a plain servant booked a child of another class';

  -- The leader deletes the plain servant's payment.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_lead, 'role', 'authenticated')::text, true);
  delete from public.event_payments where id = v_pay;
  get diagnostics v_n = row_count;
  assert v_n = 1, 'leader could not delete another servant''s payment';

  -- A leader of an activity long over does not see other classes.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_old, 'role', 'authenticated')::text, true);
  assert (select count(*) from public.children where id = v_kid_b) = 0,
    'an old leader still sees every class';

  -- ---------------------------------------------------------------- pushes
  -- The admins heard what the leader did; the leader not of their own acts.
  reset role;
  assert exists (select 1 from public.notifications
                  where user_id = v_admin and ref_id = v_event
                    and body like '%وزّع «الألعاب»%'),
    'admins not told the leader gave a job';
  assert exists (select 1 from public.notifications
                  where user_id = v_admin and ref_id = v_event
                    and kind = 'event_leader' and body like '%عدّل بيانات%'),
    'admins not told the leader edited the activity';
  assert not exists (select 1 from public.notifications
                      where user_id = v_lead and body like '%وزّع%'),
    'the leader was told of their own act';

  -- The admin removes a job: the leader hears it.
  set local role authenticated;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_job := public.assign_responsibility(v_event, 'الصور', null, null, array[v_plain]);
  perform public.remove_responsibility(v_job);
  reset role;
  assert exists (select 1 from public.notifications
                  where user_id = v_lead and ref_id = v_event
                    and body like '%شال «الصور»%'),
    'leader not told the admin removed a job';
  assert not exists (select 1 from public.notifications
                      where user_id = v_admin and body like '%شال «الصور»%'),
    'the admin was told of their own act';

  -- «مين جاي؟»: the leader hears an answer, from any class.
  insert into public.event_rsvps (event_id, user_id, choice)
  values (v_event, v_plain, 0);
  assert exists (select 1 from public.notifications
                  where user_id = v_lead and kind = 'rsvp_answer' and ref_id = v_event),
    'leader not told of an answer';

  -- The last day to pay is tomorrow and someone owes: the leader hears it.
  perform public.notify_event_due(true, v_today);
  assert exists (select 1 from public.notifications
                  where user_id = v_lead and ref_id = v_event
                    and title = 'آخر ميعاد للدفع بكرة'),
    'leader not told of the payment deadline';

  -- A leader no longer active loses it all.
  update public.profiles set is_active = false where id = v_lead;
  set local role authenticated;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_lead, 'role', 'authenticated')::text, true);
  assert not public.can_manage_event(v_event), 'an inactive leader still manages';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end $$;
