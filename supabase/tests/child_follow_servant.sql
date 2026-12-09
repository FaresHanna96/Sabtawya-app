-- توزيع الافتقاد, weekly (20261211001, 20261222018): only the week's absentees
-- are split and evenly, the rule holds, only the class's servants and the admin
-- may assign, the split is not child history, Saturday's reset clears it, and
-- Sunday's push tells each servant whom to call.
-- Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back (no row is
-- kept and no push leaves): «ALL CHECKS PASSED» means it passed, any other
-- message is the failed check.
do $$
declare
  v_sat    date := (now() at time zone 'Africa/Cairo')::date
                   - ((extract(isodow from (now() at time zone 'Africa/Cairo')::date)::integer + 1) % 7);
  v_year   uuid;
  v_class  uuid;
  v_other  uuid;
  v_s      uuid[];
  v_kids   uuid[];
  v_ses0   uuid;
  v_ses1   uuid;
  v_got    text;
  v_n      integer;
  v_m      integer;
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

  -- Two Saturdays: «ولد 1» missed both; «ولد 1، 2، 5، 6، 7» missed this one.
  delete from public.lesson_breaks where break_date in (v_sat - 7, v_sat);
  insert into public.attendance_sessions (class_id, year_id, session_date)
  select v_class, v_year, v_sat + d from unnest(array[-7, 0]) d
  on conflict do nothing;
  select id into v_ses0 from public.attendance_sessions
   where class_id = v_class and session_date = v_sat - 7;
  select id into v_ses1 from public.attendance_sessions
   where class_id = v_class and session_date = v_sat;
  insert into public.attendance_records (session_id, child_id, sunday_school)
  select v_ses0, k, k <> v_kids[1] from unnest(v_kids) k;
  insert into public.attendance_records (session_id, child_id, sunday_school)
  select v_ses1, k, k not in (v_kids[1], v_kids[2], v_kids[5], v_kids[6], v_kids[7])
  from unnest(v_kids) k;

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

  -- A servant of the class: the 5 absentees over 2 servants, nothing saved,
  -- nobody who came.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_s[1], 'role', 'authenticated')::text, true);
  select string_agg(n::text, ',' order by n) into v_got from (
    select count(*) n from public.preview_follow_split(v_class) group by servant_id) x;
  assert v_got = '2,3', 'two servants: ' || coalesce(v_got, 'nothing');
  assert not exists (select 1 from public.preview_follow_split(v_class)
                     where child_id in (v_kids[3], v_kids[4])),
         'a child who came was given out';
  assert not exists (select 1 from public.children
                     where class_id = v_class and follow_servant_id is not null),
         'preview saved';

  -- Shuffled, not by home: each child once, and over 30 tries the same
  -- child goes to both servants.
  select count(*), count(distinct child_id) into v_n, v_m
  from public.preview_follow_split(v_class);
  assert v_n = 5 and v_m = 5, 'a child given twice or left out';
  v_got := '';
  for v_m in 1 .. 30 loop
    select v_got || ',' || servant_id::text into v_got
    from public.preview_follow_split(v_class) where child_id = v_kids[1];
  end loop;
  select count(distinct x) into v_n
  from unnest(string_to_array(trim(leading ',' from v_got), ',')) x;
  assert v_n = 2, 'the split is always the same';

  -- Already called since Saturday: not given out.
  insert into public.child_visit_logs (child_id, visit_type, visit_date)
  values (v_kids[7], 'phone', current_date);
  select count(*) into v_n from public.preview_follow_split(v_class);
  assert v_n = 4, 'called child given out: ' || v_n;
  delete from public.child_visit_logs where child_id = v_kids[7];

  -- 5 over 3.
  delete from public.class_servants where servant_id = v_s[3];
  insert into public.class_servants (class_id, servant_id) values (v_class, v_s[3]);
  select string_agg(n::text, ',' order by n) into v_got from (
    select count(*) n from public.preview_follow_split(v_class) group by servant_id) x;
  assert v_got = '1,2,2', 'three servants: ' || coalesce(v_got, 'nothing');

  -- A servant who is not of the class is refused.
  delete from public.class_servants where class_id = v_class and servant_id = v_s[3];
  insert into public.class_servants (class_id, servant_id) values (v_other, v_s[3]);
  v_denied := false;
  begin
    perform public.assign_follow_servant(array[v_kids[1]], v_s[3]);
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'servant of another class accepted';

  -- Sunday, not split yet: everyone hears who missed and to press the button.
  delete from public.notifications where kind = 'absence_followup';
  perform public.notify_absence_followup(true);
  select body into v_got from public.notifications
   where user_id = v_s[2] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like 'غاب %5 مخدومين في فصل «تجربة ولادي»%'
         and v_got like '%ولد 1 (غايب أسبوعين)%' and v_got like '%ولد 7%'
         and v_got like '%وزّع بالتساوي%' and v_got not like '%ولد 3%',
         'not split: ' || coalesce(v_got, 'nothing');

  -- The split is no change to the child: no history line.
  select count(*) into v_n from public.activity_log
   where entity = 'children' and entity_id = v_kids[1]::text;
  assert public.assign_follow_servant(v_kids[1:2], v_s[1]) = 2, 'assign count';
  assert (select count(*) from public.activity_log
           where entity = 'children' and entity_id = v_kids[1]::text) = v_n,
         'the split went into the history';

  -- Moving a child clears the servant.
  update public.children set class_id = v_other where id = v_kids[2];
  assert (select follow_servant_id from public.children where id = v_kids[2]) is null,
         'move kept the servant';
  update public.children set class_id = v_class where id = v_kids[2];
  perform public.assign_follow_servant(array[v_kids[2]], v_s[1]);

  -- Sunday, split: servant 1 hears their two by name, and the three nobody took.
  delete from public.notifications where kind = 'absence_followup';
  perform public.notify_absence_followup(true);
  select body into v_got from public.notifications
   where user_id = v_s[1] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like 'عليك تفتقد 2 مخدومين من فصل «تجربة ولادي» الأسبوع ده: %'
         and v_got like '%ولد 1 (غايب أسبوعين)%' and v_got like '%ولد 2%'
         and v_got like '%ولسه 3 مخدومين غايبين من غير خادم%'
         and v_got not like '%ولد 5%',
         'servant 1: ' || coalesce(v_got, 'nothing');
  -- Servant 2 took nobody: only the ones nobody took.
  select body into v_got from public.notifications
   where user_id = v_s[2] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like 'في فصل «تجربة ولادي» لسه 3 مخدومين غايبين من غير خادم: %'
         and v_got like '%ولد 5%' and v_got not like '%ولد 1%',
         'servant 2: ' || coalesce(v_got, 'nothing');

  -- Called since Saturday: left out, as the page shows them under «تم».
  insert into public.child_visit_logs (child_id, visit_type, visit_date)
  values (v_kids[2], 'phone', current_date);
  delete from public.notifications where kind = 'absence_followup';
  perform public.notify_absence_followup(true);
  select body into v_got from public.notifications
   where user_id = v_s[1] and ref_id = v_class and kind = 'absence_followup';
  assert v_got like 'عليك تفتقد مخدوم واحد%' and v_got like '%ولد 1%'
         and v_got not like '%ولد 2%',
         'called child named: ' || coalesce(v_got, 'nothing');
  delete from public.child_visit_logs where child_id = v_kids[2];

  -- Everyone taken, none of theirs: no message.
  perform public.assign_follow_servant(v_kids[5:7], v_s[1]);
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

  -- Saturday: the split is cleared for the new week.
  perform public.reset_follow_split();
  assert not exists (select 1 from public.children
                     where class_id = v_class and follow_servant_id is not null),
         'reset kept the split';

  -- Leaving the class clears their children.
  perform public.assign_follow_servant(array[v_kids[5]], v_s[1]);
  delete from public.class_servants where class_id = v_class and servant_id = v_s[1];
  assert not exists (select 1 from public.children where follow_servant_id = v_s[1]),
         'left servant still follows';

  raise exception 'ALL CHECKS PASSED';
end $$;
