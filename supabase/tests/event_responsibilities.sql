-- Checks 20261218001 (event responsibilities) on a database with at least one active admin.
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();
  v_c      uuid := gen_random_uuid();
  v_d      uuid := gen_random_uuid();  -- deactivated
  v_u      uuid;
  v_event  uuid;
  v_job    uuid;
  v_job2   uuid;
  v_own    uuid;
  v_count  int;
  v_denied boolean;
  v_sum    jsonb;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_c, v_d] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b, v_c);
  update public.profiles set is_active = false, role = 'servant' where id = v_d;

  insert into public.events (title, event_date, cost, created_by)
  values ('رحلة', current_date + 7, 10, v_admin) returning id into v_event;

  -- Only the admin assigns.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.assign_responsibility(v_event, 'x', null, null, array[v_a]);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a servant assigned';

  -- Admin assigns to a, b and the deactivated d: d is left out and not told.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_job := public.assign_responsibility(v_event, 'الأكل والمياه', 'ستين وجبة',
    current_date + 5, array[v_a, v_b, v_d]);
  select count(*) into v_count from public.event_responsibility_assignees
   where responsibility_id = v_job;
  assert v_count = 2, 'assignees: inactive left out';
  select count(*) into v_count from public.notifications
   where kind = 'resp_assigned' and ref_id = v_event and user_id in (v_a, v_b);
  assert v_count = 2, 'each assignee told once';
  assert not exists (select 1 from public.notifications where user_id = v_d),
    'an inactive account was told';
  assert not exists (select 1 from public.notifications
                      where kind = 'resp_assigned' and user_id = v_admin),
    'the admin told about their own assignment';

  -- A job nobody is on.
  v_job2 := public.assign_responsibility(v_event, 'الألعاب والمسابقات', null,
    null, array[v_d]);
  v_sum := public.event_hub_summary(v_event);
  assert (v_sum ->> 'jobs_total')::int = 2 and (v_sum ->> 'jobs_unassigned')::int = 1,
    'summary counts';

  -- Not on the job: cannot change it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_c, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_responsibility_state(v_job, 'done');
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a stranger changed the state';

  -- a ticks it done: done for b too, the admin is told, a is not.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  perform public.set_responsibility_state(v_job, 'done');
  assert (select state from public.event_responsibilities where id = v_job) = 'done',
    'state not saved';
  assert (select done_at from public.event_responsibilities where id = v_job) is not null,
    'done_at not set';
  select count(*) into v_count from public.notifications
   where kind = 'resp_changed' and ref_id = v_event and user_id = v_admin;
  assert v_count = 1, 'admin told once';
  assert not exists (select 1 from public.notifications
                      where kind = 'resp_changed' and user_id in (v_a, v_b)),
    'servants told about a state change';
  perform public.set_responsibility_state(v_job, 'done');
  select count(*) into v_count from public.notifications
   where kind = 'resp_changed' and user_id = v_admin;
  assert v_count = 1, 'the same line sent twice within the hour';
  perform public.set_responsibility_state(v_job, 'doing');
  assert (select done_at from public.event_responsibilities where id = v_job) is null,
    'done_at kept after reopening';
  perform public.save_responsibility_note(v_job, 'اشتريت المياه');
  assert (select note from public.event_responsibilities where id = v_job) = 'اشتريت المياه',
    'note not saved';

  -- Hand-over rules.
  v_denied := false;
  begin
    perform public.hand_over_responsibility(v_job, v_a, 'transfer');
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'handed over to self';
  v_denied := false;
  begin
    perform public.hand_over_responsibility(v_job, v_b, 'transfer');
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'handed over to a current assignee';
  v_denied := false;
  begin
    perform public.hand_over_responsibility(v_job, v_d, 'transfer');
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'handed over to an inactive account';

  -- a hands it to c: a is out, c is in and told, the admin is told.
  perform public.hand_over_responsibility(v_job, v_c, 'transfer');
  assert not exists (select 1 from public.event_responsibility_assignees
                      where responsibility_id = v_job and servant_id = v_a),
    'a still on it';
  assert exists (select 1 from public.event_responsibility_assignees
                  where responsibility_id = v_job and servant_id = v_c),
    'c not on it';
  assert exists (select 1 from public.notifications
                  where kind = 'resp_handover' and user_id = v_c),
    'c not told';
  assert exists (select 1 from public.notifications
                  where kind = 'resp_handover' and user_id = v_admin),
    'admin not told of the hand-over';

  -- b brings a back as a helper: b stays.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  perform public.hand_over_responsibility(v_job, v_a, 'helper');
  select count(*) into v_count from public.event_responsibility_assignees
   where responsibility_id = v_job;
  assert v_count = 3, 'helper: b, c and a';

  -- The checklist, through row-level security.
  execute 'set local role authenticated';
  insert into public.event_responsibility_items (responsibility_id, text, position)
  values (v_job, 'شراء المياه', 0);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_d, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    insert into public.event_responsibility_items (responsibility_id, text)
    values (v_job, 'غريب');
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'a stranger added to the checklist';
  execute 'reset role';

  -- A servant adds a job for themself.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_c, 'role', 'authenticated')::text, true);
  v_own := public.add_own_responsibility(v_event, 'تجهيز الشنطة', current_date + 3);
  assert (select self_added from public.event_responsibilities where id = v_own),
    'not flagged self_added';
  assert exists (select 1 from public.event_responsibility_assignees
                  where responsibility_id = v_own and servant_id = v_c),
    'not on their own job';
  assert exists (select 1 from public.notifications
                  where kind = 'resp_self_added' and user_id = v_admin),
    'admin not told';

  -- Removing a job tells whoever was on it, and the event takes the rest.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.remove_responsibility(v_job);
  assert exists (select 1 from public.notifications
                  where kind = 'resp_changed' and user_id = v_b
                    and title = 'اتشالت مسؤولية'), 'assignee not told of removal';
  delete from public.events where id = v_event;
  assert not exists (select 1 from public.event_responsibilities
                      where event_id = v_event), 'jobs left behind';
  assert not has_table_privilege('authenticated',
    'public.event_responsibilities', 'insert'), 'direct writes allowed';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
