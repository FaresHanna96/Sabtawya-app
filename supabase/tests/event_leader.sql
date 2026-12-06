-- Checks 20261218002 (event leader) on a database with at least one active admin.
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();  -- the leader
  v_b      uuid := gen_random_uuid();
  v_d      uuid := gen_random_uuid();  -- deactivated
  v_u      uuid;
  v_event  uuid;
  v_job    uuid;
  v_count  int;
  v_denied boolean;
  v_sum    jsonb;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_d] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b);
  update public.profiles set is_active = false, role = 'servant' where id = v_d;
  update public.profiles set full_name = 'القائد' where id = v_a;

  insert into public.events (title, event_date, cost, created_by)
  values ('رحلة', current_date + 7, 10, v_admin) returning id into v_event;

  -- Only the admin names a leader.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_event_leader(v_event, v_b);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant named a leader';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_event_leader(v_event, v_d);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'an inactive account became leader';

  perform public.set_event_leader(v_event, v_a);
  assert (select leader_id from public.events where id = v_event) = v_a,
    'leader not saved';
  assert exists (select 1 from public.notifications
                  where kind = 'event_leader' and user_id = v_a and ref_id = v_event),
    'the new leader was not told';

  -- The leader is told about servants' changes, not about their own, and not
  -- about the admin's.
  v_job := public.assign_responsibility(v_event, 'الأكل', null, null, array[v_b]);
  assert not exists (select 1 from public.notifications
                      where kind = 'resp_assigned' and user_id = v_a),
    'leader told about an assignment to someone else';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  perform public.set_responsibility_state(v_job, 'done');
  select count(*) into v_count from public.notifications
   where kind = 'resp_changed' and user_id in (v_admin, v_a);
  assert v_count = 2, 'admin and leader both told';

  -- What the leader sees.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  assert public.is_event_leader(v_event), 'is_event_leader false for the leader';
  assert public.can_review_event(v_event), 'leader cannot review';
  v_sum := public.event_hub_summary(v_event);
  assert (v_sum ->> 'i_lead')::boolean, 'summary: i_lead';
  assert v_sum ->> 'leader_name' = 'القائد', 'summary: leader name';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  assert not public.is_event_leader(v_event), 'is_event_leader true for another';
  assert not public.can_review_event(v_event), 'a servant can review';
  assert not (public.event_hub_summary(v_event) ->> 'i_lead')::boolean,
    'summary: i_lead for another';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  assert public.can_review_event(v_event), 'admin cannot review';

  -- Changing and clearing the leader.
  perform public.set_event_leader(v_event, v_b);
  assert exists (select 1 from public.notifications
                  where kind = 'event_leader' and user_id = v_a
                    and title = 'اتشالت القيادة'), 'old leader not told';
  perform public.set_event_leader(v_event, null);
  assert (select leader_id from public.events where id = v_event) is null,
    'leader not cleared';

  delete from public.events where id = v_event;
  raise exception 'ALL CHECKS PASSED';
end;
$$;
