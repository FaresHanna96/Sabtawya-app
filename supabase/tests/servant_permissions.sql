-- Checks 20261205001_servant_permissions on a database with an admin, a خادم
-- عام, a servant of a class, a child of another class and a current year.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_servant uuid;
  v_admin   uuid;
  v_general uuid;
  v_own     uuid;   -- the servant's class
  v_other   uuid;   -- a class they do not serve
  v_child   uuid;   -- a child of v_other
  v_mine    uuid;   -- a child of v_own
  v_year    uuid;
  v_session uuid;
  v_event   uuid;
  v_comp    uuid;
  v_new     uuid;
  v_count   int;
  v_classes int;
  v_keys    text[];
  v_ok      boolean;
  -- Far from real data.
  v_date    date := date '2031-03-08';

  c_all  constant text[] := array[
    'view_all_classes', 'attendance_all', 'competitions', 'events_all'];
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_general from public.profiles
   where role::text = 'general_servant' and is_active limit 1;
  select p.id, cs.class_id into v_servant, v_own
    from public.profiles p
    join public.class_servants cs on cs.servant_id = p.id
    join public.classes c on c.id = cs.class_id and c.is_active
   where p.role::text = 'servant' and p.is_active limit 1;
  select c.id into v_other from public.classes c
   where c.is_active
     and not exists (select 1 from public.class_servants cs
                      where cs.class_id = c.id and cs.servant_id = v_servant)
     and exists (select 1 from public.children ch where ch.class_id = c.id)
   limit 1;
  select id into v_child from public.children where class_id = v_other limit 1;
  select id into v_mine from public.children where class_id = v_own limit 1;
  select id into v_year from public.attendance_years where is_current;
  select count(*) into v_classes from public.classes where is_active;
  assert v_admin is not null and v_general is not null and v_servant is not null
     and v_child is not null and v_mine is not null and v_year is not null,
    'needs an admin, a general servant, a servant with a class and a year';

  update public.profiles set permissions = '{}'
   where id in (v_servant, v_general);
  -- A trip's leader reads every child: not what this checks.
  update public.events set leader_id = null where leader_id = v_servant;

  -- Things of the other class, made by the admin.
  insert into public.attendance_sessions (year_id, class_id, session_date)
  values (v_year, v_other, v_date) returning id into v_session;
  insert into public.attendance_records (session_id, child_id)
  values (v_session, v_child);
  insert into public.child_private_notes (child_id, health_notes)
  values (v_child, 'x')
  on conflict (child_id) do update set health_notes = 'x';
  insert into public.events (title, event_date, cost, year_id, created_by)
  values ('t', v_date, 10, v_year, v_admin) returning id into v_event;
  insert into public.competitions (title, week_date, max_mark, year_id, created_by)
  values ('t', v_date, 10, v_year, v_admin) returning id into v_comp;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_comp, v_mine, 1, v_admin);
  insert into public.event_payments (event_id, child_id, amount, paid_by)
  values (v_event, v_mine, 1, v_admin);

  -- ── the switches cannot be set wrongly ─────────────────────────────────
  v_ok := false;
  begin
    update public.profiles set permissions = array['attendance_all']
     where id = v_servant;
  exception when check_violation then v_ok := true;
  end;
  assert v_ok, 'a switch without view_all_classes was accepted';
  v_ok := false;
  begin
    update public.profiles set permissions = array['view_all_classes', 'x']
     where id = v_servant;
  exception when check_violation then v_ok := true;
  end;
  assert v_ok, 'an unknown key was accepted';

  -- ── five servants in turn ──────────────────────────────────────────────
  for v_case in 1..7 loop
    reset role;
    v_keys := case v_case
      when 1 then '{}'::text[]
      when 2 then array['view_all_classes']
      when 3 then array['view_all_classes', 'attendance_all']
      when 4 then array['view_all_classes', 'competitions']
      when 5 then array['view_all_classes', 'events_all']
      else c_all
    end;
    perform set_config('request.jwt.claims', '', true);
    update public.profiles set permissions = v_keys, is_active = (v_case <> 7)
     where id = v_servant;
    delete from public.attendance_sessions
     where class_id = v_other and session_date = v_date + 7;
    delete from public.competitions where week_date = v_date + 7;
    delete from public.competition_marks
     where competition_id = v_comp and child_id = v_child;
    delete from public.event_payments
     where event_id = v_event and child_id = v_child;
    delete from public.event_reservations where event_id = v_event;

    perform set_config('request.jwt.claims',
      json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
    set local role authenticated;

    -- view_all_classes
    v_ok := v_case between 2 and 6;
    select count(*) into v_count from public.children where id = v_child;
    assert (v_count = 1) = v_ok, format('case %s: see other child', v_case);
    select count(*) into v_count from public.classes where id = v_other;
    assert (v_count = 1) = v_ok, format('case %s: see other class', v_case);
    select count(*) into v_count from public.attendance_sessions
     where id = v_session;
    assert (v_count = 1) = v_ok, format('case %s: see other session', v_case);
    select count(*) into v_count from public.attendance_records
     where session_id = v_session;
    assert (v_count = 1) = v_ok, format('case %s: see other record', v_case);
    -- (a deactivated account is turned away before any row)
    begin
      select count(*) into v_count from public.class_health(v_year);
      assert (v_count = v_classes) = v_ok,
        format('case %s: class health', v_case);
    exception when insufficient_privilege then
      assert v_case = 7, format('case %s: class health refused', v_case);
    end;

    -- never: editing another class's child or reading its health notes
    update public.children set notes = 'y' where id = v_child;
    get diagnostics v_count = row_count;
    assert v_count = 0, format('case %s: edited other child', v_case);
    select count(*) into v_count from public.child_private_notes
     where child_id = v_child;
    assert v_count = 0, format('case %s: read other health note', v_case);

    -- own class stays (not for the deactivated)
    select count(*) into v_count from public.children where id = v_mine;
    assert (v_count = 1) = (v_case <> 7), format('case %s: own child', v_case);

    -- attendance_all
    v_ok := v_case in (3, 6);
    begin
      insert into public.attendance_sessions (year_id, class_id, session_date)
      values (v_year, v_other, v_date + 7) returning id into v_new;
      assert v_ok, format('case %s: inserted other session', v_case);
    exception when insufficient_privilege then
      assert not v_ok, format('case %s: session insert refused', v_case);
    end;
    update public.attendance_records set mass = true where session_id = v_session;
    get diagnostics v_count = row_count;
    assert (v_count = 1) = v_ok, format('case %s: update other record', v_case);
    update public.attendance_sessions set notes = 'n' where id = v_session;
    get diagnostics v_count = row_count;
    assert (v_count = 1) = v_ok, format('case %s: update other session', v_case);
    perform public.check_absence_alerts(v_session);

    -- competitions
    v_ok := v_case in (4, 6);
    select count(*) into v_count from public.competitions where id = v_comp;
    -- (every active servant reads it since 20261231006; changing it stays a switch)
    assert (v_count = 1) = (v_case <> 7), format('case %s: see competition', v_case);
    begin
      insert into public.competitions
        (title, week_date, max_mark, year_id, created_by)
      values ('u', v_date + 7, 10, v_year, v_servant);
      assert v_ok, format('case %s: added a competition', v_case);
    exception when insufficient_privilege then
      assert not v_ok, format('case %s: competition refused', v_case);
    end;
    update public.competitions set title = 'v' where id = v_comp;
    get diagnostics v_count = row_count;
    assert (v_count = 1) = v_ok, format('case %s: edit competition', v_case);
    begin
      insert into public.competition_marks
        (competition_id, child_id, mark, marked_by)
      values (v_comp, v_child, 2, v_servant);
      assert v_ok, format('case %s: marked a child', v_case);
    exception when insufficient_privilege then
      assert not v_ok, format('case %s: mark refused', v_case);
    end;
    -- a mark is always under the name of whoever gives it
    begin
      insert into public.competition_marks
        (competition_id, child_id, mark, marked_by)
      values (v_comp, (select id from public.children
                        where class_id = v_own and id <> v_mine limit 1),
              2, v_admin);
      assert false, format('case %s: marked under another name', v_case);
    exception when insufficient_privilege then null;
    end;
    -- (whoever enters marks corrects any mark, under their own name)
    update public.competition_marks set mark = 3, marked_by = v_servant
     where competition_id = v_comp and child_id = v_mine;
    get diagnostics v_count = row_count;
    assert (v_count = 1) = v_ok, format('case %s: correct another''s mark', v_case);
    delete from public.competitions where id = v_comp;
    get diagnostics v_count = row_count;
    assert v_count = 0, format('case %s: deleted a competition', v_case);

    -- events_all
    v_ok := v_case in (5, 6);
    begin
      insert into public.event_payments (event_id, child_id, amount, paid_by)
      values (v_event, v_child, 2, v_servant);
      assert v_ok, format('case %s: paid for other child', v_case);
    exception when insufficient_privilege then
      assert not v_ok, format('case %s: payment refused', v_case);
    end;
    begin
      insert into public.event_reservations (event_id, child_id, reserved_by)
      values (v_event, v_child, v_servant);
      assert v_ok, format('case %s: booked other child', v_case);
    exception when insufficient_privilege then
      assert not v_ok, format('case %s: booking refused', v_case);
    end;
    delete from public.event_payments
     where event_id = v_event and child_id = v_mine;
    get diagnostics v_count = row_count;
    assert v_count = 0, format('case %s: deleted another''s payment', v_case);

    -- nobody gives themselves a switch
    if v_case in (1, 2) then
      v_ok := false;
      begin
        update public.profiles set permissions = c_all where id = v_servant;
      exception when insufficient_privilege then v_ok := true;
      end;
      assert v_ok, format('case %s: set own permissions', v_case);
    end if;
  end loop;

  -- ── the خادم عام holds all four with an empty list ─────────────────────
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_general, 'role', 'authenticated')::text, true);
  set local role authenticated;
  assert public.has_permission('view_all_classes')
     and public.has_permission('attendance_all')
     and public.has_permission('competitions')
     and public.has_permission('events_all')
     and public.has_permission('events_create'),
    'general servant lost a right';
  insert into public.events (title, event_date, cost, year_id, created_by)
  values ('g', v_date + 28, 10, v_year, v_general);
  select count(*) into v_count from public.children where id = v_child;
  assert v_count = 1, 'general: see other child';
  update public.attendance_records set mass = false where session_id = v_session;
  get diagnostics v_count = row_count;
  assert v_count = 1, 'general: take attendance';
  select count(*) into v_count from public.competitions where id = v_comp;
  assert v_count = 1, 'general: see competition';
  insert into public.event_reservations (event_id, child_id, reserved_by)
  values (v_event, v_mine, v_general);

  -- ── notifications ──────────────────────────────────────────────────────
  reset role;
  perform set_config('request.jwt.claims', '', true);
  update public.profiles
     set permissions = c_all, is_active = true, is_hidden = false
   where id = v_servant;
  update public.profiles set is_hidden = false where id = v_general;
  delete from public.notifications
   where user_id in (v_servant, v_general)
     and kind in ('competition_added', 'absence_followup', 'missing_info');

  insert into public.competitions (title, week_date, max_mark, year_id, created_by)
  values ('n', v_date + 14, 10, v_year, v_admin);
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind = 'competition_added';
  assert v_count = 1, 'permitted servant not told about a competition';

  perform public.notify_absence_followup(true);
  perform public.notify_absence_followup(true);
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind = 'absence_followup';
  assert v_count <= 1, 'absence reminder sent twice';
  assert v_count = 1 or not exists (
    select 1 from public.notifications
     where user_id = v_general and kind = 'absence_followup'),
    'permitted servant missed the service-wide absence reminder';

  perform public.notify_missing_child_info(true);
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind = 'missing_info';
  assert v_count <= 1, 'missing-data reminder sent twice';
  assert v_count = 1 or not exists (
    select 1 from public.notifications
     where user_id = v_general and kind = 'missing_info'),
    'permitted servant missed the service-wide missing-data reminder';

  update public.profiles set permissions = '{}' where id = v_servant;
  delete from public.notifications
   where user_id = v_servant and kind = 'competition_added';
  insert into public.competitions (title, week_date, max_mark, year_id, created_by)
  values ('m', v_date + 21, 10, v_year, v_admin);
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind = 'competition_added';
  assert v_count = 0, 'a plain servant was told about a competition';

  -- ── another role clears the switches ───────────────────────────────────
  update public.profiles set permissions = c_all where id = v_servant;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.profiles set role = 'general_servant' where id = v_servant;
  reset role;
  assert (select permissions = '{}' from public.profiles where id = v_servant),
    'a role change kept the switches';

  -- ── a notice for each switch added ─────────────────────────────────────
  update public.profiles set role = 'servant', permissions = '{}'
   where id = v_servant;
  delete from public.notifications
   where user_id = v_servant and kind like 'permission_%';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.profiles set permissions = c_all[1:2] where id = v_servant;
  reset role;
  select count(*) into v_count from public.notifications
   where user_id = v_servant
     and kind in ('permission_view_all_classes', 'permission_attendance_all')
     and body <> '';
  assert v_count = 2, 'two switches added, two notices';

  update public.profiles set permissions = c_all where id = v_servant;
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind like 'permission_%';
  assert v_count = 4, 'only the added switches are announced';

  update public.profiles set permissions = c_all, full_name = full_name
   where id = v_servant;
  update public.profiles set permissions = c_all[1:1] where id = v_servant;
  update public.profiles set permissions = '{}' where id = v_servant;
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind like 'permission_%';
  assert v_count = 4, 'saving or removing announces nothing';

  -- ── «إضافة رحلة أو نشاط» ──────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_ok := false;
  begin
    insert into public.events (title, event_date, cost, year_id, created_by)
    values ('no', v_date + 35, 10, v_year, v_servant);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'a plain servant added an event';
  reset role;
  -- on its own, without «كل الفصول»
  perform set_config('request.jwt.claims', '', true);
  update public.profiles set permissions = array['events_create']
   where id = v_servant;
  select count(*) into v_count from public.notifications
   where user_id = v_servant and kind = 'permission_events_create';
  assert v_count = 1, 'no notice for the new switch';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  set local role authenticated;
  insert into public.events (title, event_date, cost, year_id, created_by)
  values ('yes', v_date + 35, 10, v_year, v_servant) returning id into v_new;
  v_ok := false;
  begin
    insert into public.events (title, event_date, cost, year_id, created_by)
    values ('other', v_date + 36, 10, v_year, v_admin);
  exception when insufficient_privilege then v_ok := true;
  end;
  assert v_ok, 'added an event under another name';
  update public.events set title = 'z' where id = v_new;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'edited an event';
  delete from public.events where id = v_new;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'deleted an event';
  select count(*) into v_count from public.children where id = v_child;
  assert v_count = 0, 'adding events opened other classes';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
