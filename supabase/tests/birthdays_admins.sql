-- Checks 20261231005_birthdays_admins_10am. Run on DEV only, on a database with
-- an admin and two servants:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back (no row is
-- kept and no push leaves): «ALL CHECKS PASSED» means it passed, any other
-- message is the failed check.
do $$
declare
  v_today    date := (now() at time zone 'Africa/Cairo')::date;
  v_admin    uuid;
  v_servant  uuid;
  v_servant2 uuid;
  v_body     text;
  v_n        integer;
begin
  select id into v_admin from public.profiles
  where role = 'admin' and is_active and not is_hidden limit 1;
  select id into v_servant from public.profiles
  where role = 'servant' and is_active and not is_hidden order by id limit 1;
  select id into v_servant2 from public.profiles
  where role = 'servant' and is_active and not is_hidden and id <> v_servant
  order by id limit 1;
  assert v_admin is not null and v_servant2 is not null,
    'needs an admin and two servants';

  -- Only the admin was born today.
  update public.children set birth_date = null;
  update public.profiles set birth_date = null;
  update public.profiles set full_name = 'تجربة امين', birth_date = v_today
  where id = v_admin;
  delete from public.notifications where kind = 'birthdays';

  -- The two jobs: 07 and 08 UTC, one of which is 10:00 in Cairo.
  select count(*) into v_n from cron.job
  where active and (jobname, schedule) in
    (('daily-birthdays', '0 7,8 * * *'), ('daily-servant-birthdays', '2 7,8 * * *'));
  assert v_n = 2, 'the cron jobs are not at 07 and 08 UTC';

  -- Unforced, they act only in Cairo's 10 AM hour.
  perform public.notify_birthdays();
  perform public.notify_servant_birthdays();
  select count(*) into v_n from public.notifications where kind = 'birthdays';
  assert (v_n > 0) = (extract(hour from now() at time zone 'Africa/Cairo') = 10),
    'wrong hour check';
  delete from public.notifications where kind = 'birthdays';

  -- The servants hear about the admin; the admin does not hear about himself.
  perform public.notify_birthdays(true);
  perform public.notify_servant_birthdays(true);
  select body into v_body from public.notifications
  where user_id = v_servant and kind = 'birthdays';
  assert v_body = E'الخدام: تجربة امين\nمتنساش تعيّد عليهم',
    'servant not told about the admin: ' || coalesce(v_body, 'none');
  assert not exists (select 1 from public.notifications
                     where user_id = v_admin and kind = 'birthdays'),
    'the admin was told about their own birthday';

  -- A second run the same day adds nothing.
  select count(*) into v_n from public.notifications where kind = 'birthdays';
  perform public.notify_birthdays(true);
  perform public.notify_servant_birthdays(true);
  assert v_n = (select count(*) from public.notifications where kind = 'birthdays'),
    'told twice in a day';

  -- Another admin hears about both the admin and a servant born today.
  delete from public.notifications where kind = 'birthdays';
  update public.profiles set role = 'admin' where id = v_servant2;
  update public.profiles set full_name = 'تجربة خادم', birth_date = v_today
  where id = v_servant;
  perform public.notify_birthdays(true);
  select body into v_body from public.notifications
  where user_id = v_servant2 and kind = 'birthdays';
  assert v_body = E'الخدام: تجربة امين، تجربة خادم\nمتنساش تعيّد عليهم',
    'other admin wrong: ' || coalesce(v_body, 'none');
  select body into v_body from public.notifications
  where user_id = v_admin and kind = 'birthdays';
  assert v_body = E'الخدام: تجربة خادم\nمتنساش تعيّد عليهم',
    'birthday admin should hear only about the servant: ' || coalesce(v_body, 'none');

  -- A hidden account is never announced.
  delete from public.notifications where kind = 'birthdays';
  update public.profiles set is_hidden = true where id = v_admin;
  perform public.notify_servant_birthdays(true);
  perform public.notify_birthdays(true);
  assert not exists (select 1 from public.notifications
                     where kind = 'birthdays' and body like '%تجربة امين%'),
    'a hidden account was announced';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
