-- A lesson prep counts for a servant only once أمين الخدمة accepts it (a mark ticked by
-- hand still counts). Waiting or commented preps no longer count in the servants' summary
-- or in class health. The functions are otherwise as in 20261124008 and 20261124006.

create or replace function public.servant_activity_summary(p_from date, p_to date)
returns table (
  servant_id      uuid,
  servant_name    text,
  role            text,
  classes_count   integer,
  sunday_school   integer,
  servant_meeting integer,
  mass            integer,
  confession      integer,
  preps_total     integer,
  preps_pending   integer,
  preps_accepted  integer
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'للأدمن فقط' using errcode = '42501';
  end if;

  return query
  select p.id,
         p.full_name::text,
         p.role::text,
         (select count(*)::int from public.class_servants cs
           where cs.servant_id = p.id),
         coalesce(a.sunday_school, 0),
         coalesce(a.servant_meeting, 0),
         coalesce(a.mass, 0),
         coalesce(a.confession, 0),
         coalesce(pr.total, 0),
         coalesce(pr.pending, 0),
         coalesce(pr.accepted, 0)
  from public.profiles p
  left join lateral (
    select count(*) filter (where sa.activity_type = 'sunday_school')::int   as sunday_school,
           count(*) filter (where sa.activity_type = 'servant_meeting')::int as servant_meeting,
           count(*) filter (where sa.activity_type = 'mass')::int            as mass,
           count(*) filter (where sa.activity_type = 'confession')::int      as confession,
           count(*)::int as any_mark
    from public.servant_attendances sa
    where sa.servant_id = p.id
      and sa.date between p_from and p_to
      -- a holiday counts for nothing; a نشاط ترفيهي counts for the four
      -- activities but there is no prep that day
      and not exists (select 1 from public.lesson_breaks b
                      where b.break_date = sa.date
                        and (b.kind = 'holiday' or sa.activity_type = 'lesson_prep'))
  ) a on true
  left join lateral (
    select (select count(*)::int from (
              select s.session_date as d
                from public.servant_lesson_preps lp
                join public.attendance_sessions s on s.id = lp.session_id
               where lp.servant_id = p.id
                 and s.session_date between p_from and p_to
                 and not s.is_break
                 and lp.status = 'accepted'
              union
              select sa.date
                from public.servant_attendances sa
               where sa.servant_id = p.id
                 and sa.activity_type = 'lesson_prep'
                 and sa.date between p_from and p_to
                 and not exists (select 1 from public.lesson_breaks b
                                  where b.break_date = sa.date)
            ) u)                                                  as total,
           count(*) filter (where lp.status = 'pending')::int     as pending,
           count(*) filter (where lp.status = 'accepted')::int    as accepted
    from public.servant_lesson_preps lp
    join public.attendance_sessions s on s.id = lp.session_id
    where lp.servant_id = p.id
      and s.session_date between p_from and p_to
      and not s.is_break
  ) pr on true
  where (p.role::text in ('servant', 'general_servant')
         and p.is_active and not coalesce(p.is_hidden, false))
     or coalesce(a.any_mark, 0) > 0
     or coalesce(pr.total, 0) > 0
     or coalesce(pr.pending, 0) > 0
  order by p.full_name;
end;
$$;

CREATE OR REPLACE FUNCTION public.class_health(p_year uuid)
 RETURNS TABLE(class_id uuid, class_name text, servants_count integer, active_children integer, held integer, taken integer, taken_late integer, present_pct numeric, prep_expected integer, prep_submitted integer, prep_accepted integer, absent_2plus integer, absent_followed integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
#variable_conflict use_column
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
begin
  if public.auth_role() is null then
    raise exception 'sign in to read class health' using errcode = '42501';
  end if;

  return query
  with sess as (
    select s.id, s.class_id, s.session_date,
           exists (select 1 from public.lesson_breaks b
                   where b.break_date = s.session_date and not (b.kind = 'activity' and b.attendance_taken)) as is_break,
           (select min(r.created_at) from public.attendance_records r
             where r.session_id = s.id) as first_saved
    from public.attendance_sessions s
    where s.year_id = p_year
      and s.session_date <= v_today
  ),
  counted as (
    select * from sess where not is_break
  ),
  marks as (
    select s.class_id,
           count(r.id)                                 as marked,
           count(r.id) filter (where r.score > 0)      as present
    from counted s
    join public.attendance_records r on r.session_id = s.id
    group by s.class_id
  ),
  servants as (
    select cs.class_id, array_agg(cs.servant_id) as ids
    from public.class_servants cs
    join public.profiles p on p.id = cs.servant_id and p.is_active and not p.is_hidden
    group by cs.class_id
  ),
  preps as (
    select s.class_id,
           -- Only an accepted prep counts.
           count(*) filter (where lp.status = 'accepted')  as submitted,
           count(*) filter (where lp.status = 'accepted')  as accepted
    from counted s
    join public.servant_lesson_preps lp on lp.session_id = s.id
    join servants sv on sv.class_id = s.class_id and lp.servant_id = any (sv.ids)
    group by s.class_id
  ),
  absent as (
    select st.class_id,
           count(*) as runs,
           count(*) filter (where exists (
             select 1 from public.child_visit_logs v
             where v.child_id = st.child_id
               and v.visit_date >= coalesce(st.last_present_date, date '1900-01-01')
           )) as followed
    from public.v_child_attendance_streak st
    where st.year_id = p_year and st.absent_streak >= 2
    group by st.class_id
  )
  select
    c.id,
    c.name,
    coalesce(cardinality(sv.ids), 0)::int,
    (select count(*) from public.children ch
      where ch.class_id = c.id and ch.is_active)::int,
    (select count(*) from counted k where k.class_id = c.id)::int,
    (select count(*) from counted k
      where k.class_id = c.id and k.first_saved is not null)::int,
    (select count(*) from counted k
      where k.class_id = c.id
        and (k.first_saved at time zone 'Africa/Cairo')::date > k.session_date + 1)::int,
    case when coalesce(m.marked, 0) = 0 then null
         else round(100.0 * m.present / m.marked, 1) end,
    (coalesce(cardinality(sv.ids), 0)
      * (select count(*) from counted k
          where k.class_id = c.id and not k.is_break))::int,
    coalesce(pr.submitted, 0)::int,
    coalesce(pr.accepted, 0)::int,
    coalesce(a.runs, 0)::int,
    coalesce(a.followed, 0)::int
  from public.classes c
  left join servants sv on sv.class_id = c.id
  left join marks    m  on m.class_id  = c.id
  left join preps    pr on pr.class_id = c.id
  left join absent   a  on a.class_id  = c.id
  where c.is_active
    and (public.is_admin() or public.is_general_servant()
         or public.serves_class(c.id))
  order by c.sort_order, c.name;
end;
$function$;
