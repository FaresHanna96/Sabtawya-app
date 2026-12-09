-- معارض الطايو: what a child earned, what they can spend, and every write.
-- Writes go only through these functions, which check who may do it, that the
-- معرض is open, and the balance. Messages are shown in the app as they are.

-- ================================================================ helpers
-- Whether the signed-in person sees this class's children.
create or replace function public.fair_sees_class(p_class uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.is_admin() or public.has_permission('view_all_classes')
      or public.serves_class(p_class);
$$;

-- Whether the signed-in person records for this class at a معرض.
create or replace function public.fair_records_for(p_class uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.can_manage_fairs() or public.serves_class(p_class);
$$;

-- ================================================================ earned
-- طايو earned = attendance points + 10 per وسام, the same as class_leaderboard,
-- between p_from and p_to (each optional), never past today.
create or replace function public.tayio_earned(
  p_year  uuid,
  p_class uuid default null,
  p_child uuid default null,
  p_from  date default null,
  p_to    date default null
)
returns table (child_id uuid, earned integer)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
with upto as (
  select least(coalesce(p_to, current_date), current_date) as d
),
kids as (
  select ch.id, ch.class_id from public.children ch
   where ch.is_active
     and (p_class is null or ch.class_id = p_class)
     and (p_child is null or ch.id = p_child)
),
pts as (
  select r.child_id, sum(r.score)::int as points
    from public.attendance_records r
    join public.attendance_sessions s on s.id = r.session_id
    join kids k on k.id = r.child_id
   where s.year_id = p_year
     and s.session_date <= (select d from upto)
     and (p_from is null or s.session_date >= p_from)
     and not exists (select 1 from public.lesson_breaks b
                      where b.break_date = s.session_date
                        and not (b.kind = 'activity' and b.attendance_taken))
   group by r.child_id
),
won as (
  select b.child_id, count(*)::int as badges
    from public.child_badges(p_year, p_class, p_child) b
    join kids k on k.id = b.child_id
   where b.earned_on is not null
     and b.earned_on <= (select d from upto)
     and (p_from is null or b.earned_on >= p_from)
   group by b.child_id
)
select k.id, coalesce(p.points, 0) + 10 * coalesce(w.badges, 0)
  from kids k
  left join pts p on p.child_id = k.id
  left join won w on w.child_id = k.id;
$$;

-- What a child earned this year, spent this year, and can spend now (never below 0).
create or replace function public.child_wallet(p_year uuid, p_child uuid)
returns table (earned integer, spent integer, available integer)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with e as (
    select coalesce((select t.earned from public.tayio_earned(p_year, null, p_child) t), 0) as v
  ), s as (
    select coalesce(sum(sp.amount), 0)::int as v
      from public.tayio_spends sp
      join public.tayio_fairs f on f.id = sp.fair_id
     where f.year_id = p_year and sp.child_id = p_child
  )
  select e.v, s.v, greatest(0, e.v - s.v) from e, s
   where public.fair_sees_class((select c.class_id from public.children c
                                  where c.id = p_child));
$$;

-- ================================================================ list
-- A معرض's children. The current year's: every active child the caller sees.
-- An earlier year's: only those who came, under the class saved on their record,
-- with no range طايو (children have moved since).
-- Dropped first: its columns changed while this was in the works.
drop function if exists public.fair_children(uuid, uuid);
create function public.fair_children(p_fair uuid, p_class uuid default null)
returns table (
  child_id     uuid,
  child_name   text,
  class_id     uuid,
  class_name   text,
  range_earned integer,
  available    integer,
  spent_here   integer,
  came         boolean,
  marked_by    uuid  -- who marked «حضر بس»; null when nobody did
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_fair public.tayio_fairs;
  v_current boolean;
begin
  select * into v_fair from public.tayio_fairs where id = p_fair;
  if not found or public.auth_role() is null then
    return;
  end if;
  select coalesce(y.is_current, false) into v_current
    from public.attendance_years y where y.id = v_fair.year_id;

  if v_current then
    return query
    with kids as (
      select ch.id, ch.full_name, ch.class_id
        from public.children ch
       where ch.is_active
         and (p_class is null or ch.class_id = p_class)
         and public.fair_sees_class(ch.class_id)
    ),
    rng as (select t.child_id, t.earned from public.tayio_earned(
              v_fair.year_id, p_class, null, v_fair.starts_on, v_fair.ends_on) t),
    yr  as (select t.child_id, t.earned from public.tayio_earned(
              v_fair.year_id, p_class) t),
    spent_year as (
      select sp.child_id, sum(sp.amount)::int as v
        from public.tayio_spends sp
        join public.tayio_fairs f on f.id = sp.fair_id
       where f.year_id = v_fair.year_id
       group by sp.child_id
    ),
    here as (
      select sp.child_id, sum(sp.amount)::int as v
        from public.tayio_spends sp where sp.fair_id = p_fair group by sp.child_id
    )
    select k.id, k.full_name, k.class_id, c.name,
           coalesce(rng.earned, 0),
           greatest(0, coalesce(yr.earned, 0) - coalesce(sy.v, 0)),
           coalesce(h.v, 0),
           h.child_id is not null
             or v.child_id is not null,
           v.marked_by
      from kids k
      join public.classes c on c.id = k.class_id
      left join rng on rng.child_id = k.id
      left join yr on yr.child_id = k.id
      left join spent_year sy on sy.child_id = k.id
      left join here h on h.child_id = k.id
      left join public.tayio_fair_visits v on v.fair_id = p_fair and v.child_id = k.id
     order by coalesce(rng.earned, 0) desc, k.full_name;
  else
    return query
    with came as (
      select sp.child_id, sp.class_id, sum(sp.amount)::int as v
        from public.tayio_spends sp where sp.fair_id = p_fair
       group by sp.child_id, sp.class_id
      union all
      select v.child_id, v.class_id, 0
        from public.tayio_fair_visits v where v.fair_id = p_fair
    ),
    per as (
      select cm.child_id, (array_agg(cm.class_id))[1] as class_id, sum(cm.v)::int as v
        from came cm group by cm.child_id
    )
    select p.child_id, ch.full_name, p.class_id, c.name, null::int, 0, p.v, true, null::uuid
      from per p
      join public.children ch on ch.id = p.child_id
      left join public.classes c on c.id = p.class_id
     where (p_class is null or p.class_id = p_class)
       and public.fair_sees_class(p.class_id)
     order by p.v desc, ch.full_name;
  end if;
end;
$$;

-- «معاه» for every child the caller sees, for the ranking: the same number the
-- wallet shows, counted here because a servant can't read all the attendance of
-- a child who came from another class.
create or replace function public.fair_wallets(p_year uuid, p_class uuid default null)
returns table (child_id uuid, available integer)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select e.child_id, greatest(0, e.earned - coalesce(s.v, 0))
    from public.tayio_earned(p_year, p_class) e
    join public.children ch on ch.id = e.child_id
    left join (
      select sp.child_id, sum(sp.amount)::int as v
        from public.tayio_spends sp
        join public.tayio_fairs f on f.id = sp.fair_id
       where f.year_id = p_year
       group by sp.child_id
    ) s on s.child_id = e.child_id
   where public.fair_sees_class(ch.class_id);
$$;

-- ================================================================ writes
-- p_id: made on the phone and sent again when the reply was lost, so a retry
-- finds the spend it already saved instead of charging twice.
drop function if exists public.record_fair_spend(uuid, uuid, integer);
create or replace function public.record_fair_spend(
  p_fair uuid, p_child uuid, p_amount integer, p_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_class uuid;
  v_year  uuid;
  v_avail integer;
  v_id    uuid := coalesce(p_id, gen_random_uuid());
  v_saved public.tayio_spends;
begin
  -- Locking the child queues two recordings for them at once.
  select class_id into v_class from public.children where id = p_child for update;
  if not found or not public.fair_records_for(v_class) then
    raise exception 'مالكش صلاحية تعمل ده' using errcode = '42501';
  end if;
  select * into v_saved from public.tayio_spends
   where id = v_id and recorded_by = auth.uid()
     and fair_id = p_fair and child_id = p_child;
  if found then
    if v_saved.amount <> p_amount then
      raise exception 'اتسجّل % طايو خلاص. راجع «سجل الصرف».', v_saved.amount;
    end if;
    return v_id;
  end if;
  if not public.fair_is_open(p_fair) then
    raise exception 'المعرض مش مفتوح';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'اكتب رقم أكبر من صفر';
  end if;
  select year_id into v_year from public.tayio_fairs where id = p_fair;
  select available into v_avail from public.child_wallet(v_year, p_child);
  v_avail := coalesce(v_avail, 0);
  if p_amount > v_avail then
    raise exception 'معاه % بس', v_avail;
  end if;

  insert into public.tayio_spends (id, fair_id, child_id, class_id, amount, recorded_by)
  values (v_id, p_fair, p_child, v_class, p_amount, auth.uid());
  return v_id;
end;
$$;

create or replace function public.mark_fair_visit(p_fair uuid, p_child uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_class uuid;
begin
  select class_id into v_class from public.children where id = p_child;
  if not found or not public.fair_records_for(v_class) then
    raise exception 'مالكش صلاحية تعمل ده' using errcode = '42501';
  end if;
  if not public.fair_is_open(p_fair) then
    raise exception 'المعرض مش مفتوح';
  end if;
  insert into public.tayio_fair_visits (fair_id, child_id, class_id, marked_by)
  values (p_fair, p_child, v_class, auth.uid())
  on conflict (fair_id, child_id) do nothing;
end;
$$;

create or replace function public.cancel_fair_spend(p_spend uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_spend public.tayio_spends;
begin
  select * into v_spend from public.tayio_spends where id = p_spend;
  if not found then
    return;  -- already gone (a replayed cancel)
  end if;
  if not (public.can_manage_fairs()
          or (v_spend.recorded_by = auth.uid() and public.auth_role() is not null)) then
    raise exception 'مالكش صلاحية تعمل ده' using errcode = '42501';
  end if;
  if not public.fair_is_open(v_spend.fair_id) then
    raise exception 'المعرض مش مفتوح';
  end if;
  delete from public.tayio_spends where id = p_spend;
end;
$$;

create or replace function public.unmark_fair_visit(p_fair uuid, p_child uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_visit public.tayio_fair_visits;
begin
  select * into v_visit from public.tayio_fair_visits
   where fair_id = p_fair and child_id = p_child;
  if not found then
    return;
  end if;
  if not (public.can_manage_fairs()
          or (v_visit.marked_by = auth.uid() and public.auth_role() is not null)) then
    raise exception 'مالكش صلاحية تعمل ده' using errcode = '42501';
  end if;
  if not public.fair_is_open(p_fair) then
    raise exception 'المعرض مش مفتوح';
  end if;
  delete from public.tayio_fair_visits where fair_id = p_fair and child_id = p_child;
end;
$$;

-- ================================================================ grants
-- These three answer for any class: only the functions above may call them.
revoke all on function public.tayio_earned(uuid, uuid, uuid, date, date) from public, anon, authenticated;
revoke all on function public.child_wallet(uuid, uuid) from public, anon;
revoke all on function public.fair_sees_class(uuid) from public, anon, authenticated;
revoke all on function public.fair_records_for(uuid) from public, anon, authenticated;
revoke all on function public.fair_wallets(uuid, uuid) from public, anon;
grant execute on function public.fair_wallets(uuid, uuid) to authenticated;
revoke all on function public.fair_children(uuid, uuid) from public, anon;
revoke all on function public.record_fair_spend(uuid, uuid, integer, uuid) from public, anon;
revoke all on function public.mark_fair_visit(uuid, uuid) from public, anon;
revoke all on function public.cancel_fair_spend(uuid) from public, anon;
revoke all on function public.unmark_fair_visit(uuid, uuid) from public, anon;
grant execute on function public.child_wallet(uuid, uuid) to authenticated;
grant execute on function public.fair_children(uuid, uuid) to authenticated;
grant execute on function public.record_fair_spend(uuid, uuid, integer, uuid) to authenticated;
grant execute on function public.mark_fair_visit(uuid, uuid) to authenticated;
grant execute on function public.cancel_fair_spend(uuid) to authenticated;
grant execute on function public.unmark_fair_visit(uuid, uuid) to authenticated;
