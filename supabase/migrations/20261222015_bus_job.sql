-- «توزيع الباصات» becomes a normal job of every trip: it shows in «المهام»
-- with its servants, state and tick like any job, and opens the bus setup.
-- Its servants may set the buses up too (count, classes, bus leaders), as
-- the admin and the trip's leader may.

alter table public.event_responsibilities
  add column if not exists kind text;
do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'event_responsibilities_kind_check') then
    alter table public.event_responsibilities
      add constraint event_responsibilities_kind_check check (kind in ('bus'));
  end if;
end $$;
create unique index if not exists event_responsibilities_one_bus_job
  on public.event_responsibilities (event_id) where kind = 'bus';

-- The trip's bus job, made once.
create or replace function public._ensure_bus_job(p_event uuid)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  insert into public.event_responsibilities (event_id, title, note, kind, created_by)
  select e.id, 'توزيع الباصات',
         'عدد الباصات، الفصول اللي على كل باص، ومسؤول كل باص',
         'bus', e.created_by
  from public.events e
  where e.id = p_event and e.kind = 'trip'
  on conflict (event_id) where kind = 'bus' do nothing;
$$;
revoke all on function public._ensure_bus_job(uuid) from public, anon, authenticated;

create or replace function public.events_bus_job()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.kind = 'trip' then
    perform public._ensure_bus_job(new.id);
  end if;
  return new;
end;
$$;
drop trigger if exists events_bus_job on public.events;
create trigger events_bus_job after insert or update of kind on public.events
  for each row execute function public.events_bus_job();

-- Trips still coming (or just back) get theirs now.
select public._ensure_bus_job(e.id) from public.events e
 where e.kind = 'trip'
   and coalesce(e.return_date, e.event_date)
       >= (now() at time zone 'Africa/Cairo')::date - 7;

-- The admin, the trip's leader, or a servant on its bus job.
create or replace function public.can_edit_buses(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.can_manage_event(p_event)
      or (public.auth_role() is not null and exists (
            select 1 from public.event_responsibilities r
            join public.event_responsibility_assignees a on a.responsibility_id = r.id
            where r.event_id = p_event and r.kind = 'bus' and a.servant_id = auth.uid()));
$$;
revoke all on function public.can_edit_buses(uuid) from public, anon;
grant execute on function public.can_edit_buses(uuid) to authenticated;

-- As in 20261222014, for whoever may edit the buses.
create or replace function public.set_event_bus_count(p_event uuid, p_count integer)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.can_edit_buses(p_event) then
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
  if v_bus.id is null or not public.can_edit_buses(v_bus.event_id) then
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
  if v_event is null or not public.can_edit_buses(v_event) then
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

-- As in 20261222010, plus the job's kind; the bus job comes first.
create or replace function public.event_job_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', r.id,
      'event_id', r.event_id,
      'title', r.title,
      'note', r.note,
      'due_date', r.due_date,
      'state', r.state,
      'self_added', r.self_added,
      'kind', r.kind,
      'created_at', r.created_at,
      'assignees', coalesce((
        select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name)
                         order by p.full_name)
        from public.event_responsibility_assignees a
        join public.profiles p on p.id = a.servant_id
        where a.responsibility_id = r.id), '[]'::jsonb),
      'items', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'id', i.id, 'text', i.text, 'done', i.done,
                 'position', i.position,
                 'servant_id', i.servant_id,
                 'servant_name', sp.full_name)
               order by i.position, i.created_at)
        from public.event_responsibility_items i
        left join public.profiles sp on sp.id = i.servant_id
        where i.responsibility_id = r.id), '[]'::jsonb))
    order by (r.kind = 'bus') desc nulls last, r.due_date nulls last, r.created_at), '[]'::jsonb)
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;
revoke all on function public.event_job_list(uuid) from public, anon;
grant execute on function public.event_job_list(uuid) to authenticated;
