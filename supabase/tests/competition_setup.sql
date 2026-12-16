-- Checks 20261229002_competition_stages on a database with an admin, a servant
-- and a child.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_servant uuid;
  v_child   uuid;
  v_year    uuid;
  v_old     uuid;
  v_setup   jsonb;
  v_next    jsonb;
  v_bad     jsonb;
  v_case    text;
  v_version text;
  v_paper   uuid;
  v_msg     text;
  v_state   text;
  v_count   int;
  v_notes   int;
  v_dates   date[];
  -- 2032-09-04 is a Saturday, far from real data.
  d1 constant date := date '2032-09-04';
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_servant from public.profiles
   where role::text = 'servant' and is_active limit 1;
  select id into v_child from public.children where is_active limit 1;
  assert v_admin is not null and v_servant is not null and v_child is not null,
    'needs an admin, a servant and a child';
  insert into public.attendance_years (name, start_date, end_date, is_current)
  values ('check year', date '2032-09-01', date '2033-08-31', false)
  returning id into v_year;

  -- ── no permission: nothing ─────────────────────────────────────────────
  update public.profiles set permissions = '{}' where id = v_servant;
  insert into public.competition_groups (year_id, position, name)
  values (v_year, 1, 'g');
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  set local role authenticated;
  foreach v_case in array array[
    'select public.competition_setup($1)',
    'select public.save_competition_setup($1, '''', ''{}''::jsonb)',
    'select public.move_competitions($1, ''[]''::jsonb)',
    'select public.delete_competition_group($1, '''', 0)'] loop
    begin
      execute v_case using v_year;
      assert false, 'no permission: ' || v_case;
    exception when insufficient_privilege then null;
    end;
  end loop;
  select count(*) into v_count from public.competition_groups;
  assert v_count = 0, 'no permission: read the groups';
  select count(*) into v_count from public.competition_stages;
  assert v_count = 0, 'no permission: read the stages';
  reset role;
  perform set_config('request.jwt.claims', '', true);
  delete from public.competition_groups where year_id = v_year;

  -- ── a servant with the permission sets the year up ─────────────────────
  update public.profiles
     set permissions = array['view_all_classes', 'competitions']
   where id = v_servant;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  set local role authenticated;

  v_setup := public.competition_setup(v_year);
  assert v_setup -> 'groups' = '[]'::jsonb, 'a new year should be empty';

  reset role;
  select count(*) into v_notes from public.notifications
   where kind = 'competition_added';
  set local role authenticated;
  v_next := public.save_competition_setup(v_year, v_setup ->> 'version',
    jsonb_build_object('groups', jsonb_build_array(jsonb_build_object(
      'name', ' لوقا ', 'levels', '{"first": 80, "second": 50, "third": 1}'::jsonb,
      'stages', jsonb_build_array(
        jsonb_build_object('name', ' الأولى ', 'papers', jsonb_build_array(
          jsonb_build_object('title', 'مقدمة', 'maxMark', 10, 'weekDate', d1),
          jsonb_build_object('title', 'لوقا 1', 'maxMark', 20, 'weekDate', d1 + 7))),
        jsonb_build_object('name', 'التانية', 'papers', jsonb_build_array(
          jsonb_build_object('title', 'لوقا 2', 'maxMark', 10, 'weekDate', d1 + 14))))))));
  assert v_next #>> '{groups,0,name}' = 'لوقا', 'the group';
  assert v_next #>> '{groups,0,levels,first}' = '80', 'the levels were not saved';
  assert v_next #>> '{groups,0,stages,0,name}' = 'الأولى', 'stage 1';
  assert v_next #>> '{groups,0,stages,0,papers,1,title}' = 'لوقا 1', 'paper 2';
  assert v_next #>> '{groups,0,stages,0,papers,1,maxMark}' = '20', 'full mark';
  assert v_next #>> '{groups,0,stages,1,papers,0,weekDate}' = (d1 + 14)::text, 'date';
  assert v_next #>> '{groups,0,stages,1,papers,0,marks}' = '0', 'marks';
  assert v_next ->> 'version' <> v_setup ->> 'version', 'the version is the same';
  select count(*) into v_count from public.competitions
   where year_id = v_year and created_by = v_servant;
  assert v_count = 3, 'year or maker missing';
  reset role;
  select count(*) - v_notes into v_count from public.notifications
   where kind = 'competition_added';
  assert v_count = 0, 'papers of a stage sent notices';

  -- the old way (installed versions): no stage, and everyone is told
  insert into public.competitions (title, week_date, created_by)
  values ('old', d1 + 70, v_admin) returning id into v_old;
  select count(*) - v_notes into v_count from public.notifications
   where kind = 'competition_added';
  assert v_count > 0, 'a paper added the old way sent no notice';
  set local role authenticated;

  -- ── somebody else saved meanwhile ──────────────────────────────────────
  v_version := v_next ->> 'version';
  begin
    perform public.save_competition_setup(v_year, v_setup ->> 'version', v_next);
    assert false, 'an old version was accepted';
  exception when sqlstate 'PT409' then
    get stacked diagnostics v_msg = message_text;
    assert v_msg = 'حد تاني عدّل المسابقات. افتح الصفحة تاني', v_msg;
  end;
  v_next := public.competition_setup(v_year);
  assert jsonb_array_length(v_next -> 'unstaged') = 1, 'the old paper is not listed';
  v_version := v_next ->> 'version';
  v_paper := (v_next #>> '{groups,0,stages,0,papers,0,id}')::uuid;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_paper, v_child, 7, v_servant);
  v_setup := public.competition_setup(v_year);
  assert v_setup ->> 'version' <> v_version, 'a first mark should change the version';
  assert v_setup #>> '{groups,0,stages,0,papers,0,marks}' = '1', 'marks count';

  -- ── refused, with nothing changed ──────────────────────────────────────
  for v_case, v_bad in
    select * from (values
      ('left out a marked paper', v_setup #- '{groups,0,stages,0,papers,0}'),
      ('moved a marked paper', jsonb_set(jsonb_set(v_setup,
         '{groups,0,stages,0,papers,0,weekDate}', to_jsonb(d1 + 7)),
         '{groups,0,stages,0,papers,1,weekDate}', to_jsonb(d1 + 10))),
      ('not a Saturday', jsonb_set(v_setup,
         '{groups,0,stages,0,papers,1,weekDate}', to_jsonb(d1 + 8))),
      ('two on one date', jsonb_set(v_setup,
         '{groups,0,stages,1,papers,0,weekDate}', to_jsonb(d1 + 7))),
      ('a date taken by a paper outside the stages', jsonb_set(v_setup,
         '{groups,0,stages,1,papers,0,weekDate}', to_jsonb(d1 + 70))),
      ('out of order', jsonb_set(jsonb_set(v_setup,
         '{groups,0,stages,0,papers,1,weekDate}', to_jsonb(d1 + 14)),
         '{groups,0,stages,1,papers,0,weekDate}', to_jsonb(d1 + 7))),
      ('no stage name', jsonb_set(v_setup, '{groups,0,stages,0,name}', '"  "')),
      ('no paper name', jsonb_set(v_setup, '{groups,0,stages,0,papers,1,title}', '""')),
      ('full mark 0', jsonb_set(v_setup, '{groups,0,stages,0,papers,1,maxMark}', '0')),
      ('full mark under a mark', jsonb_set(v_setup,
         '{groups,0,stages,0,papers,0,maxMark}', '5')),
      ('levels out of order', jsonb_set(v_setup, '{groups,0,levels}',
         '{"first": 50, "second": 85, "third": 1}')),
      ('a paper twice', jsonb_set(v_setup, '{groups,0,stages,1,papers,0,id}',
         v_setup #> '{groups,0,stages,0,papers,1,id}')),
      ('an unknown paper', jsonb_set(v_setup, '{groups,0,stages,1,papers,0,id}',
         to_jsonb(gen_random_uuid()))),
      ('left out the marked group', jsonb_set(v_setup, '{groups}', '[]')),
      ('no group name', jsonb_set(v_setup, '{groups,0,name}', '" "')),
      ('an unknown group', jsonb_set(v_setup, '{groups,0,id}',
         to_jsonb(gen_random_uuid()))),
      ('a second group before the first one ends', jsonb_set(v_setup, '{groups,1}',
         jsonb_build_object('name', 'x', 'levels', v_setup #> '{groups,0,levels}',
           'stages', jsonb_build_array(jsonb_build_object('name', 'x', 'papers',
             jsonb_build_array(jsonb_build_object('title', 'x', 'maxMark', 10,
               'weekDate', d1 - 7))))))),
      ('an unknown stage', jsonb_set(v_setup, '{groups,0,stages,1,id}',
         to_jsonb(gen_random_uuid())))
    ) as t(what, setup)
  loop
    v_state := null;
    begin
      perform public.save_competition_setup(v_year, v_setup ->> 'version', v_bad);
    exception when others then
      get stacked diagnostics v_state = returned_sqlstate;
    end;
    assert v_state in ('23514', '23505', 'P0002'),
      format('%s: %s', v_case, coalesce(v_state, 'accepted'));
    assert public.competition_setup(v_year) = v_setup, v_case || ': something changed';
  end loop;

  -- ── changing the setup ─────────────────────────────────────────────────
  -- The stages swap names and order, the paper outside joins the last one, and
  -- the old second paper goes.
  v_bad := jsonb_set(v_setup #- '{groups,0,stages,0,papers,1}',
    '{groups,0,stages,1,papers,1}', jsonb_build_object('id', v_old, 'title', 'old',
      'maxMark', 10, 'weekDate', d1 + 70));
  v_next := public.save_competition_setup(v_year, v_setup ->> 'version', v_bad);
  assert jsonb_array_length(v_next #> '{groups,0,stages,0,papers}') = 1
     and jsonb_array_length(v_next #> '{groups,0,stages,1,papers}') = 2
     and v_next -> 'unstaged' = '[]'::jsonb, 'edit: ' || v_next::text;

  -- A stage put in front of the others: the positions shift in one save.
  v_bad := jsonb_set(v_next, '{groups,0,stages}',
    jsonb_build_array(jsonb_build_object('name', 'قبلهم', 'papers', '[]'::jsonb))
      || (v_next #> '{groups,0,stages}'));
  v_next := public.save_competition_setup(v_year, v_next ->> 'version', v_bad);
  assert v_next #>> '{groups,0,stages,0,name}' = 'قبلهم'
     and v_next #>> '{groups,0,stages,2,name}' = 'التانية', 'stage order';

  -- ── a week later, all at once ──────────────────────────────────────────
  v_bad := jsonb_set(v_next, '{groups,0,stages,2,papers}', (v_next #> '{groups,0,stages,2,papers}')
    || (select jsonb_agg(jsonb_build_object('title', 'p' || i, 'maxMark', 10,
              'weekDate', d1 + 70 + 7 * i) order by i) from generate_series(1, 4) i));
  v_next := public.save_competition_setup(v_year, v_next ->> 'version', v_bad);
  perform public.move_competitions(v_year, (
    select jsonb_agg(jsonb_build_object('id', p ->> 'id', 'from', p ->> 'weekDate',
             'to', (p ->> 'weekDate')::date + 7))
      from jsonb_array_elements(v_next #> '{groups,0,stages,2,papers}') p
     where (p ->> 'weekDate')::date >= d1 + 70));
  select array_agg(week_date order by week_date) into v_dates
    from public.competitions where year_id = v_year and week_date > d1 + 14;
  assert v_dates = array[d1 + 77, d1 + 84, d1 + 91, d1 + 98, d1 + 105], v_dates::text;

  begin  -- the same move again: the papers are no longer there
    perform public.move_competitions(v_year, jsonb_build_array(jsonb_build_object(
      'id', v_old, 'from', d1 + 70, 'to', d1 + 77)));
    assert false, 'moved from an old date';
  exception when sqlstate 'PT409' then null;
  end;
  begin
    perform public.move_competitions(v_year, jsonb_build_array(jsonb_build_object(
      'id', v_paper, 'from', d1, 'to', d1 + 7)));
    assert false, 'moved a paper that has marks';
  exception when check_violation then null;
  end;
  begin
    perform public.move_competitions(v_year, jsonb_build_array(jsonb_build_object(
      'id', v_old, 'from', d1 + 77, 'to', d1 + 85)));
    assert false, 'moved to a Sunday';
  exception when check_violation then null;
  end;

  -- ── a second group ─────────────────────────────────────────────────────
  v_setup := public.competition_setup(v_year);
  v_next := public.save_competition_setup(v_year, v_setup ->> 'version',
    jsonb_set(v_setup, '{groups,1}', jsonb_build_object(
      'name', 'أعمال', 'levels', '{"first": 90, "second": 60, "third": 30}'::jsonb,
      'stages', jsonb_build_array(jsonb_build_object('name', 'الأولى', 'papers',
        jsonb_build_array(jsonb_build_object('title', 'أعمال 1', 'maxMark', 10,
          'weekDate', d1 + 140)))))));
  assert v_next #>> '{groups,0,levels,first}' = '80'
     and v_next #>> '{groups,1,levels,first}' = '90', 'levels of each group';
  assert jsonb_array_length(v_next #> '{groups,1,stages}') = 1
     and v_next #>> '{groups,1,stages,0,papers,0,title}' = 'أعمال 1'
     and v_next #> '{groups,0,stages}' = v_setup #> '{groups,0,stages}',
    'the stages of each group';
  begin  -- the first group can't run into the second
    perform public.move_competitions(v_year, (
      select jsonb_agg(jsonb_build_object('id', p ->> 'id', 'from', p ->> 'weekDate',
               'to', (p ->> 'weekDate')::date + 70))
        from jsonb_array_elements(v_next #> '{groups,0,stages,2,papers}') p
       where (p ->> 'weekDate')::date >= d1 + 70));
    assert false, 'two groups mixed';
  exception when check_violation then null;
  end;

  -- ── deleting a group ───────────────────────────────────────────────────
  begin
    perform public.delete_competition_group(
      (v_next #>> '{groups,0,id}')::uuid, v_next ->> 'version', 1);
    assert false, 'a servant deleted marks';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.delete_competition_group(
      (v_next #>> '{groups,1,id}')::uuid, v_setup ->> 'version', 0);
    assert false, 'deleted from an old version';
  exception when sqlstate 'PT409' then null;
  end;
  perform public.delete_competition_group(
    (v_next #>> '{groups,1,id}')::uuid, v_next ->> 'version', 0);
  v_setup := public.competition_setup(v_year);
  assert jsonb_array_length(v_setup -> 'groups') = 1
     and v_setup -> 'unstaged' = '[]'::jsonb, 'a blank group stayed';

  -- An installed version moving a paper by hand keeps it in its stage's year.
  update public.competitions set week_date = date '2031-03-08' where id = v_old;
  select count(*) into v_count from public.competitions
   where id = v_old and year_id = v_year;
  assert v_count = 1, 'a paper left its stage''s year';

  -- The admin deletes one with marks, knowing how many.
  v_setup := public.competition_setup(v_year);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  begin
    perform public.delete_competition_group(
      (v_setup #>> '{groups,0,id}')::uuid, v_setup ->> 'version', 0);
    assert false, 'deleted marks nobody was told about';
  exception when sqlstate 'PT409' then null;
  end;
  perform public.delete_competition_group(
    (v_setup #>> '{groups,0,id}')::uuid, v_setup ->> 'version', 1);
  select count(*) into v_count from public.competitions where year_id = v_year;
  assert v_count = 0, 'the group left papers behind';
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
