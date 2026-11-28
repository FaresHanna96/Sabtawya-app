-- طايو, أوسمة and attendance % agree everywhere:
--  * one child's badges are worked out against the whole class (no more false «نجم الشهر»);
--  * a child who changed class keeps their attendance طايو in the ranking too;
--  * a percentage counts only the Saturdays whose attendance was saved.
-- Column lists are unchanged, so installed apps keep working.

CREATE OR REPLACE FUNCTION public.child_badges(p_year uuid, p_class uuid DEFAULT NULL::uuid, p_child uuid DEFAULT NULL::uuid)
 RETURNS TABLE(child_id uuid, class_id uuid, badge text, earned_on date, progress integer, target integer)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with
-- The badges compare children with their class, so one child's request works out
-- the whole class and only the answer is narrowed (at the end).
scope as (
  select case when p_child is not null
              then (select c.class_id from public.children c where c.id = p_child)
              else p_class end as class_id
),
taken as (
  select s.id as session_id, s.class_id, s.session_date,
         date_trunc('month', s.session_date)::date as month
    from public.attendance_sessions s
   where s.year_id = p_year
     and ((select class_id from scope) is null or s.class_id = (select class_id from scope))
     and s.session_date <= current_date
     and exists (select 1 from public.attendance_records r where r.session_id = s.id)
     and not exists (select 1 from public.lesson_breaks b where b.break_date = s.session_date and not (b.kind = 'activity' and b.attendance_taken))
),
kids as (
  select ch.id as child_id, ch.class_id
    from public.children ch
   where ch.is_active
     and ((select class_id from scope) is null or ch.class_id = (select class_id from scope))
),
marks as (
  select k.child_id, k.class_id, t.session_date, t.month,
         coalesce(r.score, 0) > 0              as present,
         coalesce(r.score, 0)                  as score,
         coalesce(r.mass, false)               as mass,
         coalesce(r.vespers, false)            as vespers,
         coalesce(r.confession, false)         as confession,
         coalesce(r.sunday_school and r.vespers and r.mass, false)
                                               as full_day,
         row_number() over (partition by k.child_id order by t.session_date) as n
    from kids k
    join taken t on t.class_id = k.class_id
    left join public.attendance_records r
           on r.session_id = t.session_id and r.child_id = k.child_id
),
-- The taken Saturdays newest first, to find the day a run reached 4 or 12.
recent as (
  select m.child_id, m.session_date,
         row_number() over (partition by m.child_id order by m.session_date desc) as pos
    from marks m
),
-- ملتزم / ملتزم ذهبي ARE the ملتزمين list: the run still going, read from
-- the same view (v_child_attendance_streak), so the two never disagree. The
-- badge is held while the run lasts and goes when it breaks.
streaks as (
  select k.child_id,
         coalesce(v.present_streak, 0) as current_run,
         case when v.present_streak >= 4 then
           (select r.session_date from recent r
             where r.child_id = k.child_id and r.pos = v.present_streak - 3)
         end as streak4_on,
         case when v.present_streak >= 12 then
           (select r.session_date from recent r
             where r.child_id = k.child_id and r.pos = v.present_streak - 11)
         end as streak16_on
    from kids k
    left join public.v_child_attendance_streak v
           on v.child_id = k.child_id and v.year_id = p_year
),
full_days as (
  select f.child_id,
         min(f.session_date) filter (where f.k = 5) as full_on,
         count(*)::int                              as full_count
    from (select m.child_id, m.session_date,
                 row_number() over (partition by m.child_id order by m.session_date) as k
            from marks m where m.full_day) f
   group by f.child_id
),
-- Per child and month the class met.
months as (
  select m.child_id, m.class_id, m.month,
         count(*)::int                            as saturdays,
         count(*) filter (where m.mass)::int      as masses,
         count(*) filter (where m.vespers)::int   as vesperses,
         bool_or(m.confession)                    as confessed,
         sum(m.score)::int                        as points,
         max(m.session_date)                      as last_date,
         min(m.session_date) filter (where m.confession) as first_confession,
         -- 1, 2, 3 … over the months the class met, so a month with no
         -- confession breaks a run but a summer with no Saturdays does not.
         dense_rank() over (partition by m.child_id order by m.month)::int
                                                  as month_idx
    from marks m
   group by m.child_id, m.class_id, m.month
),
-- قداسي كامل: a FINISHED month of at least three Saturdays, mass at all.
mass_months as (
  select mo.child_id,
         min(mo.last_date) filter (
           where mo.saturdays >= 3 and mo.masses = mo.saturdays
             and mo.month < date_trunc('month', current_date)::date) as mass_on
    from months mo
   group by mo.child_id
),
-- عشية: the same, with vespers instead of mass.
vespers_months as (
  select mo.child_id,
         min(mo.last_date) filter (
           where mo.saturdays >= 3 and mo.vesperses = mo.saturdays
             and mo.month < date_trunc('month', current_date)::date) as vespers_on
    from months mo
   group by mo.child_id
),
this_month as (
  select mo.child_id, mo.saturdays, mo.masses, mo.vesperses
    from months mo
   where mo.month = date_trunc('month', current_date)::date
),
-- قلب نقي: confession in three of the class's months in a row.
confession_runs as (
  select mo.child_id, mo.month, mo.first_confession,
         mo.month_idx
           - row_number() over (partition by mo.child_id order by mo.month) as island
    from months mo
   where mo.confessed
),
confession_counted as (
  select c.child_id, c.month, c.first_confession,
         row_number() over (partition by c.child_id, c.island order by c.month) as run_pos
    from confession_runs c
),
confessions as (
  select k.child_id,
         (select min(cc.first_confession) from confession_counted cc
           where cc.child_id = k.child_id and cc.run_pos = 3) as confession_on,
         -- The run still going: it reaches this month or the one before.
         coalesce((select max(cc.run_pos) from confession_counted cc
                    where cc.child_id = k.child_id
                      and cc.month >= (date_trunc('month', current_date) - interval '1 month')::date), 0)::int
                                                              as confession_run
    from kids k
),
-- نجم الشهر: the most points in the class over a FINISHED month (ties all win).
stars as (
  select mo.child_id, min(mo.last_date) as star_on
    from months mo
   where mo.month < date_trunc('month', current_date)::date
     and mo.points > 0
     and mo.points = (select max(o.points) from months o
                       where o.class_id = mo.class_id and o.month = mo.month)
   group by mo.child_id
),
-- نجم السنة: the most points in the class over the whole year, once the
-- year has ended (ties all win).
year_totals as (
  select mo.child_id, mo.class_id, sum(mo.points)::int as points,
         max(mo.last_date) as last_date
    from months mo
   group by mo.child_id, mo.class_id
),
year_stars as (
  select yt.child_id, yt.last_date as year_star_on
    from year_totals yt
   where (select y.end_date from public.attendance_years y where y.id = p_year)
           < current_date
     and yt.points > 0
     and yt.points = (select max(o.points) from year_totals o
                       where o.class_id = yt.class_id)
)
select k.child_id, k.class_id, b.badge,
       case b.badge
         when 'streak4'     then st.streak4_on
         when 'streak16'    then st.streak16_on
         when 'mass_month'  then mm.mass_on
         when 'vespers_month' then vm.vespers_on
         when 'full_day'    then fd.full_on
         when 'confession3' then cf.confession_on
         when 'star_month'  then sr.star_on
         when 'star_year'   then ys.year_star_on
         when 'star_school' then ss.earned_on
       end as earned_on,
       least(b.target, case b.badge
         when 'streak4'     then st.current_run
         when 'streak16'    then st.current_run
         when 'mass_month'  then coalesce(tm.masses, 0)
         when 'vespers_month' then coalesce(tm.vesperses, 0)
         when 'full_day'    then coalesce(fd.full_count, 0)
         when 'confession3' then cf.confession_run
         else 0
       end)::int as progress,
       case b.badge
         when 'mass_month' then greatest(coalesce(tm.saturdays, 0), 3)
         when 'vespers_month' then greatest(coalesce(tm.saturdays, 0), 3)
         else b.target
       end::int as target
  from kids k
 cross join (values ('streak4', 4), ('mass_month', 3), ('vespers_month', 3),
                    ('full_day', 5),
                    ('confession3', 3), ('star_month', 1), ('star_year', 1), ('star_school', 1),
                    ('streak16', 12))
        as b(badge, target)
  left join streaks      st on st.child_id = k.child_id
  left join full_days    fd on fd.child_id = k.child_id
  left join mass_months  mm on mm.child_id = k.child_id
  left join vespers_months vm on vm.child_id = k.child_id
  left join this_month   tm on tm.child_id = k.child_id
  left join confessions  cf on cf.child_id = k.child_id
  left join stars        sr on sr.child_id = k.child_id
  left join year_stars   ys on ys.child_id = k.child_id
  left join public.year_school_stars(p_year) ss on ss.child_id = k.child_id
 where (p_child is null or k.child_id = p_child)
   and (p_class is null or k.class_id = p_class);
$function$;

CREATE OR REPLACE FUNCTION public.class_leaderboard(p_year uuid, p_class uuid, p_from date DEFAULT NULL::date)
 RETURNS TABLE(child_id uuid, child_name text, attendance_points integer, badges_earned integer, game_points integer)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
with pts as (
  select r.child_id, sum(r.score)::int as points
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id
    -- The class's children, with what they came to in any class this year.
    join public.children mine on mine.id = r.child_id and mine.class_id = p_class
   where s.year_id = p_year
     and s.session_date <= current_date
     and (p_from is null or s.session_date >= p_from)
     and not exists (select 1 from public.lesson_breaks b
                      where b.break_date = s.session_date and not (b.kind = 'activity' and b.attendance_taken))
   group by r.child_id
),
won as (
  select b.child_id, count(*)::int as badges
    from public.child_badges(p_year, p_class) b
   where b.earned_on is not null
     and (p_from is null or b.earned_on >= p_from)
   group by b.child_id
)
select ch.id, ch.full_name,
       coalesce(p.points, 0),
       coalesce(w.badges, 0),
       coalesce(p.points, 0) + 10 * coalesce(w.badges, 0)
  from public.children ch
  left join pts p on p.child_id = ch.id
  left join won w on w.child_id = ch.id
 where ch.class_id = p_class
   and ch.is_active
 order by 5 desc, ch.full_name;
$function$;

-- The Saturdays that count for a child: those their class saved attendance on, plus any
-- they have a record on (a class they were in before). A sheet nobody saved counts
-- against no one.
create or replace view public.v_child_held_sessions with (security_invoker = true) as
select ch.id as child_id, s.year_id, s.session_date
  from public.children ch
  join public.attendance_sessions s on s.class_id = ch.class_id
 where not s.children_off
   and s.session_date <= (now() at time zone 'Africa/Cairo')::date
   and exists (select 1 from public.attendance_records r where r.session_id = s.id)
union
select r.child_id, s.year_id, s.session_date
  from public.attendance_records r
  join public.attendance_sessions s on s.id = r.session_id
 where not s.children_off
   and s.session_date <= (now() at time zone 'Africa/Cairo')::date;

revoke all on public.v_child_held_sessions from anon;
grant select on public.v_child_held_sessions to authenticated;

create or replace view public.v_child_monthly_scores with (security_invoker = true) as
with calendar as (
  select distinct s.year_id,
         date_trunc('month', s.session_date)::date as month_start,
         ay.max_points_per_session
    from public.attendance_sessions s
    join public.attendance_years ay on ay.id = s.year_id
   where not s.children_off and s.session_date <= (now() at time zone 'Africa/Cairo')::date
),
held as (
  select h.child_id, h.year_id, date_trunc('month', h.session_date)::date as month_start,
         count(*)::integer as n
    from public.v_child_held_sessions h
   group by 1, 2, 3
),
earned as (
  select r.child_id, s.year_id, date_trunc('month', s.session_date)::date as month_start,
         sum(r.score)::integer as points,
         count(*) filter (where r.score > 0) as sessions_attended
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id and not s.children_off
   where s.session_date <= (now() at time zone 'Africa/Cairo')::date
   group by 1, 2, 3
)
select ch.id as child_id,
       ch.class_id,
       cal.year_id,
       cal.month_start,
       coalesce(h.n, 0) as sessions_total,
       (coalesce(h.n, 0) * cal.max_points_per_session)::integer as max_points,
       coalesce(e.points, 0) as points,
       coalesce(e.sessions_attended, 0)::integer as sessions_attended,
       case when h.n > 0
            then round(coalesce(e.sessions_attended, 0)::numeric * 100 / h.n, 1)
            else 0::numeric end as percentage
  from public.children ch
 cross join calendar cal
  left join held h on h.child_id = ch.id and h.year_id = cal.year_id
                  and h.month_start = cal.month_start
  left join earned e on e.child_id = ch.id and e.year_id = cal.year_id
                    and e.month_start = cal.month_start;

create or replace view public.v_child_year_scores with (security_invoker = true) as
with years as (
  select distinct s.year_id, ay.max_points_per_session
    from public.attendance_sessions s
    join public.attendance_years ay on ay.id = s.year_id
   where not s.children_off and s.session_date <= (now() at time zone 'Africa/Cairo')::date
),
held as (
  select h.child_id, h.year_id, count(*)::integer as n
    from public.v_child_held_sessions h
   group by 1, 2
),
earned as (
  select r.child_id, s.year_id,
         sum(r.score)::integer as points,
         count(*) filter (where r.score > 0) as sessions_attended
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id and not s.children_off
   where s.session_date <= (now() at time zone 'Africa/Cairo')::date
   group by 1, 2
)
select ch.id as child_id,
       ch.class_id,
       y.year_id,
       coalesce(h.n, 0) as sessions_total,
       coalesce(e.sessions_attended, 0)::integer as sessions_attended,
       coalesce(e.points, 0) as points,
       (coalesce(h.n, 0) * y.max_points_per_session)::integer as max_points,
       case when h.n > 0
            then round(coalesce(e.sessions_attended, 0)::numeric * 100 / h.n, 1)
            else 0::numeric end as percentage
  from public.children ch
 cross join years y
  left join held h on h.child_id = ch.id and h.year_id = y.year_id
  left join earned e on e.child_id = ch.id and e.year_id = y.year_id;

create or replace view public.v_child_activity_rates with (security_invoker = true) as
with years as (
  select distinct s.year_id
    from public.attendance_sessions s
   where not s.children_off and s.session_date <= (now() at time zone 'Africa/Cairo')::date
),
held as (
  select h.child_id, h.year_id, count(*)::integer as n
    from public.v_child_held_sessions h
   group by 1, 2
),
came as (
  select r.child_id, s.year_id,
         count(distinct s.session_date) filter (where r.sunday_school)::integer as sunday_school,
         count(distinct s.session_date) filter (where r.vespers)::integer as vespers,
         count(distinct s.session_date) filter (where r.mass)::integer as mass,
         count(distinct s.session_date) filter (where r.confession)::integer as confession
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id and not s.children_off
   where s.session_date <= (now() at time zone 'Africa/Cairo')::date
   group by 1, 2
)
select ch.id as child_id,
       ch.full_name as child_name,
       ch.class_id,
       c.name as class_name,
       ch.is_active as child_is_active,
       y.year_id,
       coalesce(h.n, 0) as held,
       coalesce(k.sunday_school, 0) as sunday_school,
       coalesce(k.vespers, 0) as vespers,
       coalesce(k.mass, 0) as mass,
       coalesce(k.confession, 0) as confession
  from public.children ch
  join public.classes c on c.id = ch.class_id
 cross join years y
  left join held h on h.child_id = ch.id and h.year_id = y.year_id
  left join came k on k.child_id = ch.id and k.year_id = y.year_id;

create or replace view public.v_child_sunday_school with (security_invoker = true) as
select a.child_id,
       a.child_name,
       ch.gender,
       a.child_is_active,
       a.class_id,
       a.class_name,
       a.year_id,
       a.held as sessions_total,
       a.sunday_school as sessions_attended,
       a.sunday_school as points,
       a.held as max_points,
       case when a.held > 0
            then round(a.sunday_school::numeric * 100 / a.held, 1)
            else 0::numeric end as percentage
  from public.v_child_activity_rates a
  join public.children ch on ch.id = a.child_id;
