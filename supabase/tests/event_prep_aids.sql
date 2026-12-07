-- Checks 20261222013_event_prep_aids on a database with an admin, two active
-- servants and a current year.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin uuid;
  v_s1    uuid;   -- the prep is asked of them
  v_s2    uuid;   -- not on the prep; later the activity's leader
  v_year  uuid;
  v_event uuid;
  v_prep  uuid;
  v_count int;
  v_ok    boolean;
  v_list  jsonb;
  v_date  date := date '2031-03-08';
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_s1 from public.profiles
   where role::text = 'servant' and is_active and not is_hidden
   order by id limit 1;
  select id into v_s2 from public.profiles
   where role::text in ('servant', 'general_servant') and is_active
     and not is_hidden and id <> v_s1
   order by id limit 1;
  select id into v_year from public.attendance_years where is_current;
  assert v_admin is not null and v_s1 is not null and v_s2 is not null
     and v_year is not null, 'needs an admin, two servants and a year';

  insert into public.events (title, event_date, cost, year_id, created_by)
  values ('t-aids', v_date, 10, v_year, v_admin) returning id into v_event;
  insert into public.event_preps (event_id, assigned_by, title)
  values (v_event, v_admin, 'كلمة') returning id into v_prep;
  insert into public.event_prep_servants (prep_id, servant_id)
  values (v_prep, v_s1);

  -- ── The servant on the prep ─────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s1, 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.event_prep_aids (prep_id, from_manager, kind, title, url)
  values (v_prep, false, 'link', 'فيديو', 'https://example.com/v');

  v_ok := true;
  begin
    insert into public.event_prep_aids (prep_id, from_manager, kind, title, url)
    values (v_prep, true, 'link', 'x', 'https://example.com/x');
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a servant added a manager aid';

  v_ok := true;
  begin
    insert into public.event_prep_aids (prep_id, from_manager, kind, title, url)
    values (v_prep, false, 'link', 'x', 'javascript:alert(1)');
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a bad link was kept';

  v_ok := true;
  begin
    insert into public.event_prep_aids (prep_id, from_manager, kind, title, url,
                                        storage_path)
    values (v_prep, false, 'link', 'x', 'https://example.com/x', 'a/b.png');
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a link with a file was kept';

  -- ── Another servant, not on the prep ────────────────────────────────────
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s2, 'role', 'authenticated')::text, true);
  set local role authenticated;

  select count(*) into v_count from public.event_prep_aids where prep_id = v_prep;
  assert v_count = 0, 'a servant not on the prep saw its aids';

  v_ok := true;
  begin
    insert into public.event_prep_aids (prep_id, from_manager, kind, title, url)
    values (v_prep, false, 'link', 'x', 'https://example.com/x');
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a servant not on the prep added an aid';

  -- ── The same servant as the activity's leader ───────────────────────────
  reset role;
  -- Only the admin chooses the leader (events_guard_leader_edit).
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  update public.events set leader_id = v_s2 where id = v_event;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s2, 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.event_prep_aids (prep_id, from_manager, kind, title, url)
  values (v_prep, true, 'link', 'مرجع القائد', 'https://example.com/l');
  select count(*) into v_count from public.event_prep_aids where prep_id = v_prep;
  assert v_count = 2, 'the leader does not see both aids';

  -- The leader cannot remove the servant's own aid.
  delete from public.event_prep_aids
   where prep_id = v_prep and not from_manager;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'the leader removed the servant''s aid';

  -- ── The admin ───────────────────────────────────────────────────────────
  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;

  insert into public.event_prep_aids (prep_id, from_manager, kind, title,
                                      storage_path, mime)
  values (v_prep, true, 'file', 'صورة', v_prep || '/x.png', 'image/png');

  -- ── Accepted: the servant can no longer change aids, the admin still can ─
  reset role;
  update public.event_preps set status = 'accepted' where id = v_prep;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s1, 'role', 'authenticated')::text, true);
  set local role authenticated;

  v_ok := true;
  begin
    insert into public.event_prep_aids (prep_id, from_manager, kind, title, url)
    values (v_prep, false, 'link', 'x', 'https://example.com/x');
  exception when others then v_ok := false;
  end;
  assert not v_ok, 'a servant added an aid to an accepted prep';

  delete from public.event_prep_aids where prep_id = v_prep and not from_manager;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'a servant removed an aid of an accepted prep';

  -- The list the app reads carries all three aids, for the servant too.
  v_list := public.event_prep_list(v_event);
  assert jsonb_array_length(v_list) = 1, 'the servant does not see the prep';
  assert jsonb_array_length(v_list -> 0 -> 'aids') = 3,
    format('expected 3 aids in the list, got %s', v_list -> 0 -> 'aids');
  assert (v_list -> 0 -> 'aids' -> 0 ->> 'from_manager')::boolean = false,
    'aids are not in the order they were added';

  reset role;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  set local role authenticated;
  delete from public.event_prep_aids where prep_id = v_prep and from_manager;
  get diagnostics v_count = row_count;
  assert v_count = 2, 'the admin could not remove the manager aids';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
