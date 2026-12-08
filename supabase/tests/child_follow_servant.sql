-- «ولادي» (20261211001): the split is even, the rule holds, only the class's
-- servants and the admin may assign, and Sunday's push names the right children.
-- Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back (no row is
-- kept and no push leaves): «ALL CHECKS PASSED» means it passed, any other
-- message is the failed check.
do $$
declare
  v_sat    date := current_date - ((extract(isodow from current_date)::integer + 1) % 7);
  v_year   uuid;
  v_class  uuid;
  v_other  uuid;
  v_s      uuid[];
  v_kids   uuid[];
  v_ses0   uuid;
  v_ses1   uuid;
  v_got    text;
  v_n      integer;
  v_denied boolean;
begin
  select id into v_year from public.attendance_years where is_current limit 1;
  assert v_year is not null, 'needs a current year';

  -- Three servant accounts, taken off their classes for the length of the test.
  select array_agg(id) into v_s from (
    select id from public.profiles
    where is_active and not is_hidden
    order by id limit 3) x;
  assert cardinality(v_s) = 3, 'needs three profiles';
  update public.profiles set role = 'servant' where id = any (v_s);
  delete from public.class_servants where servant_id = any (v_s);

  insert into public.classes (name) values ('تجربة ولادي') returning id into v_class;
  insert into public.classes (name) values ('تجربة تانية') returning id into v_other;
  insert into public.class_servants (class_id, servant_id)
  values (v_class, v_s[1]), (v_class, v_s[2]);
  insert into public.class_servants (class_id, servant_id) values (v_other, v_s[3]);

  insert into public.children (class_id, full_name, gender)
  select v_class, 'ولد ' || i, 'boy' from generate_series(1, 7) i;
  select array_agg(id order by full_name) into v_kids
  from public.children where class_id = v_class;

  -- A servant of another class may neither preview nor assign.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s[3], 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.assign_follow_servant(v_kids, v_s[1]);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'outsider could assign';
  v_denied := false;
  begin
    perform * from public.preview_follow_split(v_class);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'outsider could preview';

  -- A servant of the class: 7 children over 2 servants, nothing saved.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s[1], 'role', 'authenticated')::text, true);
  select string_agg(n::text, ',' order by n) into v_got from (
    select count(*) n from public.preview_follow_split(v_class) group by servant_id) x;
  assert v_got = '3,4', 'two servants: ' || v_got;
  assert not exists (select 1 from public.children
                     where class_id = v_class and follow_servant_id is not null),
         'preview saved';

  -- 7 over 3.
  delete from public.class_servants where servant_id = v_s[3];
  insert into public.class_servants (class_id, servant_id) values (v_class, v_s[3]);
  select string_agg(n::text, ',' order by n) into v_got from (
    select count(*) n from public.preview_follow_split(v_class) group by servant_id) x;
  assert v_got = '2,2,3', 'three servants: ' || v_got;

  -- Nearby homes go to the same servant.
  update public.children set latitude = 30.00, longitude = 31.00
   where id in (v_kids[1], v_kids[4]);
  update public.children set latitude = 30.30, longitude = 31.30
   where id in (v_kids[2], v_kids[5]);
  select count(distinct servant_id) into v_n
  from public.preview_follow_split(v_class)
  where child_id in (v_kids[2], v_kids[5]);
  assert v_n = 1, 'neighbours split';

  -- A servant who is not of the class is refused.
  delete from public.class_servants where class_id = v_class and servant_id = v_s[3];
  insert into public.class_servants (class_id, servant_id) values (v_other, v_s[3]);
  v_denied := false;
  begin
    perform public.assign_follow_servant(array[v_kids[1]], v_s[3]);
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'servant of another class accepted';

  assert public.assign_follow_servant(v_kids[1:3], v_s[1]) = 3, 'assign count';
  perform public.assign_follow_servant(v_kids[4:5], v_s[2]);

  -- Moving a child clears the servant.
  update public.children set class_id = v_other where id = v_kids[3];
  assert (select follow_servant_id from public.children where id = v_kids[3]) is null,
         'move kept the servant';
  update public.children set class_id = v_class where id = v_kids[3];

  -- Saturday: servant 1's two, none of servant 2's, and one nobody follows miss.
  delete from public.lesson_breaks where break_date in (v_sat - 7, v_sat);
  insert into public.attendance_sessions (class_id, year_id, session_date)
  select v_class, v_year, v_sat + d from unnest(array[-7, 0]) d
  on conflict do nothing;
  select id into v_ses0 from public.attendance_sessions
   where class_id = v_class and session_date = v_sat - 7;
  select id into v_ses1 from public.attendance_sessions
   where class_id = v_class and session_date = v_sat;
  insert into public.attendance_records (session_id, child_id, sunday_school)
  select v_ses0, k, true from unnest(v_kids) k;
  insert into public.attendance_records (session_id, child_id, sunday_school)
  select v_ses1, k, k not in (v_kids[1], v_kids[2], v_kids[6]) from unnest(v_kids) k;

  delete from public.notifications where kind = 'absence_followup';
  perform public.notify_absence_followup(true);

  select body into v_got from public.notifications
   where user_id = v_s[1] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like 'غاب %2 من مخدوميك في فصل «%' and v_got like '%ولد 1%' and v_got like '%ولد 2%'
         and v_got like '%وكمان واحد ملهمش خادم متابع%' and v_got not like '%ولد 6%',
         'servant 1: ' || coalesce(v_got, 'nothing');
  select body into v_got from public.notifications
   where user_id = v_s[2] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like '%ملهمش خادم متابع%' and v_got like '%ولد 6%' and v_got not like '%ولد 1%',
         'servant 2: ' || coalesce(v_got, 'nothing');

  -- Called since Saturday: left out, as the page shows them under «تم».
  insert into public.child_visit_logs (child_id, visit_type, visit_date)
  values (v_kids[2], 'phone', current_date);
  delete from public.notifications where kind = 'absence_followup';
  perform public.notify_absence_followup(true);
  select body into v_got from public.notifications
   where user_id = v_s[1] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like '%واحد من مخدوميك%' and v_got like '%ولد 1%' and v_got not like '%ولد 2%',
         'called child named: ' || coalesce(v_got, 'nothing');
  delete from public.child_visit_logs where child_id = v_kids[2];

  -- Nothing of theirs and nothing unassigned: no message.
  perform public.assign_follow_servant(array[v_kids[6]], v_s[1]);
  delete from public.notifications where kind = 'absence_followup';
  perform public.notify_absence_followup(true);
  assert not exists (select 1 from public.notifications
                     where user_id = v_s[2] and ref_id = v_class and kind = 'absence_followup'),
         'servant 2 told about others';

  -- Thursday: only my absent children with no call or visit since Saturday.
  delete from public.notifications where kind = 'absence_followup';
  insert into public.child_visit_logs (child_id, visit_type, visit_date)
  values (v_kids[1], 'phone', current_date);
  perform public.notify_follow_reminder(true);
  select body into v_got from public.notifications
   where user_id = v_s[1] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like '%ولد 2%' and v_got like '%ولد 6%' and v_got not like '%ولد 1%',
         'thursday: ' || coalesce(v_got, 'nothing');
  assert not exists (select 1 from public.notifications
                     where user_id = v_s[2] and kind = 'absence_followup'),
         'thursday told servant 2';

  -- Leaving the class clears their children.
  delete from public.class_servants where class_id = v_class and servant_id = v_s[1];
  assert not exists (select 1 from public.children where follow_servant_id = v_s[1]),
         'left servant still follows';

  raise exception 'ALL CHECKS PASSED';
end $$;
