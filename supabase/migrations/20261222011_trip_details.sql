-- Trips and activities, part 2: what kind of activity it is, where and when the
-- servants meet, how many seats there are, and a trip-day bus list. Also the
-- servants going (and the leader) are told the day before the activity.
-- Additive only: existing rows keep working with the defaults.

alter table public.events
  add column if not exists kind text not null default 'activity',
  add column if not exists place text,
  add column if not exists map_url text,
  add column if not exists meet_time time,
  add column if not exists return_time time,
  -- A conference can come back days later; null = same day.
  add column if not exists return_date date,
  add column if not exists capacity integer;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'events_kind_check') then
    alter table public.events
      add constraint events_kind_check check (kind in ('trip', 'activity', 'conference', 'spiritual'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'events_capacity_check') then
    alter table public.events
      add constraint events_capacity_check check (capacity is null or capacity > 0);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'events_return_date_check') then
    alter table public.events
      add constraint events_return_date_check
      check (return_date is null or return_date >= event_date);
  end if;
end $$;

-- ================================================================ seats

-- A child is booked once they reserved a place or paid anything.
create or replace function public.event_is_booked(p_event uuid, p_child uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.event_reservations r
                  where r.event_id = p_event and r.child_id = p_child)
      or exists (select 1 from public.event_payments p
                  where p.event_id = p_event and p.child_id = p_child);
$$;

create or replace function public.event_booked_count(p_event uuid)
returns integer
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select count(*)::int from (
    select child_id from public.event_reservations where event_id = p_event
    union
    select child_id from public.event_payments where event_id = p_event
  ) b;
$$;

-- A new booking (a reservation, or the first payment of a child not booked)
-- is refused once every seat is taken.
create or replace function public.check_event_capacity()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_capacity integer;
begin
  select capacity into v_capacity from public.events where id = new.event_id;
  if v_capacity is null or public.event_is_booked(new.event_id, new.child_id) then
    return new;
  end if;
  perform pg_advisory_xact_lock(hashtext('event-seats-' || new.event_id::text));
  if public.event_booked_count(new.event_id) >= v_capacity then
    raise exception 'الأماكن كملت' using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists event_reservations_capacity on public.event_reservations;
create trigger event_reservations_capacity
  before insert on public.event_reservations
  for each row execute function public.check_event_capacity();

drop trigger if exists event_payments_capacity on public.event_payments;
create trigger event_payments_capacity
  before insert on public.event_payments
  for each row execute function public.check_event_capacity();

-- ================================================================ trip day

create table if not exists public.event_checkins (
  event_id   uuid        not null references public.events (id) on delete cascade,
  child_id   uuid        not null references public.children (id) on delete cascade,
  checked_by uuid        references public.profiles (id) on delete set null,
  checked_at timestamptz not null default now(),
  primary key (event_id, child_id)
);

alter table public.event_checkins enable row level security;

drop policy if exists ec_select on public.event_checkins;
create policy ec_select on public.event_checkins
  for select to authenticated
  using (public.auth_role() is not null);

grant select on public.event_checkins to authenticated;

-- Who may tick children onto the bus: an admin, the activity's leader, or a
-- servant who answered «جاي».
create or replace function public.can_check_in(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null and (
    coalesce(public.is_admin(), false)
    or public.is_event_leader(p_event)
    or exists (select 1 from public.event_rsvps v
                where v.event_id = p_event and v.user_id = auth.uid() and v.choice = 0));
$$;

-- The bus list: every booked child, their class and whether they got on.
create or replace function public.event_checkin_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'child_id', c.id,
           'child_name', c.full_name,
           'class_id', c.class_id,
           'class_name', cl.name,
           'class_order', coalesce(cl.sort_order, 0),
           'checked', ck.child_id is not null)
         order by coalesce(cl.sort_order, 0), cl.name, c.full_name), '[]'::jsonb)
  from public.children c
  left join public.classes cl on cl.id = c.class_id
  left join public.event_checkins ck on ck.event_id = p_event and ck.child_id = c.id
  where public.can_check_in(p_event)
    and public.event_is_booked(p_event, c.id);
$$;

-- Ticks (or unticks) one child, from the day before to the day after the
-- return (the activity's day when it comes back the same day).
create or replace function public.set_event_checkin(p_event uuid, p_child uuid, p_on boolean)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_day   date;
  v_back  date;
  v_today date := (now() at time zone 'Africa/Cairo')::date;
begin
  if not public.can_check_in(p_event) then
    raise exception 'مش مسموح لك تسجّل الركوب في النشاط ده' using errcode = '42501';
  end if;
  select event_date, coalesce(return_date, event_date) into v_day, v_back
    from public.events where id = p_event;
  if v_day is null or v_today < v_day - 1 or v_today > v_back + 1 then
    raise exception 'تسجيل الركوب بيفتح يوم الرحلة بس' using errcode = 'P0001';
  end if;
  if not public.event_is_booked(p_event, p_child) then
    raise exception 'المخدوم ده مش حاجز في الرحلة' using errcode = 'P0001';
  end if;
  if p_on then
    insert into public.event_checkins (event_id, child_id, checked_by)
    values (p_event, p_child, auth.uid())
    on conflict (event_id, child_id) do nothing;
  else
    delete from public.event_checkins where event_id = p_event and child_id = p_child;
  end if;
end;
$$;

revoke all on function public.set_event_checkin(uuid, uuid, boolean) from public, anon;
grant execute on function public.set_event_checkin(uuid, uuid, boolean) to authenticated;
revoke all on function public.event_checkin_list(uuid) from public, anon;
grant execute on function public.event_checkin_list(uuid) to authenticated;
revoke all on function public.can_check_in(uuid) from public, anon;
grant execute on function public.can_check_in(uuid) to authenticated;

-- ================================================================ summaries

-- As in 20261222010, plus whether I lead it, my answer to «جاي معانا؟», seats
-- booked (every class) and how many got on the bus.
create or replace function public.event_hub_summaries()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_object_agg(e.id, jsonb_build_object(
    'jobs_total', (select count(*) from public.event_responsibilities r
                    where r.event_id = e.id),
    'jobs_done', (select count(*) from public.event_responsibilities r
                   where r.event_id = e.id and r.state = 'done'),
    'preps_total', (select count(*) from public.event_preps x
                     where x.event_id = e.id),
    'preps_accepted', (select count(*) from public.event_preps x
                        where x.event_id = e.id and x.status = 'accepted'),
    'my_open_jobs', (select count(*) from public.event_responsibilities r
                      where r.event_id = e.id and r.state <> 'done'
                        and exists (select 1
                              from public.event_responsibility_assignees a
                              where a.responsibility_id = r.id
                                and a.servant_id = auth.uid())),
    'my_preps_todo', (select count(*) from public.event_preps x
                       where x.event_id = e.id and public.is_prep_servant(x.id)
                         and x.status = 'assigned'),
    'my_preps_returned', (select count(*) from public.event_preps x
                           where x.event_id = e.id and public.is_prep_servant(x.id)
                             and x.status = 'commented'),
    'i_lead', coalesce(e.leader_id = auth.uid(), false),
    'my_rsvp', (select v.choice from public.event_rsvps v
                 where v.event_id = e.id and v.user_id = auth.uid()),
    'leader_id', e.leader_id,
    'booked', public.event_booked_count(e.id),
    'checked_in', (select count(*) from public.event_checkins k
                    where k.event_id = e.id))), '{}'::jsonb)
  from public.events e
  where public.auth_role() is not null
    and e.event_date >= current_date - 30;
$$;

-- One activity: as in 20261222010, plus my answer and the bus count.
create or replace function public.event_hub_summary(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'jobs_total',      count(*),
    'jobs_done',       count(*) filter (where r.state = 'done'),
    'jobs_unassigned', count(*) filter (where not exists (
        select 1 from public.event_responsibility_assignees a
        where a.responsibility_id = r.id)),
    'preps_total',    (select count(*) from public.event_preps x where x.event_id = p_event),
    'preps_accepted', (select count(*) from public.event_preps x
                        where x.event_id = p_event and x.status = 'accepted'),
    'preps_pending',  (select count(*) from public.event_preps x
                        where x.event_id = p_event and x.status = 'pending'),
    'my_open_jobs',    count(*) filter (where r.state <> 'done' and exists (
        select 1 from public.event_responsibility_assignees a
        where a.responsibility_id = r.id and a.servant_id = auth.uid())),
    'my_preps_todo',  (select count(*) from public.event_preps x
                        where x.event_id = p_event and public.is_prep_servant(x.id)
                          and x.status = 'assigned'),
    'my_preps_returned', (select count(*) from public.event_preps x
                        where x.event_id = p_event and public.is_prep_servant(x.id)
                          and x.status = 'commented'),
    'leader_id',   (select e.leader_id from public.events e where e.id = p_event),
    'leader_name', (select p.full_name from public.events e
                    join public.profiles p on p.id = e.leader_id
                    where e.id = p_event),
    'i_lead',      public.is_event_leader(p_event),
    'my_rsvp',     (select v.choice from public.event_rsvps v
                     where v.event_id = p_event and v.user_id = auth.uid()),
    'can_check_in', public.can_check_in(p_event),
    'booked',      public.event_booked_count(p_event),
    'checked_in',  (select count(*) from public.event_checkins k
                     where k.event_id = p_event))
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;

-- ================================================================ reminders

-- The day before: as in 20261222010, plus the activity itself being tomorrow.
create or replace function public.notify_event_due(
  p_force boolean default false,
  p_today date default null
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now      timestamp := now() at time zone 'Africa/Cairo';
  v_today    date := coalesce(p_today, v_now::date);
  v_tomorrow date;
  v_sent     integer := 0;
  v_n        integer;
  r          record;
begin
  if not p_force and extract(hour from v_now) <> 17 then
    return 0;
  end if;
  v_tomorrow := v_today + 1;

  for r in
    select a.servant_id, e.id as event_id,
           'مسؤولية «' || j.title || '» لـ «' || e.title || '» ميعادها بكرة' as body
    from public.event_responsibilities j
    join public.events e on e.id = j.event_id and coalesce(e.return_date, e.event_date) >= v_today
    join public.event_responsibility_assignees a on a.responsibility_id = j.id
    join public.profiles p on p.id = a.servant_id and p.is_active and not p.is_hidden
    where j.state <> 'done' and j.due_date = v_tomorrow
  loop
    if not exists (
         select 1 from public.notifications n
         where n.kind = 'event_due' and n.user_id = r.servant_id
           and n.ref_id = r.event_id and n.body = r.body
           and n.created_at > now() - interval '20 hours') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (r.servant_id, 'event_due', 'ميعاد بكرة ⏰', r.body, r.event_id);
      v_sent := v_sent + 1;
    end if;
  end loop;

  for r in
    select ps.servant_id, e.id as event_id,
           'تحضير «' || x.title || '» لـ «' || e.title || '» ميعاده بكرة' as body
    from public.event_preps x
    join public.events e on e.id = x.event_id and coalesce(e.return_date, e.event_date) >= v_today
    join public.event_prep_servants ps on ps.prep_id = x.id
    join public.profiles p on p.id = ps.servant_id and p.is_active and not p.is_hidden
    where x.status in ('assigned', 'commented') and x.due_date = v_tomorrow
  loop
    if not exists (
         select 1 from public.notifications n
         where n.kind = 'event_due' and n.user_id = r.servant_id
           and n.ref_id = r.event_id and n.body = r.body
           and n.created_at > now() - interval '20 hours') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (r.servant_id, 'event_due', 'ميعاد بكرة ⏰', r.body, r.event_id);
      v_sent := v_sent + 1;
    end if;
  end loop;

  for r in
    select e.id as event_id, e.title,
           (select count(*) from public.v_child_event_balances b
             where b.event_id = e.id and b.remaining > 0
               and (b.reserved or b.total_paid > 0)) as owing
    from public.events e
    where e.payment_deadline = v_tomorrow and coalesce(e.return_date, e.event_date) >= v_today
  loop
    continue when r.owing = 0;
    insert into public.notifications (user_id, kind, title, body, ref_id)
    select p.id, 'event_due', 'آخر ميعاد للدفع بكرة',
           '«' || r.title || '»: ' || r.owing || ' لسه ما دفعوش',
           r.event_id
    from public.profiles p
    where p.role::text = 'admin' and p.is_active and not p.is_hidden
      and not exists (
        select 1 from public.notifications n
        where n.kind = 'event_due' and n.user_id = p.id and n.ref_id = r.event_id
          and n.title = 'آخر ميعاد للدفع بكرة'
          and n.created_at > now() - interval '20 hours');
    get diagnostics v_n = row_count;
    v_sent := v_sent + v_n;
  end loop;

  -- The activity is tomorrow: its leader and the servants going hear it once,
  -- with where and when to meet when those were set.
  for r in
    select u.user_id, e.id as event_id,
           case e.kind when 'trip' then 'الرحلة بكرة 🚌'
                       when 'conference' then 'المؤتمر بكرة ⛺'
                       when 'spiritual' then 'اليوم الروحي بكرة 🙏'
                       else 'النشاط بكرة 📅' end as title,
           '«' || e.title || '» بكرة'
             || coalesce(' • التجمع ' || to_char(e.meet_time, 'HH12:MI')
                  || case when e.meet_time < '12:00' then ' ص' else ' م' end, '')
             || coalesce(' • ' || nullif(trim(e.place), ''), '') as body
    from public.events e
    cross join lateral (
      select e.leader_id as user_id where e.leader_id is not null
      union
      select v.user_id from public.event_rsvps v
       where v.event_id = e.id and v.choice = 0
    ) u
    join public.profiles p on p.id = u.user_id and p.is_active and not p.is_hidden
    where e.event_date = v_tomorrow
  loop
    if not exists (
         select 1 from public.notifications n
         where n.kind = 'event_tomorrow' and n.user_id = r.user_id
           and n.ref_id = r.event_id
           and n.created_at > now() - interval '20 hours') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (r.user_id, 'event_tomorrow', r.title, r.body, r.event_id);
      v_sent := v_sent + 1;
    end if;
  end loop;

  return v_sent;
end;
$$;
revoke all on function public.notify_event_due(boolean, date)
  from public, anon, authenticated;

