-- Checks 20261204001_names_and_birthdays_reminder on a database with at least
-- one active class with a servant. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back (no row is
-- kept and no push leaves): «ALL CHECKS PASSED» means it passed, any other
-- message is the failed check.
do $$
declare
  c         record;
  v_class   uuid;
  v_servant uuid;
  v_admin   uuid;
  v_body    text;
  v_n       integer;
begin
  -- The same cases as test/person_name_test.dart.
  for c in select * from (values
    ('', 0, null),
    ('مينا عادل', 2, null),
    ('  مينا   عادل  فهمي  ', 3, null),
    ('مينا عبد المسيح', 2, null),
    ('مينا عادل عبد المسيح', 3, null),
    ('مينا أبو سيفين', 2, null),
    ('مينا ابى سيفين فهمي', 3, null),
    ('ام النور عادل', 2, null),
    ('مينا ماري جرجس', 2, null),
    ('مينا مارى مينا فهمي', 3, null),
    ('مار يوحنا عادل', 2, null),
    ('مينا ماري عادل', 3, null),
    ('مينا عادل عبد', 2, null),
    ('مينا عادل .', 2, null),
    ('مينا عادل عبدالمسيح', 3, null),
    ('ماري جرجس حنا', 3, 'girl'),
    ('ماري جرجس حنا', 2, 'boy'),
    ('ماري جرجس حنا', 2, null),
    ('مريم ماري جرجس', 2, 'girl')
  ) as t(name, parts, gender) loop
    assert public.person_name_parts(c.name, c.gender::public.person_gender) = c.parts,
      format('"%s" (%s): expected %s parts, got %s', c.name, c.gender, c.parts,
             public.person_name_parts(c.name, c.gender::public.person_gender));
  end loop;

  select cs.class_id, cs.servant_id into v_class, v_servant
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  limit 1;
  select id into v_admin from public.profiles
  where is_active and not is_hidden and role = 'admin' limit 1;
  assert v_class is not null and v_admin is not null,
    'needs a class with a servant and an admin';

  delete from public.notifications
  where kind in ('profile_incomplete', 'missing_info');

  -- The servant: short name, no birth date, no mobile. The admin: complete.
  update public.profiles
     set full_name = 'تجربة خادم', birth_date = null, mobile = null
  where id = v_servant;
  update public.profiles
     set full_name = 'تجربة امين خدمة', birth_date = date '1990-01-01',
         mobile = '01000000000'
  where id = v_admin;

  perform public.notify_incomplete_profiles(true);
  select body into v_body from public.notifications
  where user_id = v_servant and kind = 'profile_incomplete';
  assert v_body =
    'اكتب اسمك ثلاثي وضيف تاريخ ميلادك وضيف رقم موبايلك من «بياناتي».',
    'own reminder wrong: ' || coalesce(v_body, 'none');
  assert not exists (select 1 from public.notifications
                     where user_id = v_admin and kind = 'profile_incomplete'),
    'a complete profile was reminded';
  v_n := public.notify_incomplete_profiles(true);
  assert v_n = 0, 'reminded twice in a day';

  -- Only the birth date missing.
  delete from public.notifications where kind = 'profile_incomplete';
  update public.profiles
     set full_name = 'تجربة خادم كامل', mobile = '01000000000'
  where id = v_servant;
  perform public.notify_incomplete_profiles(true);
  select body into v_body from public.notifications
  where user_id = v_servant and kind = 'profile_incomplete';
  assert v_body = 'ضيف تاريخ ميلادك من «بياناتي».',
    'birthday-only reminder wrong: ' || coalesce(v_body, 'none');

  -- A child whose record is complete but for the name.
  insert into public.children (
    class_id, full_name, gender, birth_date, mobile, mother_name, father_name,
    confession_father, school, address)
  values (v_class, 'تجربة ولد', 'boy', date '2016-01-01', '01000000000',
          'ام', 'اب', 'ابونا', 'مدرسة', 'عنوان');
  perform public.notify_missing_child_info(true);
  select body into v_body from public.notifications
  where user_id = v_servant and kind = 'missing_info';
  assert v_body like '%محتاج الاسم ثلاثي%',
    'class reminder does not mention names: ' || coalesce(v_body, 'none');

  raise exception 'ALL CHECKS PASSED';
end;
$$;
