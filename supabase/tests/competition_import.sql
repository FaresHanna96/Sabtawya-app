-- Checks 20261229003_competition_import on a database with an admin, a servant
-- and two children.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_general uuid;
  v_a       uuid;
  v_b       uuid;
  v_year    uuid;
  v_test    uuid;
  v_kept    uuid;
  v_first   uuid;
  v_version text;
  v_setup   jsonb;
  v_marks   jsonb;
  v_result  jsonb;
  v_count   int;
  v_notes   int;
  -- 2032-09-04 is a Saturday, far from real data.
  d1 constant date := date '2032-09-04';
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_general from public.profiles
   where role::text = 'servant' and is_active limit 1;
  select id into v_a from public.children where is_active order by id limit 1;
  select id into v_b from public.children where is_active order by id offset 1 limit 1;
  assert v_admin is not null and v_general is not null and v_b is not null,
    'needs an admin, a servant and two children';
  update public.profiles set role = 'general_servant' where id = v_general;
  insert into public.attendance_years (name, start_date, end_date, is_current)
  values ('check year', date '2032-09-01', date '2033-08-31', false)
  returning id into v_year;
  -- Two old tests without a stage, one with a mark.
  insert into public.competitions (title, week_date, max_mark, created_by, year_id)
  values ('old test', d1, 10, v_admin, v_year) returning id into v_test;
  insert into public.competitions (title, week_date, max_mark, created_by, year_id)
  values ('kept test', d1 + 70, 10, v_admin, v_year) returning id into v_kept;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_test, v_a, 4, v_admin);
  select count(*) into v_notes from public.notifications;

  v_setup := jsonb_build_object(
    'levels', '{"first": 85, "second": 50, "third": 1}'::jsonb,
    'stages', jsonb_build_array(
      jsonb_build_object('name', 'one', 'papers', jsonb_build_array(
        jsonb_build_object('title', 'p1', 'maxMark', 10, 'weekDate', d1),
        jsonb_build_object('title', 'p2', 'maxMark', 10, 'weekDate', d1 + 7))),
      jsonb_build_object('name', 'two', 'papers', jsonb_build_array(
        jsonb_build_object('title', 'p3', 'maxMark', 10, 'weekDate', d1 + 14)))));
  v_marks := jsonb_build_array(
    jsonb_build_object('stage', 0, 'paper', 0, 'childId', v_a, 'mark', 10),
    jsonb_build_object('stage', 0, 'paper', 1, 'childId', v_a, 'mark', 0),
    jsonb_build_object('stage', 1, 'paper', 0, 'childId', v_b, 'mark', 7));

  -- ── the admin only ─────────────────────────────────────────────────────
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_general, 'role', 'authenticated')::text, true);
  set local role authenticated;
  v_version := public.competition_setup(v_year) ->> 'version';
  begin
    perform public.import_competition_marks(
      v_year, v_version, v_setup, array[v_test], v_marks);
    assert false, 'a general servant imported';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  -- ── all or nothing ─────────────────────────────────────────────────────
  begin
    perform public.import_competition_marks(v_year, v_version, v_setup,
      array[v_test], jsonb_set(v_marks, '{2,mark}', '11'));
    assert false, 'a mark of 11 was taken';
  exception when check_violation then null;
  end;
  begin  -- a paper the setup doesn't have
    perform public.import_competition_marks(v_year, v_version, v_setup,
      array[v_test], jsonb_set(v_marks, '{2,paper}', '5'));
    assert false, 'a mark went to no paper';
  exception when check_violation then null;
  end;
  begin  -- two lines of the sheet on one child
    perform public.import_competition_marks(v_year, v_version, v_setup,
      array[v_test], v_marks || jsonb_set(v_marks -> 0, '{mark}', '3'));
    assert false, 'two marks for one child in one paper';
  exception when check_violation then null;
  end;
  begin
    perform public.import_competition_marks(v_year, 'old', v_setup,
      array[v_test], v_marks);
    assert false, 'saved over someone else''s change';
  exception when sqlstate 'PT409' then null;
  end;
  select count(*) into v_count from public.competitions where year_id = v_year;
  assert v_count = 2, 'a refused import left something: ' || v_count;
  select count(*) into v_count from public.competition_marks where competition_id = v_test;
  assert v_count = 1, 'a refused import deleted a mark';

  -- ── the setup, the deletion and the marks in one call ──────────────────
  v_result := public.import_competition_marks(
    v_year, v_version, v_setup, array[v_test], v_marks);
  assert v_result = '{"added": 3, "kept": 0}'::jsonb, v_result::text;
  select count(*) into v_count from public.competitions where id = v_test;
  assert v_count = 0, 'the old test is still there';
  select count(*) into v_count from public.competitions
   where id = v_kept and stage_id is null and week_date = d1 + 70;
  assert v_count = 1, 'the other old test changed';
  -- p1 took the deleted one's Saturday.
  select id into v_first from public.competitions
   where year_id = v_year and title = 'p1' and week_date = d1;
  assert v_first is not null, 'p1 is not on the first Saturday';
  select count(*) into v_count
    from public.competition_marks m
    join public.competitions c on c.id = m.competition_id
   where c.year_id = v_year and m.marked_by = v_admin and m.class_name is not null
     and (c.title, m.child_id, m.mark) in
         (('p1', v_a, 10), ('p2', v_a, 0), ('p3', v_b, 7));
  assert v_count = 3, 'marks on the wrong paper or child: ' || v_count;

  -- ── again: only what is missing ────────────────────────────────────────
  update public.competition_marks set mark = 9, marked_by = v_admin
   where competition_id = v_first and child_id = v_a;
  v_version := public.competition_setup(v_year) ->> 'version';
  v_result := public.import_competition_marks(v_year, v_version, null, null,
    v_marks || jsonb_build_array(
      jsonb_build_object('stage', 0, 'paper', 1, 'childId', v_b, 'mark', 5)));
  assert v_result = '{"added": 1, "kept": 3}'::jsonb, 'again: ' || v_result::text;
  select mark into v_count from public.competition_marks
   where competition_id = v_first and child_id = v_a;
  assert v_count = 9, 'the mark corrected in the app was lost';

  -- ── deleting is for papers outside the stages ──────────────────────────
  begin
    perform public.import_competition_marks(
      v_year, v_version, null, array[v_first], '[]'::jsonb);
    assert false, 'deleted a paper of a stage';
  exception when check_violation then null;
  end;
  reset role;

  select count(*) - v_notes into v_count from public.notifications;
  assert v_count = 0, 'the import sent notices: ' || v_count;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
