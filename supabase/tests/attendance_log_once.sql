-- Checks 20261231008_attendance_log_once on a database with at least one active
-- class, one servant, one admin and a current attendance year. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_servant uuid;
  v_admin   uuid;
  v_year    uuid;
  v_class   uuid;
  v_name    text;
  v_s       uuid;
  v_s2      uuid;
  v_kids    uuid[];
  v_late    uuid;
  v_from    bigint;
  v_n       int;
  l         public.activity_log;
begin
  select id into v_servant from public.profiles
   where role::text = 'servant' and is_active limit 1;
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id into v_year from public.attendance_years where is_current limit 1;
  assert v_servant is not null and v_admin is not null and v_year is not null,
    'needs a servant, an admin and a current year';

  -- A class of its own, on Saturdays far from real data.
  insert into public.classes (name) values ('فصل تجربة السجل')
  returning id, name into v_class, v_name;
  insert into public.attendance_sessions (class_id, year_id, session_date)
  values (v_class, v_year, date '2031-03-08') returning id into v_s;
  insert into public.attendance_sessions (class_id, year_id, session_date)
  values (v_class, v_year, date '2031-03-15') returning id into v_s2;
  with k as (
    insert into public.children (class_id, full_name, gender)
    select v_class, 'تجربة ' || g, 'boy' from generate_series(1, 5) g
    returning id, full_name)
  select array_agg(id order by full_name) into v_kids from k;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  select coalesce(max(id), 0) into v_from from public.activity_log;

  -- Taking attendance the way the app does: one request per kind of mark, then
  -- the absent children.
  insert into public.attendance_records (session_id, child_id, sunday_school)
  values (v_s, v_kids[1], true), (v_s, v_kids[2], true)
  on conflict (session_id, child_id) do update set sunday_school = excluded.sunday_school;
  insert into public.attendance_records (session_id, child_id, mass)
  values (v_s, v_kids[3], true)
  on conflict (session_id, child_id) do update set mass = excluded.mass;
  insert into public.attendance_records (session_id, child_id)
  values (v_s, v_kids[4]), (v_s, v_kids[5])
  on conflict (session_id, child_id) do nothing;

  select count(*) into v_n from public.activity_log
   where id > v_from and entity = 'attendance_records';
  assert v_n = 1, 'one entry per taking, got ' || v_n;
  select * into l from public.activity_log
   where id > v_from and entity = 'attendance_records';
  assert l.actor_id = v_servant and l.actor_name is not null, 'who took it';
  assert l.action = 'insert' and l.entity_id = v_s::text, 'about the session';
  assert l.details ->> 'kind' = 'taking', 'a taking';
  assert l.details ->> 'class_name' = v_name
    and l.details ->> 'session_date' = '2031-03-08', 'class and day';
  assert (l.details ->> 'present')::int = 3 and (l.details ->> 'absent')::int = 2,
    'three came, two did not';
  assert jsonb_array_length(l.details -> 'child_ids') = 5, 'every child is in it';

  -- Each child's own history still shows it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  assert (select count(*) from public.child_change_history(v_kids[5])
           where entity = 'attendance_records') = 1, 'in the child''s history';

  -- Correcting one child is an entry of its own, with the child and the marks.
  select max(id) into v_from from public.activity_log;
  update public.attendance_records set vespers = true
   where session_id = v_s and child_id = v_kids[4];
  select count(*) into v_n from public.activity_log where id > v_from;
  assert v_n = 1, 'a correction is one entry, got ' || v_n;
  select * into l from public.activity_log where id > v_from;
  assert l.action = 'update' and l.actor_id = v_admin
    and l.details ->> 'kind' = 'correction'
    and l.details ->> 'child_id' = v_kids[4]::text
    and l.details ->> 'child_name' = 'تجربة 4'
    and (l.details ->> 'vespers')::boolean, 'names the child and the marks';
  assert (select (details ->> 'present')::int from public.activity_log
           where entity = 'attendance_records' and details ->> 'kind' = 'taking'
             and details ->> 'session_id' = v_s::text) = 3,
    'the taking keeps what was recorded then';

  -- More children in the same save join it.
  update public.attendance_records set mass = false
   where session_id = v_s and child_id = v_kids[3];
  select count(*) into v_n from public.activity_log where id > v_from;
  assert v_n = 1, 'one save, one entry, got ' || v_n;
  select * into l from public.activity_log where id > v_from;
  assert l.details -> 'child_names' = '["تجربة 3", "تجربة 4"]'::jsonb
    and not l.details ? 'child_id', 'names both';
  assert (select count(*) from public.child_change_history(v_kids[3])
           where entity = 'attendance_records') = 2, 'in both histories';

  -- A later correction is a new entry.
  update public.activity_log set created_at = now() - interval '3 minutes'
   where id > v_from;
  update public.attendance_records set confession = true
   where session_id = v_s and child_id = v_kids[4];
  select count(*) into v_n from public.activity_log where id > v_from;
  assert v_n = 2, 'a later correction is apart, got ' || v_n;

  -- A child added after the attendance was taken, by someone else.
  insert into public.children (class_id, full_name, gender)
  values (v_class, 'تجربة جديد', 'boy') returning id into v_late;
  update public.activity_log set created_at = now() - interval '1 hour'
   where details ->> 'session_id' = v_s::text;
  select max(id) into v_from from public.activity_log;
  insert into public.attendance_records (session_id, child_id, mass)
  values (v_s, v_late, true);
  select * into l from public.activity_log where id > v_from;
  assert l.action = 'insert' and l.details ->> 'kind' = 'correction'
    and l.details ->> 'child_id' = v_late::text, 'a late child is named';

  -- One statement over two sessions: one entry each.
  delete from public.attendance_records where session_id = v_s;
  select max(id) into v_from from public.activity_log;
  insert into public.attendance_records (session_id, child_id)
  select s, k from unnest(array[v_s, v_s2]) s, unnest(v_kids) k;
  select count(*) into v_n from public.activity_log
   where id > v_from and details ->> 'kind' = 'taking'
     and (details ->> 'present')::int = 0 and (details ->> 'absent')::int = 5;
  assert v_n = 2, 'one entry per session, got ' || v_n;

  -- A child's own edits are written as before.
  select max(id) into v_from from public.activity_log;
  update public.children set school = 'مدرسة' where id = v_late;
  select * into l from public.activity_log where id > v_from;
  assert l.entity = 'children' and l.details -> 'changed' = '["school"]'::jsonb,
    'a child edit is unchanged';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
