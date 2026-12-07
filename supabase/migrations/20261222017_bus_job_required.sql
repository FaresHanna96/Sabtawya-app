-- A رحلة or a مؤتمر always has two jobs: «حجز الأتوبيسات» (booking them,
-- a plain job) and «توزيع الأتوبيسات» (the bus setup, renamed from «توزيع
-- الباصات»). Such an activity gets them when it is made (or turned into
-- one), and they cannot be removed or change kind while it stays that kind.
-- Other activities may still add them from the job suggestions.

alter table public.event_responsibilities
  drop constraint if exists event_responsibilities_kind_check;
alter table public.event_responsibilities
  add constraint event_responsibilities_kind_check
  check (kind in ('bus', 'bus_booking'));
create unique index if not exists event_responsibilities_one_bus_booking
  on public.event_responsibilities (event_id) where kind = 'bus_booking';

update public.event_responsibilities
   set title = 'توزيع الأتوبيسات',
       note = case when note = 'عدد الباصات، الفصول اللي على كل باص، ومسؤول كل باص'
                   then 'عدد الأتوبيسات، الفصول اللي على كل أتوبيس، ومسؤول كل أتوبيس'
                   else note end
 where kind = 'bus' and title = 'توزيع الباصات';

create or replace function public._bus_job_required(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.events e
                  where e.id = p_event and e.kind in ('trip', 'conference'));
$$;
revoke all on function public._bus_job_required(uuid) from public, anon;
grant execute on function public._bus_job_required(uuid) to authenticated;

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
  where e.id = p_event and e.kind in ('trip', 'conference')
    and not exists (select 1 from public.event_responsibilities r
                     where r.event_id = e.id and r.kind = j.kind);
$$;
revoke all on function public._ensure_bus_job(uuid) from public, anon, authenticated;

create or replace function public.events_bus_job()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform public._ensure_bus_job(new.id);
  return new;
end;
$$;
drop trigger if exists events_bus_job on public.events;
create trigger events_bus_job after insert or update of kind on public.events
  for each row execute function public.events_bus_job();

-- Keeps the required job: no removing it, no making it plain. Removing the
-- whole activity still takes it along.
create or replace function public.event_responsibilities_keep_bus()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if old.kind in ('bus', 'bus_booking') and public._bus_job_required(old.event_id)
     and (tg_op = 'DELETE' or new.kind is distinct from old.kind) then
    raise exception '«%» مهمة أساسية في الرحلة والمؤتمر، مينفعش تتشال', old.title
      using errcode = 'P0001';
  end if;
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;
drop trigger if exists event_responsibilities_keep_bus on public.event_responsibilities;
create trigger event_responsibilities_keep_bus
  before delete or update of kind on public.event_responsibilities
  for each row execute function public.event_responsibilities_keep_bus();

-- Trips and conferences still coming (or just back) get theirs now.
select public._ensure_bus_job(e.id) from public.events e
 where e.kind in ('trip', 'conference')
   and coalesce(e.return_date, e.event_date)
       >= (now() at time zone 'Africa/Cairo')::date - 7;

-- As in 20261222015/016, saying «أتوبيس».
create or replace function public.set_event_bus_count(p_event uuid, p_count integer)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.can_edit_buses(p_event) then
    raise exception 'مش مسموح لك تعدّل الأتوبيسات' using errcode = '42501';
  end if;
  if p_count is null or p_count < 0 or p_count > 50 then
    raise exception 'عدد الأتوبيسات من 0 لـ 50' using errcode = 'P0001';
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
    raise exception 'مش مسموح لك تعدّل الأتوبيسات' using errcode = '42501';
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
      'اتشالت مسؤولية الأتوبيس',
      'مبقتش مسؤول أتوبيس ' || v_bus.number || ' في «' || v_title || '»',
      v_bus.event_id);
  end if;
  if p_servant is not null and p_servant <> auth.uid() then
    perform public._hub_notify(array[p_servant], 'event_leader',
      'مسؤول أتوبيس 🚌',
      'إنت مسؤول أتوبيس ' || v_bus.number || ' في «' || v_title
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
    raise exception 'مش مسموح لك تعدّل الأتوبيسات' using errcode = '42501';
  end if;
  delete from public.event_bus_classes
   where bus_id = p_bus and not (class_id = any (coalesce(p_classes, '{}')));
  insert into public.event_bus_classes (event_id, class_id, bus_id)
  select v_event, c.id, p_bus
  from public.classes c where c.id = any (coalesce(p_classes, '{}'))
  on conflict (event_id, class_id) do update set bus_id = excluded.bus_id;
end;
$$;

create or replace function public.set_responsibility_kind(p_id uuid, p_kind text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event uuid;
begin
  select event_id into v_event from public.event_responsibilities where id = p_id;
  if v_event is null or not public.can_manage_event(v_event) then
    raise exception 'مش مسموح لك تغيّر نوع المهمة' using errcode = '42501';
  end if;
  if p_kind is not null and p_kind <> 'bus' then
    raise exception 'نوع مهمة مش معروف' using errcode = 'P0001';
  end if;
  if p_kind = 'bus' and exists (
       select 1 from public.event_responsibilities r
       where r.event_id = v_event and r.kind = 'bus' and r.id <> p_id) then
    raise exception 'فيه مهمة توزيع أتوبيسات للنشاط ده بالفعل' using errcode = 'P0001';
  end if;
  update public.event_responsibilities set kind = p_kind where id = p_id;
end;
$$;
