-- Checks 20261231006 and 20261231007 (class servants read المسابقات, and which
-- papers were held) on DEV: needs an admin, a
-- servant of a class with children, another class with children, and a current
-- year. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed.
do $$
declare
  v_admin   uuid;
  v_servant uuid;
  v_own     uuid;
  v_mine    uuid;
  v_other   uuid;
  v_year    uuid;
  v_group   uuid;
  v_stage   uuid;
  v_paper   uuid;
  v_theirs  uuid;
  v_empty   uuid;
  v_case    text;
  v_n       int;
  v_all     boolean;
  v_ok      boolean;
begin
  select id into v_admin from public.profiles
   where role = 'admin' and is_active limit 1;
  select p.id, cs.class_id into v_servant, v_own
    from public.profiles p
    join public.class_servants cs on cs.servant_id = p.id
   where p.role = 'servant' and p.is_active
     and exists (select 1 from public.children c
                  where c.class_id = cs.class_id and c.is_active)
   limit 1;
  select id into v_mine from public.children
   where class_id = v_own and is_active limit 1;
  select c.id into v_other from public.children c
   where c.is_active and not exists (
     select 1 from public.class_servants cs
      where cs.class_id = c.class_id and cs.servant_id = v_servant) limit 1;
  select id into v_year from public.attendance_years where is_current;
  assert v_admin is not null and v_mine is not null and v_other is not null
     and v_year is not null, 'the database is missing what this needs';

  -- One closed stage: both children marked, both have the gift.
  insert into public.competition_groups (year_id, name, position)
  values (v_year, 'اختبار', 99) returning id into v_group;
  insert into public.competition_stages (year_id, group_id, name, position, closed_at)
  values (v_year, v_group, 'اختبار', 99, now()) returning id into v_stage;
  insert into public.competitions
    (title, week_date, max_mark, year_id, stage_id, created_by)
  values ('اختبار', date '2031-03-08', 10, v_year, v_stage, v_admin)
  returning id into v_paper;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_paper, v_mine, 5, v_admin), (v_paper, v_other, 6, v_admin);
  -- One only the other class handed in, and one nobody did.
  insert into public.competitions
    (title, week_date, max_mark, year_id, stage_id, created_by)
  values ('اختبار', date '2031-03-22', 10, v_year, v_stage, v_admin)
  returning id into v_theirs;
  insert into public.competitions
    (title, week_date, max_mark, year_id, stage_id, created_by)
  values ('اختبار', date '2031-03-29', 10, v_year, v_stage, v_admin)
  returning id into v_empty;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_theirs, v_other, 6, v_admin);
  insert into public.competition_stage_gifts (child_id, stage_id, given_by)
  values (v_mine, v_stage, v_admin), (v_other, v_stage, v_admin);
  update public.events set leader_id = null where leader_id = v_servant;

  foreach v_case in array array['class', 'leader', 'all_classes', 'competitions', 'inactive'] loop
    reset role;
    perform set_config('request.jwt.claims', '', true);
    update public.profiles
       set is_active = v_case <> 'inactive',
           permissions = case v_case
             when 'all_classes' then array['view_all_classes']
             when 'competitions' then array['view_all_classes', 'competitions']
             else '{}'::text[] end
     where id = v_servant;
    delete from public.events where title = 'رحلة اختبار';
    if v_case = 'leader' then
      insert into public.events (title, event_date, cost, year_id, created_by, leader_id)
      values ('رحلة اختبار', (now() at time zone 'Africa/Cairo')::date, 0,
              v_year, v_admin, v_servant);
    end if;
    v_all := v_case in ('all_classes', 'competitions');
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
    set local role authenticated;

    -- The setup: everyone who is active.
    select (select count(*) from public.competition_groups where id = v_group)
         + (select count(*) from public.competition_stages where id = v_stage)
         + (select count(*) from public.competitions where id = v_paper) into v_n;
    assert v_n = case when v_case = 'inactive' then 0 else 3 end,
      format('%s: reads %s of the group, stage and paper', v_case, v_n);

    -- Which papers were held, whoever's marks they are.
    select count(*) into v_n from public.competitions c
     where c.id in (v_paper, v_theirs, v_empty)
       and c.has_marks = (c.id <> v_empty);
    assert v_n = case when v_case = 'inactive' then 0 else 3 end,
      format('%s: %s of 3 papers say rightly if they were held', v_case, v_n);
    select count(*) into v_n from public.competition_marks
     where competition_id = v_theirs;
    assert (v_n = 1) = v_all, format('%s: reads the marks behind it', v_case);

    -- Marks and gifts: their own children's, or all with a switch.
    if v_case = 'leader' then
      assert exists (select 1 from public.children where id = v_other),
        'the leader case is not set up: the other child is hidden';
    end if;
    select count(*) into v_n from public.competition_marks
     where competition_id = v_paper and child_id = v_mine;
    assert (v_n = 1) = (v_case <> 'inactive'), format('%s: own mark %s', v_case, v_n);
    select count(*) into v_n from public.competition_marks
     where competition_id = v_paper and child_id = v_other;
    assert (v_n = 1) = v_all, format('%s: other class''s mark %s', v_case, v_n);
    select count(*) into v_n from public.competition_stage_gifts
     where stage_id = v_stage and child_id = v_mine;
    assert (v_n = 1) = (v_case <> 'inactive'), format('%s: own gift %s', v_case, v_n);
    select count(*) into v_n from public.competition_stage_gifts
     where stage_id = v_stage and child_id = v_other;
    assert (v_n = 1) = v_all, format('%s: other class''s gift %s', v_case, v_n);

    if v_case in ('class', 'leader', 'all_classes') then
      -- Read-only: no marks, papers or stages.
      update public.competition_marks set mark = 1, marked_by = v_servant
       where competition_id = v_paper;
      get diagnostics v_n = row_count;
      assert v_n = 0, format('%s: changed %s marks', v_case, v_n);
      delete from public.competition_marks where competition_id = v_paper;
      get diagnostics v_n = row_count;
      assert v_n = 0, format('%s: deleted %s marks', v_case, v_n);
      update public.competitions set title = 'x' where id = v_paper;
      get diagnostics v_n = row_count;
      assert v_n = 0, format('%s: renamed a paper', v_case);
      v_ok := false;
      begin
        insert into public.competitions (title, week_date, max_mark, year_id, created_by)
        values ('x', date '2031-03-15', 10, v_year, v_servant);
      exception when insufficient_privilege then v_ok := true;
      end;
      assert v_ok, format('%s: added a paper', v_case);
      v_ok := false;
      begin
        perform public.set_competition_stage_closed(v_stage, false);
      exception when insufficient_privilege then v_ok := true;
      end;
      assert v_ok, format('%s: opened a stage', v_case);

      -- The gift: their own class only, off and on again.
      delete from public.competition_stage_gifts
       where stage_id = v_stage and child_id = v_other;
      get diagnostics v_n = row_count;
      assert v_n = 0, format('%s: took another class''s gift back', v_case);
      delete from public.competition_stage_gifts
       where stage_id = v_stage and child_id = v_mine;
      get diagnostics v_n = row_count;
      assert v_n = 1, format('%s: could not take own gift back', v_case);
      insert into public.competition_stage_gifts (child_id, stage_id)
      values (v_mine, v_stage);
    end if;
  end loop;

  reset role;
  assert not has_function_privilege('anon', 'public.has_marks(public.competitions)', 'execute'),
    'has_marks is open to anyone without an account';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
