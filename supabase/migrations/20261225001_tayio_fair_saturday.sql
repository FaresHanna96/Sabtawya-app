-- معارض الطايو: a معرض is held on one Saturday its creator picks, and may be
-- opened again on another. starts_on/ends_on are now only the period whose طايو
-- counts for it, no longer the days it is open.

-- ================================================================ the days
alter table public.tayio_fairs add column if not exists open_days date[];

-- A معرض made before this: the last Saturday of its range.
update public.tayio_fairs f
   set open_days = array[case when x.sat >= f.starts_on then x.sat else f.ends_on end]
  from (select id, ends_on - ((extract(isodow from ends_on)::int + 1) % 7) as sat
          from public.tayio_fairs) x
 where x.id = f.id and f.open_days is null;

alter table public.tayio_fairs alter column open_days set not null;
alter table public.tayio_fairs drop constraint if exists tayio_fairs_has_day;
alter table public.tayio_fairs add constraint tayio_fairs_has_day
  check (cardinality(open_days) > 0);

comment on column public.tayio_fairs.open_days is
  'The Saturdays the معرض is held on, in order; more than one when it was opened again.';
comment on column public.tayio_fairs.starts_on is
  'First day whose طايو counts for this معرض (ends_on is the last).';

-- Open: today (Cairo) is one of its days and it wasn't closed today. An earlier
-- close doesn't touch a later day it was opened for.
create or replace function public.fair_is_open(p_fair uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select t.d = any (f.open_days)
       and (f.closed_at is null or t.d > (f.closed_at at time zone 'Africa/Cairo')::date)
      from public.tayio_fairs f,
           (select (now() at time zone 'Africa/Cairo')::date as d) t
     where f.id = p_fair), false);
$$;

-- ================================================================ rules
-- The period: inside its year and not overlapping another معرض's, so no طايو is
-- counted twice. A day added now: a Saturday of that year, not before the period
-- starts, and not another معرض's. The year row is locked so two saves at once
-- can't both slip in.
create or replace function public.tayio_fairs_check_range()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_year  public.attendance_years;
  v_other public.tayio_fairs;
  v_added date[];
  v_day   date;
begin
  select * into v_year from public.attendance_years where id = new.year_id for update;
  if new.starts_on < v_year.start_date or new.ends_on > v_year.end_date then
    raise exception 'الفترة لازم تكون جوه السنة (% ← %)',
      v_year.start_date, v_year.end_date;
  end if;

  select * into v_other from public.tayio_fairs f
   where f.year_id = new.year_id and f.id <> new.id
     and f.starts_on <= new.ends_on and new.starts_on <= f.ends_on
   limit 1;
  if found then
    raise exception 'الفترة دي داخلة في «%» (% ← %)',
      v_other.name, v_other.starts_on, v_other.ends_on;
  end if;

  if new.open_days is null then
    -- A phone not updated yet doesn't send it.
    v_day := new.ends_on - ((extract(isodow from new.ends_on)::int + 1) % 7);
    new.open_days := array[case when v_day >= new.starts_on then v_day else new.ends_on end];
    return new;
  end if;

  new.open_days := array(select distinct d from unnest(new.open_days) d
                          where d is not null order by d);
  if cardinality(new.open_days) = 0 then
    raise exception 'اختار يوم المعرض';
  end if;
  v_added := new.open_days;
  if tg_op = 'UPDATE' then
    v_added := array(select d from unnest(new.open_days) d
                      where not (d = any (old.open_days)));
  end if;
  foreach v_day in array v_added loop
    if extract(isodow from v_day) <> 6 then
      raise exception 'المعرض بيتعمل يوم سبت بس';
    end if;
    if v_day < v_year.start_date or v_day > v_year.end_date then
      raise exception 'يوم المعرض لازم يكون جوه السنة (% ← %)',
        v_year.start_date, v_year.end_date;
    end if;
    select * into v_other from public.tayio_fairs f
     where f.year_id = new.year_id and f.id <> new.id and v_day = any (f.open_days)
     limit 1;
    if found then
      raise exception 'السبت ده فيه «%»', v_other.name;
    end if;
  end loop;
  if new.open_days[cardinality(new.open_days)] < new.starts_on then
    raise exception 'يوم المعرض لازم يكون بعد بداية فترة الطايو';
  end if;
  return new;
end;
$$;

drop trigger if exists tayio_fairs_check_range on public.tayio_fairs;
create trigger tayio_fairs_check_range
  before insert or update of year_id, starts_on, ends_on, open_days on public.tayio_fairs
  for each row execute function public.tayio_fairs_check_range();

-- ================================================================ balances
-- Every child at every معرض of the year: طايو earned in its period, the same with
-- the periods before it added, and what they can spend there. Only طايو from a
-- معرض's period counts, and what's left carries to the next. A معرض opened again
-- after a later one can't use the later one's طايو, nor leave it short: what's
-- left has to cover every معرض from this one on.
create or replace function public.fair_balances(
  p_year uuid, p_class uuid default null, p_child uuid default null)
returns table (child_id uuid, fair_id uuid, range_earned integer,
               earned integer, available integer)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
with f as (
  select id, starts_on, ends_on from public.tayio_fairs where year_id = p_year
),
kids as (
  select ch.id from public.children ch
   where ch.is_active
     and (p_class is null or ch.class_id = p_class)
     and (p_child is null or ch.id = p_child)
),
got as (
  select started.id as fair_id, t.child_id, t.earned
    from (select * from f where f.starts_on <= current_date) started
   cross join lateral public.tayio_earned(
     p_year, p_class, p_child, started.starts_on, started.ends_on) t
),
used as (
  select sp.fair_id, sp.child_id, sum(sp.amount) as v
    from public.tayio_spends sp
    join f on f.id = sp.fair_id
   where p_child is null or sp.child_id = p_child
   group by sp.fair_id, sp.child_id
),
run as (
  select k.id as child_id, f.id as fair_id, f.starts_on,
         coalesce(g.earned, 0) as here,
         sum(coalesce(g.earned, 0)) over w as upto,
         sum(coalesce(g.earned, 0) - coalesce(u.v, 0)) over w as remains
    from kids k
   cross join f
    left join got g on g.fair_id = f.id and g.child_id = k.id
    left join used u on u.fair_id = f.id and u.child_id = k.id
  window w as (partition by k.id order by f.starts_on)
)
select r.child_id, r.fair_id, r.here::int, r.upto::int,
       greatest(0, min(r.remains) over (partition by r.child_id
                                            order by r.starts_on desc))::int
  from run r;
$$;

-- The معرض a wallet talks about: the open one or the next, else the last held.
create or replace function public.fair_of_now(p_year uuid)
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select f.id
    from public.tayio_fairs f
   cross join lateral (
     select max(d) as last,
            min(d) filter (
              where d >= (now() at time zone 'Africa/Cairo')::date
                and (f.closed_at is null
                     or d > (f.closed_at at time zone 'Africa/Cairo')::date)) as next
       from unnest(f.open_days) d) x
   where f.year_id = p_year
   order by x.next nulls last, x.last desc
   limit 1;
$$;

revoke all on function public.fair_balances(uuid, uuid, uuid) from public, anon, authenticated;
revoke all on function public.fair_of_now(uuid) from public, anon, authenticated;

-- Earned in the معرض periods so far, spent this year, and what they can spend.
-- No row in a year with no معرض: nothing counts yet.
create or replace function public.child_wallet(p_year uuid, p_child uuid)
returns table (earned integer, spent integer, available integer)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(b.earned, 0),
         coalesce((select sum(sp.amount)::int
                     from public.tayio_spends sp
                     join public.tayio_fairs f on f.id = sp.fair_id
                    where f.year_id = p_year and sp.child_id = p_child), 0),
         coalesce(b.available, 0)
    from (select public.fair_of_now(p_year) as id) n
    left join public.fair_balances(p_year, null, p_child) b on b.fair_id = n.id
   where n.id is not null
     and public.fair_sees_class((select c.class_id from public.children c
                                  where c.id = p_child));
$$;

-- «معاه» for every child the caller sees, the number the wallet shows. Empty in
-- a year with no معرض.
create or replace function public.fair_wallets(p_year uuid, p_class uuid default null)
returns table (child_id uuid, available integer)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select b.child_id, b.available
    from public.fair_balances(p_year, p_class) b
    join public.children ch on ch.id = b.child_id
   where b.fair_id = public.fair_of_now(p_year)
     and public.fair_sees_class(ch.class_id);
$$;

create or replace function public.fair_children(p_fair uuid, p_class uuid default null)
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
    bal as (
      select b.child_id, b.range_earned, b.available
        from public.fair_balances(v_fair.year_id, p_class) b
       where b.fair_id = p_fair
    ),
    here as (
      select sp.child_id, sum(sp.amount)::int as v
        from public.tayio_spends sp where sp.fair_id = p_fair group by sp.child_id
    )
    select k.id, k.full_name, k.class_id, c.name,
           coalesce(bal.range_earned, 0),
           coalesce(bal.available, 0),
           coalesce(h.v, 0),
           h.child_id is not null or v.child_id is not null,
           v.marked_by
      from kids k
      join public.classes c on c.id = k.class_id
      left join bal on bal.child_id = k.id
      left join here h on h.child_id = k.id
      left join public.tayio_fair_visits v on v.fair_id = p_fair and v.child_id = k.id
     order by coalesce(bal.range_earned, 0) desc, k.full_name;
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

-- The same as before, but the limit is this معرض's balance.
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
      raise exception 'اتسجّل % طايو خلاص. راجع «سجل الاستخدام».', v_saved.amount;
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
  select b.available into v_avail
    from public.fair_balances(v_year, null, p_child) b where b.fair_id = p_fair;
  v_avail := coalesce(v_avail, 0);
  if p_amount > v_avail then
    raise exception 'معاه % بس', v_avail;
  end if;

  insert into public.tayio_spends (id, fair_id, child_id, class_id, amount, recorded_by)
  values (v_id, p_fair, p_child, v_class, p_amount, auth.uid());
  return v_id;
end;
$$;
