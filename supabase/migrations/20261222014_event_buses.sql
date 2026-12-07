-- «توزيع الباصات» of a trip: how many buses, which classes ride each (a whole
-- class rides one bus; a bus takes several classes) and one leader per bus.
-- The admin and the trip's leader set them up (on the «المهام» tab). On the
-- trip day a bus leader ticks the children of their own bus; the admin, the
-- trip's leader and the servants going still tick everyone.

create table if not exists public.event_buses (
  id         uuid        primary key default gen_random_uuid(),
  event_id   uuid        not null references public.events (id) on delete cascade,
  number     integer     not null check (number between 1 and 50),
  leader_id  uuid        references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  constraint event_buses_number_key unique (event_id, number)
);

create table if not exists public.event_bus_classes (
  event_id uuid not null references public.events (id) on delete cascade,
  class_id uuid not null references public.classes (id) on delete cascade,
  bus_id   uuid not null references public.event_buses (id) on delete cascade,
  primary key (event_id, class_id)
);
create index if not exists event_bus_classes_bus_idx
  on public.event_bus_classes (bus_id);

alter table public.event_buses enable row level security;
alter table public.event_bus_classes enable row level security;

drop policy if exists eb_select on public.event_buses;
create policy eb_select on public.event_buses
  for select to authenticated using (public.auth_role() is not null);
drop policy if exists ebc_select on public.event_bus_classes;
create policy ebc_select on public.event_bus_classes
  for select to authenticated using (public.auth_role() is not null);
grant select on public.event_buses, public.event_bus_classes to authenticated;

-- ================================================================ helpers

-- The bus a child rides: the bus of their class.
create or replace function public._child_bus(p_event uuid, p_child uuid)
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select bc.bus_id
  from public.children c
  join public.event_bus_classes bc on bc.event_id = p_event and bc.class_id = c.class_id
  where c.id = p_child;
$$;
revoke all on function public._child_bus(uuid, uuid) from public, anon, authenticated;

-- Ticks every booked child: the admin, the trip's leader, a servant going.
create or replace function public._can_check_in_all(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null and (
    coalesce(public.is_admin(), false)
    or coalesce(public.is_event_leader(p_event), false)
    or exists (select 1 from public.event_rsvps v
                where v.event_id = p_event and v.user_id = auth.uid() and v.choice = 0));
$$;
revoke all on function public._can_check_in_all(uuid) from public, anon;
grant execute on function public._can_check_in_all(uuid) to authenticated;

-- The bus the caller leads on this trip, if any.
create or replace function public.my_event_bus(p_event uuid)
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select b.id from public.event_buses b
  join public.profiles p on p.id = b.leader_id and p.is_active
  where b.event_id = p_event and b.leader_id = auth.uid()
  order by b.number limit 1;
$$;
revoke all on function public.my_event_bus(uuid) from public, anon;
grant execute on function public.my_event_bus(uuid) to authenticated;

-- Who may open the bus list: as before, plus a bus leader.
create or replace function public.can_check_in(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public._can_check_in_all(p_event)
      or (public.auth_role() is not null and public.my_event_bus(p_event) is not null);
$$;

-- ================================================================ set up

-- The buses of a trip and the classes that have booked children.
create or replace function public.event_bus_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'buses', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', b.id,
               'number', b.number,
               'leader_id', b.leader_id,
               'leader_name', p.full_name,
               'class_ids', coalesce((
                 select jsonb_agg(bc.class_id)
                 from public.event_bus_classes bc where bc.bus_id = b.id), '[]'::jsonb))
             order by b.number)
      from public.event_buses b
      left join public.profiles p on p.id = b.leader_id
      where b.event_id = p_event), '[]'::jsonb),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', cl.id,
               'name', cl.name,
               'booked', x.n)
             order by cl.sort_order, cl.name)
      from public.classes cl
      join lateral (
        select count(*) as n from public.children c
        where c.class_id = cl.id and public.event_is_booked(p_event, c.id)) x on true
      where cl.is_active or x.n > 0), '[]'::jsonb))
  where public.auth_role() is not null;
$$;
revoke all on function public.event_bus_list(uuid) from public, anon;
grant execute on function public.event_bus_list(uuid) to authenticated;

-- How many buses: adds the missing ones or takes off the last ones (their
-- classes are then on no bus).
create or replace function public.set_event_bus_count(p_event uuid, p_count integer)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.can_manage_event(p_event) then
    raise exception 'مش مسموح لك تعدّل الباصات' using errcode = '42501';
  end if;
  if p_count is null or p_count < 0 or p_count > 50 then
    raise exception 'عدد الباصات من 0 لـ 50' using errcode = 'P0001';
  end if;
  delete from public.event_buses where event_id = p_event and number > p_count;
  insert into public.event_buses (event_id, number)
  select p_event, n from generate_series(1, p_count) n
  on conflict (event_id, number) do nothing;
end;
$$;
revoke all on function public.set_event_bus_count(uuid, integer) from public, anon;
grant execute on function public.set_event_bus_count(uuid, integer) to authenticated;

-- The bus's leader (null: none); they hear it, as the one taken off does.
create or replace function public.set_event_bus_leader(p_bus uuid, p_servant uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_bus   public.event_buses;
  v_title text;
begin
  select * into v_bus from public.event_buses where id = p_bus;
  if v_bus.id is null or not public.can_manage_event(v_bus.event_id) then
    raise exception 'مش مسموح لك تعدّل الباصات' using errcode = '42501';
  end if;
  if p_servant is not null and not exists (
       select 1 from public.profiles p
       where p.id = p_servant and p.is_active
         and p.role::text in ('admin', 'servant', 'general_servant')) then
    raise exception 'الخادم ده مش موجود' using errcode = 'P0001';
  end if;
  if v_bus.leader_id is not distinct from p_servant then
    return;
  end if;
  update public.event_buses set leader_id = p_servant where id = p_bus;
  select title into v_title from public.events where id = v_bus.event_id;
  if v_bus.leader_id is not null and v_bus.leader_id <> auth.uid() then
    perform public._hub_notify(array[v_bus.leader_id], 'event_leader',
      'اتشالت مسؤولية الباص',
      'مبقتش مسؤول باص ' || v_bus.number || ' في «' || v_title || '»',
      v_bus.event_id);
  end if;
  if p_servant is not null and p_servant <> auth.uid() then
    perform public._hub_notify(array[p_servant], 'event_leader',
      'مسؤول باص 🚌',
      'إنت مسؤول باص ' || v_bus.number || ' في «' || v_title
        || '»: هتسجّل ركوب أطفاله يوم الرحلة',
      v_bus.event_id);
  end if;
end;
$$;
revoke all on function public.set_event_bus_leader(uuid, uuid) from public, anon;
grant execute on function public.set_event_bus_leader(uuid, uuid) to authenticated;

-- The classes of a bus, all at once; a class chosen here leaves any other bus.
create or replace function public.set_event_bus_classes(p_bus uuid, p_classes uuid[])
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event uuid;
begin
  select event_id into v_event from public.event_buses where id = p_bus;
  if v_event is null or not public.can_manage_event(v_event) then
    raise exception 'مش مسموح لك تعدّل الباصات' using errcode = '42501';
  end if;
  delete from public.event_bus_classes
   where bus_id = p_bus and not (class_id = any (coalesce(p_classes, '{}')));
  insert into public.event_bus_classes (event_id, class_id, bus_id)
  select v_event, c.id, p_bus
  from public.classes c where c.id = any (coalesce(p_classes, '{}'))
  on conflict (event_id, class_id) do update set bus_id = excluded.bus_id;
end;
$$;
revoke all on function public.set_event_bus_classes(uuid, uuid[]) from public, anon;
grant execute on function public.set_event_bus_classes(uuid, uuid[]) to authenticated;

-- ================================================================ trip day

-- The bus list: as before, plus each child's bus. A bus leader who may not
-- tick everyone sees their own bus only.
create or replace function public.event_checkin_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with me as (
    select public._can_check_in_all(p_event) as all_ok,
           public.my_event_bus(p_event) as my_bus
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'child_id', c.id,
           'child_name', c.full_name,
           'class_id', c.class_id,
           'class_name', cl.name,
           'class_order', coalesce(cl.sort_order, 0),
           'bus_id', b.id,
           'bus_number', b.number,
           'checked', ck.child_id is not null)
         order by b.number nulls last, coalesce(cl.sort_order, 0), cl.name, c.full_name),
         '[]'::jsonb)
  from me, public.children c
  left join public.classes cl on cl.id = c.class_id
  left join public.event_bus_classes bc on bc.event_id = p_event and bc.class_id = c.class_id
  left join public.event_buses b on b.id = bc.bus_id
  left join public.event_checkins ck on ck.event_id = p_event and ck.child_id = c.id
  where public.auth_role() is not null
    and (me.all_ok or (me.my_bus is not null and b.id = me.my_bus))
    and public.event_is_booked(p_event, c.id);
$$;

-- As in 20261222011; a bus leader may tick the children of their bus.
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
  if not (public._can_check_in_all(p_event)
          or (public.my_event_bus(p_event) is not null
              and public._child_bus(p_event, p_child) = public.my_event_bus(p_event))) then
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

-- ================================================================ summary

-- How the buses stand, for the «توزيع الباصات» step.
create or replace function public.event_bus_state(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'buses_total', (select count(*) from public.event_buses b where b.event_id = p_event),
    'buses_no_leader', (select count(*) from public.event_buses b
                         where b.event_id = p_event and b.leader_id is null),
    'classes_no_bus', (select count(distinct c.class_id) from public.children c
                        where c.class_id is not null
                          and public.event_is_booked(p_event, c.id)
                          and not exists (select 1 from public.event_bus_classes bc
                                           where bc.event_id = p_event
                                             and bc.class_id = c.class_id)),
    'my_bus', (select b.number from public.event_buses b
                where b.id = public.my_event_bus(p_event)))
  where public.auth_role() is not null;
$$;
revoke all on function public.event_bus_state(uuid) from public, anon;
grant execute on function public.event_bus_state(uuid) to authenticated;
