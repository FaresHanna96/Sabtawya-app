-- Checks 20261206001_holiday_reason on a database with at least one active admin.
-- Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_servant uuid := gen_random_uuid();
  v_class   uuid;
  -- Far-off Saturdays nothing else uses.
  v_day     date := date '2031-01-04';
  v_next    date := date '2031-01-11';
  v_row     public.lesson_breaks;
  v_count   int;
  v_title   text;
  v_body    text;

  -- The servant's lesson notices, then emptied for the next step.
  v_read constant text :=
    'select count(*)::int, max(title), max(body) from public.notifications
      where user_id = $1 and kind = ''lesson_changed''';
begin
  assert exists (select 1 from public.profiles
                  where role::text = 'admin' and is_active), 'needs an admin';

  -- Only the made-up servant below can receive anything.
  update public.profiles set is_active = false where role::text <> 'admin';
  insert into auth.users (id, email, raw_user_meta_data)
  values (v_servant, v_servant || '@sabtawya.test', '{"full_name": "اختبار"}');
  update public.profiles set is_active = true, role = 'servant'
   where id = v_servant;
  select id into v_class from public.classes where is_active limit 1;
  insert into public.class_servants (class_id, servant_id)
  values (v_class, v_servant);
  delete from public.lesson_breaks where break_date in (v_day, v_next);
  delete from public.notifications where user_id = v_servant;

  -- The wording.
  assert public.lesson_break_title('holiday', 'feast', 'عيد الصليب')
         = 'إجازة: عيد الصليب', 'title: feast';
  assert public.lesson_break_title('holiday', 'other', 'امتحانات')
         = 'إجازة: امتحانات', 'title: other';
  assert public.lesson_break_title('holiday', null, null) = 'إجازة', 'title: none';
  assert public.lesson_break_title('activity', null, null)
         = 'نشاط ترفيهي', 'title: activity';
  assert public.lesson_break_title('activity', 'trip', null)
         = 'نشاط ترفيهي: رحلة', 'title: activity trip';
  assert public.lesson_break_title('activity', 'party', null)
         = 'نشاط ترفيهي: حفلة', 'title: party';
  assert public.lesson_break_title('activity', 'fun_day', null)
         = 'نشاط ترفيهي: يوم ترفيهي', 'title: fun day';

  -- A new holiday: stored, trimmed, and named in the notice.
  insert into public.lesson_breaks (break_date, shift, kind, reason, reason_detail)
  values (v_day, false, 'holiday', 'feast', '  عيد الصليب  ');
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason = 'feast' and v_row.reason_detail = 'عيد الصليب',
    'the reason is stored';
  execute v_read into v_count, v_title, v_body using v_servant;
  assert v_count = 1, 'one notice for a new day';
  assert v_title like 'إجازة: عيد الصليب %2031-01-04', 'new title: ' || v_title;
  delete from public.notifications where user_id = v_servant;

  -- Only the reason changes: one «changed» notice naming it.
  update public.lesson_breaks set reason = 'other', reason_detail = 'امتحانات'
   where break_date = v_day;
  execute v_read into v_count, v_title, v_body using v_servant;
  assert v_count = 1, 'one notice for a changed reason';
  assert v_title like '%إجازة: امتحانات%', 'changed title: ' || v_title;
  delete from public.notifications where user_id = v_servant;

  -- An older app saves the day again without naming the reason: it stays.
  insert into public.lesson_breaks (break_date, shift, kind, attendance_taken)
  values (v_day, false, 'holiday', false)
  on conflict (break_date) do update
    set shift = excluded.shift, kind = excluded.kind,
        attendance_taken = excluded.attendance_taken;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason = 'other' and v_row.reason_detail = 'امتحانات',
    'an older app keeps the reason';
  execute v_read into v_count, v_title, v_body using v_servant;
  assert v_count = 0, 'nothing changed, no notice';

  -- An older app turns it into a نشاط ترفيهي: the day's reason stays.
  update public.lesson_breaks set kind = 'activity' where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason = 'other' and v_row.reason_detail = 'امتحانات',
    'a نشاط ترفيهي keeps the reason';
  execute v_read into v_count, v_title, v_body using v_servant;
  assert v_title like '%نشاط ترفيهي: امتحانات%', 'activity title: ' || v_title;
  delete from public.notifications where user_id = v_servant;

  -- A reason the kind of day does not offer is dropped.
  update public.lesson_breaks
     set kind = 'holiday', reason = 'feast', reason_detail = 'عيد الصليب'
   where break_date = v_day;
  update public.lesson_breaks set kind = 'activity' where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason is null and v_row.reason_detail is null,
    'a نشاط ترفيهي is not a feast';
  update public.lesson_breaks set reason = 'party', reason_detail = 'x'
   where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason = 'party' and v_row.reason_detail is null, 'party';
  update public.lesson_breaks set reason = 'fun_day' where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason = 'fun_day', 'fun day';
  update public.lesson_breaks set kind = 'holiday' where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason is null, 'an إجازة is not a fun day';
  delete from public.notifications where user_id = v_servant;

  -- A trip is a نشاط ترفيهي's, never an إجازة's, and takes no detail.
  update public.lesson_breaks set reason = 'trip' where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason is null, 'an إجازة is not a trip';
  update public.lesson_breaks
     set kind = 'activity', reason = 'trip', reason_detail = 'x'
   where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason = 'trip' and v_row.reason_detail is null, 'trip';

  -- A feast or «other» without its detail is no reason.
  update public.lesson_breaks set reason = 'other', reason_detail = '   '
   where break_date = v_day;
  select * into v_row from public.lesson_breaks where break_date = v_day;
  assert v_row.reason is null and v_row.reason_detail is null, 'blank detail';

  -- An older app's new holiday still saves, with no reason.
  insert into public.lesson_breaks (break_date, shift) values (v_next, true);
  select * into v_row from public.lesson_breaks where break_date = v_next;
  assert v_row.kind = 'holiday' and v_row.reason is null, 'older app insert';

  -- What is refused.
  begin
    update public.lesson_breaks set reason = 'picnic' where break_date = v_next;
    assert false, 'an unknown reason must be refused';
  exception when check_violation then null;
  end;
  begin
    update public.lesson_breaks
       set reason = 'other', reason_detail = repeat('ا', 41)
     where break_date = v_next;
    assert false, 'a long detail must be refused';
  exception when check_violation then null;
  end;

  -- The Friday notice names it too.
  delete from public.lesson_breaks where break_date = v_next;
  insert into public.lesson_breaks (break_date, shift, kind, reason, reason_detail)
  values (v_next, false, 'holiday', 'feast', 'سبت لعازر');
  delete from public.notifications where user_id = v_servant;
  perform public.notify_lesson_prep(true, v_next - 1);
  execute v_read into v_count, v_title, v_body using v_servant;
  assert v_count = 1, 'one Friday notice';
  assert v_body like 'بكرة إجازة: سبت لعازر%', 'Friday body: ' || v_body;

  assert not has_function_privilege('anon',
    'public.lesson_break_title(text,text,text)', 'execute'), 'anon';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
