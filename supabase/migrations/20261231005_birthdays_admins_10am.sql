-- Birthday notifications: two changes.
--
-- 1. An admin's birthday is announced too. Both digests only looked at the
--    roles servant and general_servant, so nobody was told about an admin's.
--    Hidden accounts are left out, and nobody is told about their own birthday.
-- 2. They go out at 10 AM in Cairo instead of 7 AM (8 AM in summer). Cron runs on
--    UTC, so each job fires at 07 and 08 UTC and acts only in Cairo's 10 AM hour.
--    p_force is for trying it by hand.

-- The new parameter makes a new signature: drop the old one, or a call without
-- arguments would be ambiguous.
drop function if exists public.notify_birthdays();
drop function if exists public.notify_servant_birthdays();

-- The admins: every child and every colleague.
create or replace function public.notify_birthdays(p_force boolean default false)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_now      timestamp := now() at time zone 'Africa/Cairo';
  v_today    date := v_now::date;
  v_year     int  := extract(year from v_today);
  v_leap     boolean := (v_year % 4 = 0 and v_year % 100 <> 0) or v_year % 400 = 0;
  v_children text;
begin
  if not p_force and extract(hour from v_now) <> 10 then
    return;
  end if;

  select string_agg(full_name, '، ' order by full_name) into v_children
  from public.children
  where is_active and birth_date is not null
    and (
      (extract(month from birth_date) = extract(month from v_today)
       and extract(day from birth_date) = extract(day from v_today))
      or (not v_leap and extract(month from birth_date) = 2
          and extract(day from birth_date) = 29
          and extract(month from v_today) = 2 and extract(day from v_today) = 28)
    );

  -- One digest per admin per day, even if the job runs twice.
  insert into public.notifications (user_id, kind, title, body)
  select a.id, 'birthdays', 'عيد ميلاد النهارده 🎂',
         concat_ws(E'\n',
           case when v_children is not null then 'المخدومين: ' || v_children end,
           case when peers.names is not null then 'الخدام: ' || peers.names end,
           'متنساش تعيّد عليهم')
  from public.profiles a
  left join lateral (
    select string_agg(o.full_name, '، ' order by o.full_name) as names
    from public.profiles o
    where o.is_active and not o.is_hidden and o.id <> a.id
      and o.role in ('servant', 'general_servant', 'admin')
      and o.birth_date is not null
      and (
        (extract(month from o.birth_date) = extract(month from v_today)
         and extract(day from o.birth_date) = extract(day from v_today))
        or (not v_leap and extract(month from o.birth_date) = 2
            and extract(day from o.birth_date) = 29
            and extract(month from v_today) = 2 and extract(day from v_today) = 28)
      )
  ) peers on true
  where a.role = 'admin' and a.is_active
    and (v_children is not null or peers.names is not null)
    and not exists (
      select 1 from public.notifications n
      where n.user_id = a.id and n.kind = 'birthdays'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
end;
$function$;

-- The servants: the children they may see, and every colleague.
create or replace function public.notify_servant_birthdays(p_force boolean default false)
returns void
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_year  int  := extract(year from v_today);
  v_leap  boolean := (v_year % 4 = 0 and v_year % 100 <> 0) or v_year % 400 = 0;
begin
  if not p_force and extract(hour from v_now) <> 10 then
    return;
  end if;

  insert into public.notifications (user_id, kind, title, body)
  select s.id, 'birthdays', 'عيد ميلاد النهارده 🎂',
         concat_ws(E'\n',
           case when kids.names is not null then 'المخدومين: ' || kids.names end,
           case when peers.names is not null then 'الخدام: ' || peers.names end,
           'متنساش تعيّد عليهم')
  from public.profiles s
  left join lateral (
    select string_agg(ch.full_name, '، ' order by ch.full_name) as names
    from public.children ch
    where ch.is_active and ch.birth_date is not null
      and (public.profile_has_permission(s, 'view_all_classes')
           or ch.class_id in (select class_id from public.class_servants where servant_id = s.id))
      and (
        (extract(month from ch.birth_date) = extract(month from v_today)
         and extract(day from ch.birth_date) = extract(day from v_today))
        or (not v_leap and extract(month from ch.birth_date) = 2
            and extract(day from ch.birth_date) = 29
            and extract(month from v_today) = 2 and extract(day from v_today) = 28)
      )
  ) kids on true
  left join lateral (
    select string_agg(o.full_name, '، ' order by o.full_name) as names
    from public.profiles o
    where o.is_active and not o.is_hidden and o.id <> s.id
      and o.role in ('servant', 'general_servant', 'admin')
      and o.birth_date is not null
      and (
        (extract(month from o.birth_date) = extract(month from v_today)
         and extract(day from o.birth_date) = extract(day from v_today))
        or (not v_leap and extract(month from o.birth_date) = 2
            and extract(day from o.birth_date) = 29
            and extract(month from v_today) = 2 and extract(day from v_today) = 28)
      )
  ) peers on true
  where s.is_active and s.role in ('servant', 'general_servant')
    and (kids.names is not null or peers.names is not null)
    and not exists (
      select 1 from public.notifications n
      where n.user_id = s.id and n.kind = 'birthdays'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
end;
$function$;

revoke all on function public.notify_birthdays(boolean) from public, anon, authenticated;
revoke all on function public.notify_servant_birthdays(boolean) from public, anon, authenticated;

-- 07 and 08 UTC: whichever is 10:00 in Cairo (summer or winter time).
-- cron.schedule replaces the job that has the same name.
select cron.schedule('daily-birthdays', '0 7,8 * * *',
                     'select public.notify_birthdays()');
select cron.schedule('daily-servant-birthdays', '2 7,8 * * *',
                     'select public.notify_servant_birthdays()');
