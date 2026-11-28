-- Sunday's «يلا نفتقدهم» names the children who missed yesterday's Saturday (even once),
-- not those absent two Saturdays or more in a row. A class with no attendance taken that
-- Saturday gets nothing. The rest of notify_absence_followup is as in 20261126006.
--
-- v_day is the latest Saturday up to today (by hand with p_force on a Saturday: that day).
-- A child in v_child_attendance_streak with absent_streak >= 1 missed the class's latest
-- taken Saturday, so requiring that v_day was taken means "absent on v_day".

CREATE OR REPLACE FUNCTION public.notify_absence_followup(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_day   date := v_today - ((extract(isodow from v_today)::integer + 1) % 7);
  v_when  text;
  v_year  uuid;
  v_sent  integer := 0;
  v_part  integer;
begin
  if not p_force and (extract(isodow from v_now) <> 7 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  select id into v_year from public.attendance_years where is_current limit 1;
  if v_year is null then
    return 0;
  end if;

  v_when := case v_today - v_day
              when 0 then 'النهارده'
              when 1 then 'امبارح'
              else 'السبت اللي فات'
            end;

  create temporary table if not exists _absent (
    class_id uuid, absent bigint, names text[]
  ) on commit drop;
  truncate _absent;

  insert into _absent
  select s.class_id,
         count(*),
         (array_agg(s.child_name order by s.absent_streak desc, s.child_name))[1:3]
  from public.v_child_attendance_streak s
  where s.year_id = v_year and s.absent_streak >= 1
    -- Attendance was taken for the class that Saturday, and the day counts
    -- (the same rule as the view).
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
  group by s.class_id;

  -- A servant: each class of theirs with absent children.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         'فصل ' || cl.name || ': ' ||
           case when a.absent = 1 then 'مخدوم واحد غايب'
                when a.absent = 2 then 'مخدومين غايبين'
                when a.absent <= 10 then a.absent || ' مخدومين غايبين'
                else a.absent || ' مخدوم غايبين'
           end || ' ' || v_when || ' (' || array_to_string(a.names, '، ') ||
           case when a.absent > 3 then ' وغيرهم' else '' end || '). نطمن عليهم الأسبوع ده.',
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join _absent a on a.class_id = cl.id
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  where not exists (
    select 1 from public.notifications n
    where n.user_id = cs.servant_id and n.kind = 'absence_followup'
      and n.ref_id = cl.id
      and (n.created_at at time zone 'Africa/Cairo')::date = v_today
  );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  -- An admin or the general servant: the whole service.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         'في الخدمة ' ||
           case when t.absent = 1 then 'مخدوم واحد غايب'
                when t.absent = 2 then 'مخدومين غايبين'
                when t.absent <= 10 then t.absent || ' مخدومين غايبين'
                else t.absent || ' مخدوم غايبين'
           end || ' ' || v_when || '.',
         null
  from public.profiles p
  cross join (select coalesce(sum(absent), 0) as absent from _absent) t
  where p.is_active and not p.is_hidden
    and p.role in ('admin', 'general_servant')
    and t.absent > 0
    and not exists (
      select 1 from public.notifications n
      where n.user_id = p.id and n.kind = 'absence_followup'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  return v_sent;
end;
$function$;
