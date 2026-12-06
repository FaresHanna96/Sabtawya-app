-- The admin changes who is on a job, and moves a prep to another servant.

-- ------------------------------------------------------------------ jobs

-- Sets the servants of a job to exactly [p_servants] (empty leaves it with no
-- one). Those added and those taken off are told.
create or replace function public.set_responsibility_assignees(
  p_id       uuid,
  p_servants uuid[]
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job     public.event_responsibilities;
  v_title   text;
  v_want    uuid[] := coalesce(p_servants, '{}');
  v_had     uuid[];
  v_added   uuid[];
  v_removed uuid[];
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin changes who is on a job' using errcode = '42501';
  end if;
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    raise exception 'المسؤولية مش موجودة.' using errcode = 'P0001';
  end if;
  select coalesce(array_agg(distinct s), '{}') into v_want from unnest(v_want) s;
  if exists (
       select 1 from unnest(v_want) s
       where not exists (
         select 1 from public.profiles p
         where p.id = s and p.is_active and not p.is_hidden
           and p.role::text in ('servant', 'general_servant'))) then
    raise exception 'خادم من اللي اخترتهم مش متاح.' using errcode = 'P0001';
  end if;

  select coalesce(array_agg(servant_id), '{}') into v_had
    from public.event_responsibility_assignees where responsibility_id = p_id;
  select coalesce(array_agg(s), '{}') into v_added
    from unnest(v_want) s where not (s = any (v_had));
  select coalesce(array_agg(s), '{}') into v_removed
    from unnest(v_had) s where not (s = any (v_want));

  delete from public.event_responsibility_assignees
   where responsibility_id = p_id and servant_id = any (v_removed);
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  select p_id, s from unnest(v_added) s;

  select title into v_title from public.events where id = v_job.event_id;
  perform public._hub_notify(v_added, 'resp_handover', 'اتسلّمت مسؤولية 📋',
    '«' || v_job.title || '» — ' || v_title || ' (من ' || public._hub_actor_name() || ')',
    v_job.event_id);
  perform public._hub_notify(v_removed, 'resp_changed', 'اتشالت منك مسؤولية',
    '«' || v_job.title || '» — ' || v_title || ' بقت مع خادم تاني',
    v_job.event_id);
end;
$$;
revoke all on function public.set_responsibility_assignees(uuid, uuid[])
  from public, anon;
grant execute on function public.set_responsibility_assignees(uuid, uuid[])
  to authenticated;

-- ------------------------------------------------------------------ preps

alter table public.event_prep_events
  drop constraint if exists event_prep_events_kind_check;
alter table public.event_prep_events
  add constraint event_prep_events_kind_check
  check (kind in ('assigned', 'submitted', 'comment', 'accepted', 'resent',
                  'reassigned'));

-- Moves a prep that is not started (or came back with a comment) to another
-- servant. Its files and timeline stay; it starts again as asked.
create or replace function public.reassign_event_prep(p_id uuid, p_servant uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep  public.event_preps;
  v_event public.events;
  v_from  text;
  v_to    text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin moves a prep' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null then
    raise exception 'التحضير مش موجود.' using errcode = 'P0001';
  end if;
  if v_prep.status not in ('assigned', 'commented') then
    raise exception 'التحضير ده اتبعت أو اتقبل، مينفعش يتحوّل.' using errcode = 'P0001';
  end if;
  if p_servant = v_prep.servant_id then
    raise exception 'التحضير ده مع الخادم ده أصلاً.' using errcode = 'P0001';
  end if;
  select full_name into v_to from public.profiles p
   where p.id = p_servant and p.is_active and not p.is_hidden
     and p.role::text in ('servant', 'general_servant');
  if not found then
    raise exception 'الخادم ده مش متاح.' using errcode = 'P0001';
  end if;
  if exists (
       select 1 from public.event_preps x
       where x.event_id = v_prep.event_id and x.servant_id = p_servant
         and lower(x.title) = lower(v_prep.title) and x.status <> 'accepted') then
    raise exception 'التحضير ده مطلوب من الخادم ده بالفعل.' using errcode = 'P0001';
  end if;
  select full_name into v_from from public.profiles where id = v_prep.servant_id;
  select * into v_event from public.events where id = v_prep.event_id;

  update public.event_preps
     set servant_id = p_servant, status = 'assigned',
         admin_comment = null, submitted_at = null
   where id = p_id;

  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (p_id, 'reassigned',
          coalesce(v_from, '') || ' ← ' || coalesce(v_to, ''),
          auth.uid(), public._hub_actor_name());

  perform public._hub_notify(array[p_servant], 'prep_assigned',
    'تحضير مطلوب منك: ' || v_prep.title,
    'طُلب منك «' || v_prep.title || '» لـ «' || v_event.title || '»'
      || case when v_prep.due_date is null then ''
              else ' قبل ' || v_prep.due_date::text end,
    v_prep.event_id);
  perform public._hub_notify(array[v_prep.servant_id], 'resp_changed',
    'اتحوّل منك تحضير',
    '«' || v_prep.title || '» لـ «' || v_event.title || '» بقى مع خادم تاني',
    v_prep.event_id);
end;
$$;
revoke all on function public.reassign_event_prep(uuid, uuid) from public, anon;
grant execute on function public.reassign_event_prep(uuid, uuid) to authenticated;
