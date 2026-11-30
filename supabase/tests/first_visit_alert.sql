-- Checks 20261202001_first_visit_alert on a database with at least one active
-- class with a servant, and a current attendance year. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back (no row is
-- kept and no push leaves): «ALL CHECKS PASSED» means it passed, any other
-- message is the failed check.
do $$
declare
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  -- The last two Saturdays up to today, and one long past.
  v_sat    date := v_today - ((extract(isodow from v_today)::integer + 1) % 7);
  v_prev   date;
  v_old    date;
  v_class  uuid;
  v_year   uuid;
  v_servants int;
  v_boy    uuid;
  v_girl   uuid;
  v_late   uuid;
  v_s      uuid;
  v_sp     uuid;
  v_so     uuid;
  v_n      int;
begin
  v_prev := v_sat - 7;
  v_old := v_sat - 28;

  select cs.class_id, count(*) into v_class, v_servants
  from public.class_servants cs
  join public.classes c on c.id = cs.class_id and c.is_active
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
  group by cs.class_id limit 1;
  select id into v_year from public.attendance_years where is_current limit 1;
  assert v_class is not null and v_year is not null,
    'needs a class with a servant and a current year';

  insert into public.attendance_sessions (class_id, year_id, session_date)
  select v_class, v_year, d from unnest(array[v_sat, v_prev, v_old]) d
  on conflict do nothing;
  select id into v_s from public.attendance_sessions
   where class_id = v_class and year_id = v_year and session_date = v_sat;
  select id into v_sp from public.attendance_sessions
   where class_id = v_class and year_id = v_year and session_date = v_prev;
  select id into v_so from public.attendance_sessions
   where class_id = v_class and year_id = v_year and session_date = v_old;
  assert not exists (select 1 from public.attendance_sessions
                      where id in (v_s, v_sp, v_so) and children_off),
    'one of the Saturdays used has no lesson';

  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة ولد', 'boy') returning id into v_boy;
  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة بنت', 'girl') returning id into v_girl;
  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة قديم', 'boy') returning id into v_late;

  -- An absence is not a visit.
  insert into public.attendance_records (session_id, child_id)
  values (v_sp, v_boy);
  select count(*) into v_n from public.notifications
   where kind = 'first_visit' and child_id = v_boy;
  assert v_n = 0, 'an absence alerted';

  -- The first mark (even only القداس) tells every servant of the class.
  insert into public.attendance_records (session_id, child_id, mass)
  values (v_s, v_boy, true);
  select count(*) into v_n from public.notifications
   where kind = 'first_visit' and child_id = v_boy and ref_id = v_class
     and title = 'أول مرة يحضر، اتصل بأهله'
     and body like 'تجربة ولد (فصل %';
  assert v_n = v_servants, 'first visit: ' || v_n || ' of ' || v_servants;

  -- Saved again, unticked and ticked: still once.
  update public.attendance_records set mass = false
   where session_id = v_s and child_id = v_boy;
  update public.attendance_records set sunday_school = true
   where session_id = v_s and child_id = v_boy;
  select count(*) into v_n from public.notifications
   where kind = 'first_visit' and child_id = v_boy;
  assert v_n = v_servants, 'alerted twice';

  -- A mark set by an update counts, and the words follow a girl.
  insert into public.attendance_records (session_id, child_id)
  values (v_s, v_girl);
  update public.attendance_records set sunday_school = true
   where session_id = v_s and child_id = v_girl;
  select count(*) into v_n from public.notifications
   where kind = 'first_visit' and child_id = v_girl
     and title = 'أول مرة تحضر، اتصل بأهلها';
  assert v_n = v_servants, 'girl by update';

  -- An old Saturday filled in later says nothing, and the child who was there
  -- then is not new this week either.
  insert into public.attendance_records (session_id, child_id, sunday_school)
  values (v_so, v_late, true);
  insert into public.attendance_records (session_id, child_id, sunday_school)
  values (v_s, v_late, true);
  select count(*) into v_n from public.notifications
   where kind = 'first_visit' and child_id = v_late;
  assert v_n = 0, 'an old visit alerted';

  assert not has_table_privilege('authenticated', 'public.first_visit_alerts', 'select'),
    'bookkeeping is readable';

  raise exception 'ALL CHECKS PASSED';
end $$;
