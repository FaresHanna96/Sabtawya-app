-- Checks 20261215001_year_end on a database with at least one active admin, a
-- current year and the classes «3 ولاد» … «6 ولاد».
-- Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_year    public.attendance_years;
  v_new     uuid;
  v_six     uuid;
  v_five    uuid;
  v_child   uuid;
  v_session uuid;
  v_servant uuid := gen_random_uuid();
  v_day     date;
  v_classes int;
  v_next    jsonb := jsonb_build_object(
    'name', 'سنة اختبار القفل', 'startDate', '2031-10-04', 'endDate', '2032-06-26',
    'pointsSundaySchool', 5, 'pointsVespers', 5, 'pointsMass', 5, 'pointsConfession', 5);
  v_failed  boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  select * into v_year from public.attendance_years where is_current;
  update public.attendance_years set promoted_at = null where id = v_year.id;
  select id into v_six from public.classes where is_active and name = '6 ولاد';
  select id into v_five from public.classes where is_active and name = '5 ولاد';
  assert v_six is not null and v_five is not null, 'needs 5 and 6 ولاد';

  insert into auth.users (id, email, raw_user_meta_data)
  values (v_servant, v_servant || '@sabtawya.test', '{"full_name": "اختبار"}');
  update public.profiles set is_active = true, role = 'servant' where id = v_servant;
  insert into public.class_servants (class_id, servant_id) values (v_six, v_servant);

  -- A 6th grader with the most points there could be.
  insert into public.children (class_id, full_name, gender)
  values (v_six, 'طفل اختبار قفل السنة', 'boy') returning id into v_child;
  select id into v_session from public.attendance_sessions s
   where s.class_id = v_six and s.year_id = v_year.id
     and s.session_date <= current_date
     and not exists (select 1 from public.lesson_breaks b where b.break_date = s.session_date)
   order by s.session_date desc limit 1;
  assert v_session is not null, 'needs a past Saturday for 6 ولاد';
  delete from public.attendance_records r
   using public.attendance_sessions s
   where s.id = r.session_id and s.class_id = v_six and s.year_id = v_year.id;
  insert into public.attendance_records (session_id, child_id, sunday_school, vespers, mass)
  values (v_session, v_child, true, true, true);

  assert exists (select 1 from public.year_end_awards(v_year.id)
                  where child_id = v_child and title = 'نجم السنة'), 'award: star';
  assert exists (select 1 from public.year_end_awards(v_year.id)
                  where child_id = v_child and title = 'مواظب'), 'award: regular';

  -- Up to and including the end date it refuses; the preview still works.
  v_day := (now() at time zone 'Africa/Cairo')::date;
  update public.attendance_years
     set start_date = least(start_date, v_day - 30), end_date = v_day
   where id = v_year.id;
  select count(*) into v_classes from public.classes;
  assert jsonb_array_length(public.close_year(p_dry_run => true) -> 'moves') > 0, 'preview';
  assert (select count(*) from public.classes) = v_classes, 'preview changed something';
  v_failed := false;
  begin
    perform public.close_year(v_next);
  exception when others then v_failed := true;
  end;
  assert v_failed, 'closed on the end date';

  update public.attendance_years set end_date = v_day - 1 where id = v_year.id;

  -- A failure at the last step undoes everything before it.
  v_failed := false;
  begin
    perform public.close_year(v_next, jsonb_build_array(
      jsonb_build_object('servantId', v_servant, 'className', 'فصل مش موجود')));
  exception when others then v_failed := true;
  end;
  assert v_failed, 'unknown class accepted';
  assert (select name from public.classes where id = v_six) = '6 ولاد', 'half done: class';
  assert not exists (select 1 from public.attendance_years where name = v_next ->> 'name'),
    'half done: year';

  perform public.close_year(
    v_next,
    jsonb_build_array(jsonb_build_object('servantId', v_servant, 'className', '3 ولاد')),
    jsonb_build_array(jsonb_build_object('childId', v_child, 'title', 'نجم السنة')));

  select id into v_new from public.attendance_years where is_current;
  assert (select name from public.attendance_years where id = v_new) = v_next ->> 'name',
    'new year not current';
  assert (select promoted_at from public.attendance_years where id = v_year.id) is not null,
    'old year not marked';
  assert (select name from public.classes where id = v_six) = '6 ولاد ' || v_year.name,
    'archive name';
  assert (select name from public.classes where id = v_five) = '6 ولاد', '5 did not move';
  assert not exists (select 1 from public.attendance_sessions
                      where class_id = v_six and year_id = v_new),
    'archived class has new Saturdays';
  assert not exists (select 1 from public.attendance_sessions s
                       join public.classes c on c.id = s.class_id
                      where c.is_active and c.name = '3 ولاد' and s.year_id = v_year.id),
    'new 3 class has old Saturdays';
  assert exists (select 1 from public.attendance_sessions s
                   join public.classes c on c.id = s.class_id
                  where c.is_active and c.name = '3 ولاد' and s.year_id = v_new),
    'new 3 class has no Saturdays';
  assert (select c.name from public.class_servants cs
            join public.classes c on c.id = cs.class_id
           where cs.servant_id = v_servant) = '3 ولاد', 'servant not moved';
  assert (select class_name from public.year_awards
           where year_id = v_year.id and child_id = v_child) = '6 ولاد', 'award not kept';
  assert not exists (select 1 from public.attendance_records r
                       join public.attendance_sessions s on s.id = r.session_id
                      where s.year_id = v_new), 'new year does not start at zero';

  -- The new year is not over, and the closed one cannot be closed again.
  v_failed := false;
  begin
    perform public.close_year(v_next);
  exception when others then v_failed := true;
  end;
  assert v_failed, 'closed twice';
  update public.attendance_years set is_current = false where id = v_new;
  update public.attendance_years set is_current = true where id = v_year.id;
  v_failed := false;
  begin
    perform public.close_year(p_dry_run => true);
  exception when unique_violation then v_failed := true;
  end;
  assert v_failed, 'promoted year accepted again';

  -- Only the admin.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  v_failed := false;
  begin
    perform public.close_year(p_dry_run => true);
  exception when insufficient_privilege then v_failed := true;
  end;
  assert v_failed, 'a servant may close the year';

  raise exception 'ALL CHECKS PASSED';
end $$;
