-- Checks 20261229001_competition_marks_rules on a database with an admin, a
-- servant of a class, a child of another class and a current year.
-- Run on DEV only:
--   npx supabase db query --linked --yes --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_servant uuid;
  v_child   uuid;
  v_child2  uuid;
  v_class   uuid;
  v_class2  uuid;
  v_name    text;
  v_year    uuid;
  v_year2   uuid;
  v_comp    uuid;
  v_new     uuid;
  v_got     uuid;
  v_text    text;
  v_msg     text;
  v_count   int;
  -- Far from real data.
  v_date    date := date '2031-03-08';
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_servant from public.profiles
   where role::text = 'servant' and is_active limit 1;
  select id into v_year from public.attendance_years where is_current;
  select ch.id, c.id, c.name into v_child, v_class, v_name
    from public.children ch join public.classes c on c.id = ch.class_id
   where ch.is_active and c.is_active limit 1;
  select id into v_child2 from public.children
   where is_active and id <> v_child limit 1;
  select id into v_class2 from public.classes
   where is_active and id <> v_class limit 1;
  assert v_admin is not null and v_servant is not null and v_year is not null
     and v_child2 is not null and v_class2 is not null,
    'needs an admin, a servant, two children, two classes and a year';

  insert into public.competitions (title, week_date, max_mark, year_id, created_by)
  values ('t', v_date, 10, v_year, v_admin) returning id into v_comp;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_comp, v_child, 5, v_admin), (v_comp, v_child2, 6, v_admin);

  -- ── without the permission: nothing ────────────────────────────────────
  update public.profiles set permissions = '{}' where id = v_servant;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  set local role authenticated;
  update public.competition_marks set mark = 1, marked_by = v_servant
   where competition_id = v_comp;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'no permission: changed a mark';
  delete from public.competition_marks where competition_id = v_comp;
  get diagnostics v_count = row_count;
  assert v_count = 0, 'no permission: removed a mark';
  reset role;

  -- ── with it: any mark, always under their own name ─────────────────────
  perform set_config('request.jwt.claims', '', true);
  update public.profiles
     set permissions = array['view_all_classes', 'competitions']
   where id = v_servant;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  set local role authenticated;

  update public.competition_marks set mark = 7, marked_by = v_servant
   where competition_id = v_comp and child_id = v_child;
  get diagnostics v_count = row_count;
  assert v_count = 1, 'could not correct the admin''s mark';

  begin
    update public.competition_marks set mark = 8, marked_by = v_admin
     where competition_id = v_comp and child_id = v_child;
    assert false, 'saved under another name';
  exception when insufficient_privilege then null;
  end;

  -- What the app sends: one upsert over the admin's mark.
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_comp, v_child2, 9, v_servant)
  on conflict (competition_id, child_id)
  do update set mark = excluded.mark, marked_by = excluded.marked_by;
  select marked_by into v_got from public.competition_marks
   where competition_id = v_comp and child_id = v_child2 and mark = 9;
  assert v_got = v_servant, 'the upsert did not keep the last saver';

  -- ── limits ─────────────────────────────────────────────────────────────
  begin
    update public.competition_marks set mark = 11, marked_by = v_servant
     where competition_id = v_comp and child_id = v_child;
    assert false, 'a mark over the full mark was accepted';
  exception when check_violation then
    get stacked diagnostics v_msg = message_text;
    assert v_msg = 'الدرجة أكبر من درجة المسابقة (10)', v_msg;
  end;
  update public.competition_marks set mark = 10, marked_by = v_servant
   where competition_id = v_comp and child_id = v_child;
  begin
    update public.competitions set max_mark = 9 where id = v_comp;
    assert false, 'the full mark went under a saved mark';
  exception when check_violation then
    get stacked diagnostics v_msg = message_text;
    assert v_msg = 'فيه درجات أكبر من 9. عدّلها الأول', v_msg;
  end;
  update public.competitions set max_mark = 20 where id = v_comp;

  delete from public.competition_marks
   where competition_id = v_comp and child_id = v_child2;
  get diagnostics v_count = row_count;
  assert v_count = 1, 'could not remove a mark';

  -- ── the year is filled by the database ─────────────────────────────────
  insert into public.competitions (title, week_date, created_by)
  values ('u', v_date + 7, v_servant) returning year_id into v_got;
  assert v_got = v_year, 'a date in no year should take the current one';
  reset role;
  perform set_config('request.jwt.claims', '', true);

  insert into public.attendance_years (name, start_date, end_date, is_current)
  values ('check year', date '2032-09-01', date '2033-08-31', false)
  returning id into v_year2;
  insert into public.competitions (title, week_date, created_by)
  values ('w', date '2032-10-02', v_admin) returning id, year_id into v_new, v_got;
  assert v_got = v_year2, 'the year should come from the date';
  insert into public.competitions (title, week_date, year_id, created_by)
  values ('x', date '2032-10-09', v_year, v_admin) returning year_id into v_got;
  assert v_got = v_year, 'a year that was given should stay';
  update public.competitions set week_date = date '2032-10-16'
   where id = v_comp returning year_id into v_got;
  assert v_got = v_year2, 'moving a paper to another year should move its year';
  update public.competitions set title = 'y' where id = v_comp;

  -- ── the class name on the mark ─────────────────────────────────────────
  select class_name into v_text from public.competition_marks
   where competition_id = v_comp and child_id = v_child;
  assert v_text = v_name, format('class name: %s, not %s', v_text, v_name);
  update public.children set class_id = v_class2 where id = v_child;
  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  values (v_comp, v_child, 3, v_admin)
  on conflict (competition_id, child_id)
  do update set mark = excluded.mark, marked_by = excluded.marked_by;
  select class_name into v_text from public.competition_marks
   where competition_id = v_comp and child_id = v_child and mark = 3;
  assert v_text = v_name, 'a later correction changed the class name';

  select count(*) into v_count from public.competitions where year_id is null;
  assert v_count = 0, 'a paper has no year';
  select count(*) into v_count from public.competition_marks where class_name is null;
  assert v_count = 0, 'a mark has no class name';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
