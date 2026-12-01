-- Checks what the «غاب 1» pill rests on: absent_streak = 1 in
-- v_child_attendance_streak means "missed the class's LAST lesson Saturday and
-- came the one before". A no-lesson Saturday, a future one and one whose
-- attendance is not taken yet do not move "last Saturday". Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back (no row is
-- kept and no push leaves): «ALL CHECKS PASSED» means it passed, any other
-- message is the failed check.
do $$
declare
  -- The last Saturday up to today, as the view counts today.
  v_sat    date := current_date - ((extract(isodow from current_date)::integer + 1) % 7);
  v_class  uuid;
  v_year   uuid;
  v_once   uuid;
  v_twice  uuid;
  v_came   uuid;
  v_s      uuid;
  v_s1     uuid;
  v_s2     uuid;
  v_next   uuid;
  v_got    text;

begin
  select id into v_year from public.attendance_years where is_current limit 1;
  assert v_year is not null, 'needs a current year';

  delete from public.lesson_breaks
   where break_date in (v_sat - 14, v_sat - 7, v_sat, v_sat + 7);

  -- A class of its own, so only the sessions below count.
  insert into public.classes (name) values ('تجربة غاب مرة') returning id into v_class;
  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة غاب سبت', 'boy') returning id into v_once;
  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة غاب سبتين', 'boy') returning id into v_twice;
  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة حضر', 'boy') returning id into v_came;

  -- A new class may come with its sessions already.
  insert into public.attendance_sessions (class_id, year_id, session_date)
  select v_class, v_year, v_sat + d from unnest(array[-14, -7, 0, 7]) d
  on conflict do nothing;
  select id into v_s2 from public.attendance_sessions
   where class_id = v_class and session_date = v_sat - 14;
  select id into v_s1 from public.attendance_sessions
   where class_id = v_class and session_date = v_sat - 7;
  select id into v_s from public.attendance_sessions
   where class_id = v_class and session_date = v_sat;
  select id into v_next from public.attendance_sessions
   where class_id = v_class and session_date = v_sat + 7;

  insert into public.attendance_records (session_id, child_id, sunday_school)
  values (v_s2, v_once, true), (v_s2, v_twice, true), (v_s2, v_came, true),
         (v_s1, v_once, true), (v_s1, v_twice, false), (v_s1, v_came, true);

  -- The last Saturday is not taken yet: the one before is still the last.
  select string_agg(absent_streak::text, ',' order by
           array_position(array[v_once, v_twice, v_came], child_id))
    into v_got from public.v_child_attendance_streak
   where class_id = v_class and year_id = v_year;
  assert v_got = '0,1,0', 'untaken Saturday: ' || v_got;

  -- Taken: one missed it, one missed two, one came.
  insert into public.attendance_records (session_id, child_id, sunday_school)
  values (v_s, v_once, false), (v_s, v_twice, false), (v_s, v_came, true);
  select string_agg(absent_streak::text, ',' order by
           array_position(array[v_once, v_twice, v_came], child_id))
    into v_got from public.v_child_attendance_streak
   where class_id = v_class and year_id = v_year;
  assert v_got = '1,2,0', 'last Saturday: ' || v_got;

  -- Rows on a future Saturday say nothing.
  insert into public.attendance_records (session_id, child_id)
  values (v_next, v_once), (v_next, v_twice), (v_next, v_came);
  select string_agg(absent_streak::text, ',' order by
           array_position(array[v_once, v_twice, v_came], child_id))
    into v_got from public.v_child_attendance_streak
   where class_id = v_class and year_id = v_year;
  assert v_got = '1,2,0', 'future Saturday: ' || v_got;

  -- The last Saturday turns out to be a holiday: it drops out, even with
  -- attendance saved on it.
  insert into public.lesson_breaks (break_date, shift, kind)
  values (v_sat, false, 'holiday');
  select string_agg(absent_streak::text, ',' order by
           array_position(array[v_once, v_twice, v_came], child_id))
    into v_got from public.v_child_attendance_streak
   where class_id = v_class and year_id = v_year;
  assert v_got = '0,1,0', 'holiday: ' || v_got;

  -- An activity day whose attendance is taken counts like any Saturday.
  update public.lesson_breaks
     set kind = 'activity', attendance_taken = true
   where break_date = v_sat;
  select string_agg(absent_streak::text, ',' order by
           array_position(array[v_once, v_twice, v_came], child_id))
    into v_got from public.v_child_attendance_streak
   where class_id = v_class and year_id = v_year;
  assert v_got = '1,2,0', 'counted activity day: ' || v_got;

  raise exception 'ALL CHECKS PASSED';
end $$;
