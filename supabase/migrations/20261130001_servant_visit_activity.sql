-- Servants' قداس becomes افتقاد ('visit'). The old servant قداس marks are deleted
-- (the user's choice); the children's قداس is a different thing and is not
-- touched. An افتقاد mark is ticked by the admin, or made automatically when a
-- servant logs a child's visit (phone or home).

-- 'mass' stays allowed so an old app's late (offline) save is not refused; it is
-- neither shown nor counted.
alter table public.servant_attendances
  drop constraint if exists servant_attendances_activity_type_check;

alter table public.servant_attendances
  add constraint servant_attendances_activity_type_check
  check (activity_type in
    ('sunday_school', 'servant_meeting', 'lesson_prep', 'visit', 'confession', 'mass'));

delete from public.servant_attendances where activity_type = 'mass';

-- True for a mark the visit log made; false for one the admin ticked. Only the
-- automatic ones are taken away again when their visits are removed.
alter table public.servant_attendances
  add column if not exists from_visit_log boolean not null default false;

-- A visit dated Sunday to Saturday counts for the Saturday that ends that week.
create or replace function public.visit_saturday(p_date date)
returns date
language sql
immutable
set search_path = public, pg_temp
as $$
  select p_date + (6 - extract(dow from p_date)::int);
$$;

create or replace function public.sync_servant_visit_mark()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_saturday date;
begin
  -- Editing only the notes changes nothing (and does not bring back a mark the
  -- admin removed).
  if tg_op = 'UPDATE'
     and new.visit_date = old.visit_date
     and new.recorded_by is not distinct from old.recorded_by then
    return null;
  end if;

  -- The visit left its servant's week: take the automatic mark away when no
  -- other visit of theirs is in it. Deleting a child removes the visits too,
  -- but the work was done, so the mark stays then.
  if tg_op <> 'INSERT'
     and old.recorded_by is not null
     and exists (select 1 from public.children c where c.id = old.child_id)
     and exists (select 1 from public.profiles p where p.id = old.recorded_by) then
    v_saturday := public.visit_saturday(old.visit_date);
    delete from public.servant_attendances sa
     where sa.servant_id = old.recorded_by
       and sa.activity_type = 'visit'
       and sa.date = v_saturday
       and sa.from_visit_log
       and not exists (
         select 1 from public.child_visit_logs v
          where v.recorded_by = old.recorded_by
            and v.visit_date between v_saturday - 6 and v_saturday);
  end if;

  -- Servants only: an admin's visit marks nobody.
  if tg_op <> 'DELETE' then
    insert into public.servant_attendances
      (servant_id, activity_type, date, recorded_by, from_visit_log)
    select p.id, 'visit', public.visit_saturday(new.visit_date), p.id, true
      from public.profiles p
     where p.id = new.recorded_by
       and p.role::text in ('servant', 'general_servant')
    on conflict (servant_id, activity_type, date) do nothing;
  end if;

  return null;
end;
$$;

revoke all on function public.sync_servant_visit_mark() from public, anon, authenticated;

drop trigger if exists visit_logs_servant_mark on public.child_visit_logs;
create trigger visit_logs_servant_mark
  after insert or delete or update of visit_date, recorded_by
  on public.child_visit_logs
  for each row execute function public.sync_servant_visit_mark();

-- The summary now returns `visit` instead of `mass` (a changed return type needs
-- a drop). Otherwise as in 20261128003, and an افتقاد for a Saturday that has
-- not come yet is not counted.
drop function if exists public.servant_activity_summary(date, date);

create function public.servant_activity_summary(p_from date, p_to date)
returns table (
  servant_id      uuid,
  servant_name    text,
  role            text,
  classes_count   integer,
  sunday_school   integer,
  servant_meeting integer,
  visit           integer,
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
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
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
         coalesce(a.visit, 0),
         coalesce(a.confession, 0),
         coalesce(pr.total, 0),
         coalesce(pr.pending, 0),
         coalesce(pr.accepted, 0)
  from public.profiles p
  left join lateral (
    select count(*) filter (where sa.activity_type = 'sunday_school')::int   as sunday_school,
           count(*) filter (where sa.activity_type = 'servant_meeting')::int as servant_meeting,
           count(*) filter (where sa.activity_type = 'visit')::int           as visit,
           count(*) filter (where sa.activity_type = 'confession')::int      as confession,
           count(*)::int as any_mark
    from public.servant_attendances sa
    where sa.servant_id = p.id
      and sa.date between p_from and p_to
      and sa.activity_type <> 'mass'
      and not (sa.activity_type = 'visit' and sa.date > v_today)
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

revoke all on function public.servant_activity_summary(date, date) from public, anon;
grant execute on function public.servant_activity_summary(date, date) to authenticated;

notify pgrst, 'reload schema';
