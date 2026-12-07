-- «هيحتاج أتوبيسات» on the activity form decides whether an activity has the
-- two required bus jobs (from 20261222017), whatever its kind. It starts on
-- for a رحلة or a مؤتمر. Turned off, the jobs stay as plain optional ones.

alter table public.events
  add column if not exists needs_buses boolean;
update public.events set needs_buses = kind in ('trip', 'conference')
 where needs_buses is null;
alter table public.events
  alter column needs_buses set default false,
  alter column needs_buses set not null;

create or replace function public._bus_job_required(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.events e
                  where e.id = p_event and e.needs_buses);
$$;

create or replace function public._ensure_bus_job(p_event uuid)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  insert into public.event_responsibilities (event_id, title, note, kind, created_by)
  select e.id, j.title, j.note, j.kind, e.created_by
  from public.events e
  cross join (values
    ('bus_booking', 'حجز الأتوبيسات',
     'الكلام مع شركة الأتوبيسات، العدد، المعاد والدفع'),
    ('bus', 'توزيع الأتوبيسات',
     'عدد الأتوبيسات، الفصول اللي على كل أتوبيس، ومسؤول كل أتوبيس')
  ) as j(kind, title, note)
  where e.id = p_event and e.needs_buses
    and not exists (select 1 from public.event_responsibilities r
                     where r.event_id = e.id and r.kind = j.kind);
$$;

drop trigger if exists events_bus_job on public.events;
create trigger events_bus_job after insert or update of needs_buses on public.events
  for each row execute function public.events_bus_job();

-- The message says why, whatever the kind.
create or replace function public.event_responsibilities_keep_bus()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if old.kind in ('bus', 'bus_booking') and public._bus_job_required(old.event_id)
     and (tg_op = 'DELETE' or new.kind is distinct from old.kind) then
    raise exception '«%» مهمة أساسية لأن النشاط هيحتاج أتوبيسات، مينفعش تتشال', old.title
      using errcode = 'P0001';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

-- The bus state, plus whether I may set the buses up (for the button on the
-- boarding list and the «تسجيل الركوب» step).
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
                where b.id = public.my_event_bus(p_event)),
    'can_edit_buses', public.can_edit_buses(p_event))
  where public.auth_role() is not null;
$$;

-- ================================================================ who sees

-- Every bus (its classes and children): the admin, the activity's leader and
-- the servants on «توزيع الأتوبيسات». A bus leader sees their own bus only;
-- anyone else, none.
create or replace function public._can_check_in_all(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null and public.can_edit_buses(p_event);
$$;

create or replace function public.event_bus_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with me as (
    select public.can_edit_buses(p_event) as all_ok,
           public.my_event_bus(p_event) as my_bus
  ), shown as (
    select b.* from public.event_buses b, me
    where b.event_id = p_event and (me.all_ok or b.id = me.my_bus)
  )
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
      from shown b
      left join public.profiles p on p.id = b.leader_id), '[]'::jsonb),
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
      where (select all_ok from me) and (cl.is_active or x.n > 0)
         or exists (select 1 from shown s
                     join public.event_bus_classes bc on bc.bus_id = s.id
                     where bc.class_id = cl.id)), '[]'::jsonb))
  where public.auth_role() is not null;
$$;
