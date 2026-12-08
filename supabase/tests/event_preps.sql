-- Checks 20261222004 (event preps: the spiritual preparations of an activity)
-- and 20261222010 (one prep shared by several servants).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();  -- the servant with the prep
  v_b      uuid := gen_random_uuid();  -- another servant
  v_l      uuid := gen_random_uuid();  -- the event's leader
  v_u      uuid;
  v_event  uuid;
  v_job    uuid;
  v_prep   uuid;
  v_prep2  uuid;
  v_count  int;
  v_denied boolean;
  v_list   jsonb;
  v_kinds  text;
  v_sum    jsonb;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_l] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b, v_l);
  update public.profiles set full_name = 'سارة' where id = v_a;

  insert into public.events (title, event_date, cost, created_by, leader_id)
  values ('رحلة', current_date + 7, 10, v_admin, v_l) returning id into v_event;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  -- A servant cannot give a prep out.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.assign_event_prep(v_event, array[v_a], 'كلمة الرحلة', null, null);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant assigned a prep';

  -- Assign: status assigned, the servant told once.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_prep := public.assign_event_prep(
    v_event, array[v_a], 'كلمة الرحلة', 'عن المحبة', current_date + 5);
  assert (select status from public.event_preps where id = v_prep) = 'assigned',
    'not assigned';
  select count(*) into v_count from public.notifications
   where kind = 'prep_assigned' and user_id = v_a and ref_id = v_event;
  assert v_count = 1, 'servant not told exactly once';

  -- Not twice for the same topic while it is open.
  v_denied := false;
  begin
    perform public.assign_event_prep(v_event, array[v_a], 'كلمة الرحلة', null, null);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'duplicate open assignment allowed';

  -- A prep belongs to the event, not to any job: deleting a job leaves it.
  v_job := public.assign_responsibility(v_event, 'الأكل', null, null, array[v_a]);
  delete from public.event_responsibilities where id = v_job;
  assert exists (select 1 from public.event_preps where id = v_prep),
    'a job deleted the prep';

  -- Who sees what.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  assert jsonb_array_length(public.event_prep_list(v_event)) = 0,
    'b sees a''s prep';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  v_list := public.event_prep_list(v_event);
  assert jsonb_array_length(v_list) = 1, 'a does not see own prep';
  assert v_list -> 0 -> 'servants' -> 0 ->> 'name' = 'سارة', 'servant name missing';
  assert v_list -> 0 ->> 'title' = 'كلمة الرحلة', 'title missing';

  -- Submit needs a photo.
  v_denied := false;
  begin
    perform public.submit_event_prep(v_prep);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'submitted without a photo';

  -- Photos through row-level security: the owner may, another servant may not.
  execute 'set local role authenticated';
  insert into public.event_prep_photos (prep_id, storage_path)
  values (v_prep, v_prep || '/a.jpg');
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    insert into public.event_prep_photos (prep_id, storage_path)
    values (v_prep, v_prep || '/b.jpg');
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'another servant added a photo';
  execute 'reset role';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  perform public.submit_event_prep(v_prep);
  assert (select status from public.event_preps where id = v_prep) = 'pending',
    'not pending';
  select count(*) into v_count from public.notifications
   where kind = 'event_prep_submitted' and user_id in (v_admin, v_l)
     and ref_id = v_event;
  assert v_count = 2, 'admin and leader both told of the submission';

  -- Once pending, the servant cannot change the photos.
  execute 'set local role authenticated';
  v_denied := false;
  begin
    insert into public.event_prep_photos (prep_id, storage_path)
    values (v_prep, v_prep || '/late.jpg');
  exception when insufficient_privilege then v_denied := true;
  end;
  execute 'reset role';
  assert v_denied, 'photo added while pending';

  -- A servant cannot review; the leader can.
  v_denied := false;
  begin
    perform public.review_event_prep(v_prep, 'accepted', null);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'the owner reviewed their own prep';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_l, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.review_event_prep(v_prep, 'commented', '  ');
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'sent back with no comment';
  perform public.review_event_prep(v_prep, 'commented', 'زوّد الآية');
  assert (select status from public.event_preps where id = v_prep) = 'commented',
    'not commented';
  assert exists (select 1 from public.notifications
                  where kind = 'event_prep_reviewed' and user_id = v_a
                    and ref_id = v_event), 'servant not told of the review';

  -- Reviewing again (a stale page) raises the Arabic message.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.review_event_prep(v_prep, 'accepted', null);
  exception when raise_exception then
    v_denied := sqlerrm like '%اتراجع%';
  end;
  assert v_denied, 'stale review not refused with the message';

  -- Resend.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  perform public.submit_event_prep(v_prep);
  assert (select status from public.event_preps where id = v_prep) = 'pending',
    'resend not pending';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.review_event_prep(v_prep, 'accepted', null);
  assert (select status from public.event_preps where id = v_prep) = 'accepted',
    'not accepted';
  select string_agg(kind, ',' order by created_at) into v_kinds
    from public.event_prep_events where prep_id = v_prep;
  assert v_kinds = 'assigned,submitted,comment,resent,accepted',
    'timeline wrong: ' || coalesce(v_kinds, '-');

  -- Cancelling: only while it is still unanswered.
  v_prep2 := public.assign_event_prep(v_event, array[v_b], 'تأمل روحي', null, null);
  v_denied := false;
  begin
    perform public.cancel_event_prep(v_prep);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'cancelled an accepted prep';
  perform public.cancel_event_prep(v_prep2);
  assert not exists (select 1 from public.event_preps where id = v_prep2),
    'assigned prep not cancelled';

  -- The overview numbers count preps.
  v_prep2 := public.assign_event_prep(v_event, array[v_a], 'قصة قديس', null, null);
  v_sum := public.event_hub_summary(v_event);
  assert (v_sum ->> 'preps_total')::int = 2, 'preps_total';
  assert (v_sum ->> 'preps_accepted')::int = 1, 'preps_accepted';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  v_sum := public.event_hub_summary(v_event);
  assert (v_sum ->> 'my_preps_todo')::int = 1, 'my_preps_todo';

  -- The leader asked for a prep cannot accept it themself.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_prep2 := public.assign_event_prep(v_event, array[v_l], 'ترانيم', null, null);
  insert into public.event_prep_photos (prep_id, storage_path)
  values (v_prep2, v_prep2 || '/a.jpg');
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_l, 'role', 'authenticated')::text, true);
  perform public.submit_event_prep(v_prep2);
  v_denied := false;
  begin
    perform public.review_event_prep(v_prep2, 'accepted', null);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a leader accepted their own prep';

  -- One prep for two servants: both see it, either one adds files and sends,
  -- neither reviews, and both hear the review.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.assign_event_prep(v_event, '{}', 'فاضي', null, null);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'a prep with nobody on it';
  v_prep2 := public.assign_event_prep(v_event, array[v_a, v_b], 'تأمل جماعي', null, null);
  select count(*) into v_count from public.notifications
   where kind = 'prep_assigned' and user_id in (v_a, v_b)
     and body like '%تأمل جماعي%(مع 1 كمان)%';
  assert v_count = 2, 'both not told of the shared prep';
  v_denied := false;
  begin
    perform public.assign_event_prep(v_event, array[v_b], 'تأمل جماعي', null, null);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'same topic again for one of its servants';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  v_list := public.event_prep_list(v_event);
  assert exists (select 1 from jsonb_array_elements(v_list) e
                  where e ->> 'id' = v_prep2::text
                    and jsonb_array_length(e -> 'servants') = 2),
    'b does not see the shared prep with both names';
  execute 'set local role authenticated';
  insert into public.event_prep_photos (prep_id, storage_path)
  values (v_prep2, v_prep2 || '/b.jpg');
  execute 'reset role';
  perform public.submit_event_prep(v_prep2);
  assert exists (select 1 from public.notifications
                  where kind = 'event_prep_submitted' and user_id = v_a
                    and body like '%تأمل جماعي%'), 'a not told b sent it';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_l, 'role', 'authenticated')::text, true);
  perform public.review_event_prep(v_prep2, 'accepted', null);
  select count(*) into v_count from public.notifications
   where kind = 'event_prep_reviewed' and user_id in (v_a, v_b)
     and body like '%تأمل جماعي%';
  assert v_count = 2, 'both not told of the review';

  delete from public.events where id = v_event;
  raise exception 'ALL CHECKS PASSED';
end;
$$;
