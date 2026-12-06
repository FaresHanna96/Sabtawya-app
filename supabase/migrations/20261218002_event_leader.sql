-- Event hub, part 2: a leader for the activity. أمين الخدمة names one servant;
-- the leader may review the activity's preps and sees everything in it, and is
-- told what the servants do (like the admins). Assigning jobs and preps stays
-- the admin's.

alter table public.events
  add column if not exists leader_id uuid
    references public.profiles (id) on delete set null;

create or replace function public.is_event_leader(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.events e
    join public.profiles p on p.id = e.leader_id and p.is_active
    where e.id = p_event and e.leader_id = auth.uid());
$$;

-- Who reviews an activity's preps: any admin, and its leader.
create or replace function public.can_review_event(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(public.is_admin(), false) or public.is_event_leader(p_event);
$$;

create or replace function public.set_event_leader(p_event uuid, p_servant uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event public.events;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin names a leader' using errcode = '42501';
  end if;
  select * into v_event from public.events where id = p_event;
  if v_event.id is null then
    raise exception 'النشاط مش موجود.' using errcode = 'P0001';
  end if;
  if p_servant is not null and not exists (
       select 1 from public.profiles p
       where p.id = p_servant and p.is_active and not p.is_hidden
         and p.role::text in ('servant', 'general_servant')) then
    raise exception 'الخادم ده مش متاح.' using errcode = 'P0001';
  end if;
  if v_event.leader_id is not distinct from p_servant then
    return;
  end if;

  update public.events set leader_id = p_servant where id = p_event;

  if v_event.leader_id is not null then
    perform public._hub_notify(array[v_event.leader_id], 'event_leader',
      'اتشالت القيادة', 'مبقتش قائد «' || v_event.title || '»', p_event);
  end if;
  if p_servant is not null then
    perform public._hub_notify(array[p_servant], 'event_leader',
      'اتعيّنت قائد النشاط ⭐', 'إنت قائد «' || v_event.title
        || '»: بتراجع التحضيرات وبتتابع كل المسؤوليات', p_event);
  end if;
end;
$$;

-- A servant's change reaches the admins and the activity's leader (never the
-- person who made it, and nobody when an admin made it).
create or replace function public._hub_notify_admins_once(
  p_kind text, p_title text, p_body text, p_ref uuid
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if public.is_admin() then
    return;
  end if;
  if exists (
    select 1 from public.notifications n
    where n.kind = p_kind and n.ref_id = p_ref and n.body = p_body
      and n.created_at > now() - interval '1 hour') then
    return;
  end if;
  perform public.notify_admins(p_kind, p_title, p_body, p_ref);
  perform public._hub_notify(
    array(select e.leader_id from public.events e
           where e.id = p_ref and e.leader_id is not null),
    p_kind, p_title, p_body, p_ref);
end;
$$;
revoke all on function public._hub_notify_admins_once(text, text, text, uuid)
  from public, anon, authenticated;

-- The overview's numbers, now with the leader.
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
    'preps_total', 0, 'preps_accepted', 0, 'preps_pending', 0,
    'my_open_jobs',    count(*) filter (where r.state <> 'done' and exists (
        select 1 from public.event_responsibility_assignees a
        where a.responsibility_id = r.id and a.servant_id = auth.uid())),
    'my_preps_todo', 0, 'my_preps_returned', 0,
    'leader_id',   (select e.leader_id from public.events e where e.id = p_event),
    'leader_name', (select p.full_name from public.events e
                    join public.profiles p on p.id = e.leader_id
                    where e.id = p_event),
    'i_lead',      public.is_event_leader(p_event))
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'is_event_leader(uuid)', 'can_review_event(uuid)',
    'set_event_leader(uuid, uuid)', 'event_hub_summary(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
