-- Event hub, part 1: responsibilities (the jobs of running an activity: buses,
-- food, games, first aid ...). أمين الخدمة assigns them to servants; the
-- servant then runs their own job (state, notes, a checklist, hand it over or
-- bring a helper) and may add jobs for themself. Every step tells the right
-- people through `notifications` (push is triggered from that table).
-- Preps (the spiritual ones) are a different thing, see 20261218002.

create table if not exists public.event_responsibilities (
  id         uuid        primary key default gen_random_uuid(),
  event_id   uuid        not null references public.events (id) on delete cascade,
  title      text        not null check (length(btrim(title)) > 0),
  note       text,
  due_date   date,
  state      text        not null default 'todo'
             check (state in ('todo', 'doing', 'done')),
  done_at    timestamptz,
  self_added boolean     not null default false,
  created_by uuid        references public.profiles (id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists event_responsibilities_event_idx
  on public.event_responsibilities (event_id);

create table if not exists public.event_responsibility_assignees (
  responsibility_id uuid not null
    references public.event_responsibilities (id) on delete cascade,
  servant_id        uuid not null references public.profiles (id) on delete cascade,
  primary key (responsibility_id, servant_id)
);
create index if not exists event_resp_assignees_servant_idx
  on public.event_responsibility_assignees (servant_id);

-- The servant's own checklist inside a job.
create table if not exists public.event_responsibility_items (
  id                uuid        primary key default gen_random_uuid(),
  responsibility_id uuid        not null
    references public.event_responsibilities (id) on delete cascade,
  text              text        not null check (length(btrim(text)) > 0),
  done              boolean     not null default false,
  position          integer     not null default 0,
  created_at        timestamptz not null default now()
);
create index if not exists event_resp_items_job_idx
  on public.event_responsibility_items (responsibility_id, position);

-- ---------------------------------------------------------------- helpers

-- Admin, or one of the servants the job is on.
create or replace function public.is_job_member(p_job uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null
     and coalesce(public.is_admin(), false)
      or exists (
        select 1 from public.event_responsibility_assignees a
        where a.responsibility_id = p_job and a.servant_id = auth.uid());
$$;
revoke all on function public.is_job_member(uuid) from public, anon;
grant execute on function public.is_job_member(uuid) to authenticated;

create or replace function public._hub_actor_name()
returns text
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select full_name from public.profiles where id = auth.uid()), 'خادم');
$$;
revoke all on function public._hub_actor_name() from public, anon, authenticated;

-- One notice to each of [p_users] that is an active account, never to the
-- person doing it.
create or replace function public._hub_notify(
  p_users uuid[], p_kind text, p_title text, p_body text, p_ref uuid
) returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, p_kind, p_title, p_body, p_ref
  from public.profiles p
  where p.id = any (p_users)
    and p.is_active and not p.is_hidden
    and p.id is distinct from auth.uid();
$$;
revoke all on function public._hub_notify(uuid[], text, text, text, uuid)
  from public, anon, authenticated;

-- A servant's change, told to the admins once an hour per identical line.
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
end;
$$;
revoke all on function public._hub_notify_admins_once(text, text, text, uuid)
  from public, anon, authenticated;

create or replace function public._state_label(p_state text)
returns text
language sql
immutable
as $$
  select case p_state
    when 'done' then 'تمت'
    when 'doing' then 'شغال عليها'
    else 'مطلوبة' end;
$$;

-- ---------------------------------------------------------------- RLS

alter table public.event_responsibilities          enable row level security;
alter table public.event_responsibility_assignees  enable row level security;
alter table public.event_responsibility_items      enable row level security;

revoke all on public.event_responsibilities,
              public.event_responsibility_assignees,
              public.event_responsibility_items from anon, authenticated;
grant select on public.event_responsibilities,
                public.event_responsibility_assignees,
                public.event_responsibility_items to authenticated;
-- The checklist is written directly, by the job's servants and the admin.
grant insert, update, delete on public.event_responsibility_items to authenticated;

drop policy if exists event_resp_select on public.event_responsibilities;
create policy event_resp_select on public.event_responsibilities
  for select to authenticated using (public.auth_role() is not null);

drop policy if exists event_resp_assignees_select
  on public.event_responsibility_assignees;
create policy event_resp_assignees_select on public.event_responsibility_assignees
  for select to authenticated using (public.auth_role() is not null);

drop policy if exists event_resp_items_select on public.event_responsibility_items;
create policy event_resp_items_select on public.event_responsibility_items
  for select to authenticated using (public.auth_role() is not null);

drop policy if exists event_resp_items_insert on public.event_responsibility_items;
create policy event_resp_items_insert on public.event_responsibility_items
  for insert to authenticated with check (public.is_job_member(responsibility_id));

drop policy if exists event_resp_items_update on public.event_responsibility_items;
create policy event_resp_items_update on public.event_responsibility_items
  for update to authenticated
  using (public.is_job_member(responsibility_id))
  with check (public.is_job_member(responsibility_id));

drop policy if exists event_resp_items_delete on public.event_responsibility_items;
create policy event_resp_items_delete on public.event_responsibility_items
  for delete to authenticated using (public.is_job_member(responsibility_id));

-- ---------------------------------------------------------------- RPCs

-- أمين الخدمة gives a job to one or more servants.
create or replace function public.assign_responsibility(
  p_event    uuid,
  p_title    text,
  p_note     text,
  p_due      date,
  p_servants uuid[]
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event public.events;
  v_id    uuid;
  v_ids   uuid[];
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin assigns' using errcode = '42501';
  end if;
  select * into v_event from public.events where id = p_event;
  if v_event.id is null then
    raise exception 'النشاط مش موجود.' using errcode = 'P0001';
  end if;
  if p_title is null or btrim(p_title) = '' then
    raise exception 'اكتب اسم المسؤولية.' using errcode = 'P0001';
  end if;

  insert into public.event_responsibilities
    (event_id, title, note, due_date, created_by)
  values (p_event, btrim(p_title), nullif(btrim(coalesce(p_note, '')), ''),
          p_due, auth.uid())
  returning id into v_id;

  select coalesce(array_agg(p.id), '{}') into v_ids
  from public.profiles p
  where p.id = any (coalesce(p_servants, '{}'))
    and p.is_active and not p.is_hidden
    and p.role::text in ('servant', 'general_servant');

  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  select v_id, unnest(v_ids);

  perform public._hub_notify(v_ids, 'resp_assigned', 'مسؤولية جديدة 📋',
    btrim(p_title) || ' — ' || v_event.title
      || coalesce(' (قبل ' || to_char(p_due, 'YYYY-MM-DD') || ')', ''),
    p_event);
  return v_id;
end;
$$;

-- A servant adds a job for themself.
create or replace function public.add_own_responsibility(
  p_event uuid,
  p_title text,
  p_due   date
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event public.events;
  v_id    uuid;
begin
  if public.auth_role() is null then
    raise exception 'not an active account' using errcode = '42501';
  end if;
  select * into v_event from public.events where id = p_event;
  if v_event.id is null then
    raise exception 'النشاط مش موجود.' using errcode = 'P0001';
  end if;
  if p_title is null or btrim(p_title) = '' then
    raise exception 'اكتب اسم المسؤولية.' using errcode = 'P0001';
  end if;

  insert into public.event_responsibilities
    (event_id, title, due_date, self_added, created_by)
  values (p_event, btrim(p_title), p_due, true, auth.uid())
  returning id into v_id;
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  values (v_id, auth.uid());

  perform public._hub_notify_admins_once('resp_self_added', 'مسؤولية أضافها خادم',
    public._hub_actor_name() || ' أضاف لنفسه «' || btrim(p_title) || '» في '
      || v_event.title, p_event);
  return v_id;
end;
$$;

create or replace function public.set_responsibility_state(
  p_id    uuid,
  p_state text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job   public.event_responsibilities;
  v_title text;
begin
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    raise exception 'المسؤولية مش موجودة.' using errcode = 'P0001';
  end if;
  if not public.is_job_member(p_id) then
    raise exception 'not your job' using errcode = '42501';
  end if;

  update public.event_responsibilities
     set state = p_state,
         done_at = case when p_state = 'done' then now() else null end
   where id = p_id;

  select title into v_title from public.events where id = v_job.event_id;
  perform public._hub_notify_admins_once('resp_changed', 'تحديث في مسؤولية',
    public._hub_actor_name() || ' — «' || v_job.title || '»: '
      || public._state_label(p_state) || ' (' || v_title || ')', v_job.event_id);
end;
$$;

create or replace function public.save_responsibility_note(
  p_id   uuid,
  p_note text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job   public.event_responsibilities;
  v_title text;
begin
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    raise exception 'المسؤولية مش موجودة.' using errcode = 'P0001';
  end if;
  if not public.is_job_member(p_id) then
    raise exception 'not your job' using errcode = '42501';
  end if;

  update public.event_responsibilities
     set note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id;

  select title into v_title from public.events where id = v_job.event_id;
  perform public._hub_notify_admins_once('resp_changed', 'تحديث في مسؤولية',
    public._hub_actor_name() || ' حدّث ملاحظات «' || v_job.title || '» ('
      || v_title || ')', v_job.event_id);
end;
$$;

-- p_mode 'transfer': the job moves to p_to (the caller's place, or for the
-- admin every current servant's place). 'helper': p_to joins the others.
create or replace function public.hand_over_responsibility(
  p_id   uuid,
  p_to   uuid,
  p_mode text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job   public.event_responsibilities;
  v_title text;
  v_admin boolean := coalesce(public.is_admin(), false);
begin
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    raise exception 'المسؤولية مش موجودة.' using errcode = 'P0001';
  end if;
  if not public.is_job_member(p_id) then
    raise exception 'not your job' using errcode = '42501';
  end if;
  if p_mode not in ('transfer', 'helper') then
    raise exception 'bad mode' using errcode = 'P0001';
  end if;
  if p_to = auth.uid() then
    raise exception 'مينفعش تسلّمها لنفسك.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.event_responsibility_assignees
              where responsibility_id = p_id and servant_id = p_to) then
    raise exception 'الخادم ده عليه المسؤولية دي أصلاً.' using errcode = 'P0001';
  end if;
  if not exists (
       select 1 from public.profiles p
       where p.id = p_to and p.is_active and not p.is_hidden
         and p.role::text in ('servant', 'general_servant')) then
    raise exception 'الخادم ده مش متاح.' using errcode = 'P0001';
  end if;

  if p_mode = 'transfer' then
    if v_admin then
      delete from public.event_responsibility_assignees where responsibility_id = p_id;
    else
      delete from public.event_responsibility_assignees
       where responsibility_id = p_id and servant_id = auth.uid();
    end if;
  end if;
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  values (p_id, p_to);

  select title into v_title from public.events where id = v_job.event_id;
  perform public._hub_notify(array[p_to], 'resp_handover',
    case p_mode when 'helper' then 'اتضفت مساعد 🤝' else 'اتسلّمت مسؤولية 📋' end,
    '«' || v_job.title || '» — ' || v_title || ' (من ' || public._hub_actor_name() || ')',
    v_job.event_id);
  perform public._hub_notify_admins_once('resp_handover', 'مسؤولية اتسلّمت',
    public._hub_actor_name() || case p_mode when 'helper'
      then ' ضاف مساعد في «' else ' سلّم «' end || v_job.title || '» ('
      || v_title || ')', v_job.event_id);
end;
$$;

create or replace function public.remove_responsibility(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job public.event_responsibilities;
  v_ids uuid[];
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin removes' using errcode = '42501';
  end if;
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    return;
  end if;
  select coalesce(array_agg(servant_id), '{}') into v_ids
    from public.event_responsibility_assignees where responsibility_id = p_id;
  delete from public.event_responsibilities where id = p_id;
  perform public._hub_notify(v_ids, 'resp_changed', 'اتشالت مسؤولية',
    '«' || v_job.title || '» اتشالت من النشاط', v_job.event_id);
end;
$$;

-- What the overview shows: jobs and preps progress, and what waits for me.
-- (The preps part is filled in by 20261218002.)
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
    'my_preps_todo', 0, 'my_preps_returned', 0)
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'assign_responsibility(uuid, text, text, date, uuid[])',
    'add_own_responsibility(uuid, text, date)',
    'set_responsibility_state(uuid, text)',
    'save_responsibility_note(uuid, text)',
    'hand_over_responsibility(uuid, uuid, text)',
    'remove_responsibility(uuid)',
    'event_hub_summary(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
