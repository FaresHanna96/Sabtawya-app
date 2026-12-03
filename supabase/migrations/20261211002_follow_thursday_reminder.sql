-- Thursday 10:00 Cairo: each servant is reminded of the children assigned to
-- them who missed last Saturday and have no call or visit recorded since.
create or replace function public.notify_follow_reminder(p_force boolean default false)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_day   date := v_today - ((extract(isodow from v_today)::integer + 1) % 7);
  v_year  uuid;
  v_sent  integer := 0;
begin
  if not p_force and (extract(isodow from v_now) <> 4 or extract(hour from v_now) <> 10) then
    return 0;
  end if;

  select id into v_year from public.attendance_years where is_current limit 1;
  if v_year is null then
    return 0;
  end if;

  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'absence_followup',
         'لسه محتاجين افتقادك ❤️',
         case when count(*) = 1 then 'مخدوم من ولادك لسه ما اتفتقدش'
              else count(*) || ' من ولادك لسه ما اتفتقدوش'
         end || ' (' ||
         array_to_string((array_agg(c.full_name order by s.absent_streak desc, c.full_name))[1:3], '، ') ||
         case when count(*) > 3 then ' وغيرهم' else '' end || ').',
         cl.id
  from public.v_child_attendance_streak s
  join public.children c on c.id = s.child_id and c.is_active
  join public.classes cl on cl.id = c.class_id and cl.id = s.class_id and cl.is_active
  join public.class_servants cs
    on cs.class_id = c.class_id and cs.servant_id = c.follow_servant_id
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden and p.role = 'servant'
  where s.year_id = v_year and s.absent_streak >= 1
    -- Last Saturday was a counted day with attendance taken for the class.
    and exists (
      select 1 from public.attendance_sessions ses
      where ses.class_id = s.class_id and ses.year_id = v_year
        and ses.session_date = v_day
        and exists (select 1 from public.attendance_records rec where rec.session_id = ses.id)
        and not exists (
          select 1 from public.lesson_breaks b
          where b.break_date = ses.session_date
            and not (b.kind = 'activity' and b.attendance_taken))
    )
    and not exists (
      select 1 from public.child_visit_logs v
      where v.child_id = c.id and v.visit_date >= v_day
    )
    and not exists (
      select 1 from public.notifications n
      where n.user_id = cs.servant_id and n.kind = 'absence_followup'
        and n.ref_id = cl.id
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    )
  group by cs.servant_id, cl.id;
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;

revoke all on function public.notify_follow_reminder(boolean) from public, anon, authenticated;

select cron.unschedule('thursday-follow-reminder')
where exists (select 1 from cron.job where jobname = 'thursday-follow-reminder');
-- 07:00 and 08:00 UTC: whichever is 10:00 in Cairo (summer or winter time).
select cron.schedule('thursday-follow-reminder', '0 7,8 * * 4',
  'select public.notify_follow_reminder()');
