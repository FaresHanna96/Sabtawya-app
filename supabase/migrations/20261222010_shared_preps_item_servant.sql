-- Event hub: a prep may be asked of several servants at once (one shared prep:
-- any of them adds files and sends it, it is reviewed once, and every one of
-- them hears the review), and a line of a job's checklist may be given to a
-- servant (anyone: one not on the job yet joins it to see and tick the line).

-- ================================================================ preps

create table if not exists public.event_prep_servants (
  prep_id    uuid not null references public.event_preps (id) on delete cascade,
  servant_id uuid not null references public.profiles (id) on delete cascade,
  primary key (prep_id, servant_id)
);
create index if not exists event_prep_servants_servant_idx
  on public.event_prep_servants (servant_id);

-- Safe to run again: the old column is read only while it is still there.
do $$
begin
  if exists (select 1 from information_schema.columns
             where table_schema = 'public' and table_name = 'event_preps'
               and column_name = 'servant_id') then
    insert into public.event_prep_servants (prep_id, servant_id)
    select id, servant_id from public.event_preps where servant_id is not null
    on conflict do nothing;
  end if;
end $$;

-- Whether the caller is one of the servants a prep is asked of.
create or replace function public.is_prep_servant(p_prep uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.event_prep_servants s
    where s.prep_id = p_prep and s.servant_id = auth.uid());
$$;
revoke all on function public.is_prep_servant(uuid) from public, anon;
grant execute on function public.is_prep_servant(uuid) to authenticated;

-- The servants of a prep, as an array (for _hub_notify).
create or replace function public._prep_servants(p_prep uuid)
returns uuid[]
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(array_agg(servant_id), '{}')
  from public.event_prep_servants where prep_id = p_prep;
$$;
revoke all on function public._prep_servants(uuid) from public, anon, authenticated;

alter table public.event_prep_servants enable row level security;
revoke all on public.event_prep_servants from anon, authenticated;
grant select on public.event_prep_servants to authenticated;

drop policy if exists event_prep_servants_select on public.event_prep_servants;
create policy event_prep_servants_select on public.event_prep_servants
for select to authenticated
using (public.is_prep_servant(prep_id) or exists (
  select 1 from public.event_preps p
  where p.id = prep_id and public.can_review_event(p.event_id)));

-- Policies that named the one servant now ask «is the caller on it?».
drop policy if exists event_preps_select on public.event_preps;
create policy event_preps_select on public.event_preps
for select to authenticated
using (public.is_prep_servant(id) or public.can_review_event(event_id));

drop policy if exists event_prep_events_select on public.event_prep_events;
create policy event_prep_events_select on public.event_prep_events
for select to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and (public.is_prep_servant(p.id) or public.can_review_event(p.event_id))));

drop policy if exists event_prep_photos_select on public.event_prep_photos;
create policy event_prep_photos_select on public.event_prep_photos
for select to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and (public.is_prep_servant(p.id) or public.can_review_event(p.event_id))));

drop policy if exists event_prep_photos_insert on public.event_prep_photos;
create policy event_prep_photos_insert on public.event_prep_photos
for insert to authenticated
with check (exists (
  select 1 from public.event_preps p
  where p.id = prep_id and public.is_prep_servant(p.id)
    and p.status in ('assigned', 'commented')));

drop policy if exists event_prep_photos_delete on public.event_prep_photos;
create policy event_prep_photos_delete on public.event_prep_photos
for delete to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id and public.is_prep_servant(p.id)
    and p.status in ('assigned', 'commented')));

drop policy if exists eps_select on storage.objects;
create policy eps_select on storage.objects
for select to authenticated
using (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id = (split_part(name, '/', 1))::uuid
      and (public.is_prep_servant(p.id) or public.can_review_event(p.event_id))));

drop policy if exists eps_insert on storage.objects;
create policy eps_insert on storage.objects
for insert to authenticated
with check (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id = (split_part(name, '/', 1))::uuid
      and public.is_prep_servant(p.id)
      and p.status in ('assigned', 'commented')));

drop policy if exists eps_delete on storage.objects;
create policy eps_delete on storage.objects
for delete to authenticated
using (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id = (split_part(name, '/', 1))::uuid
      and public.is_prep_servant(p.id)
      and p.status in ('assigned', 'commented')));

-- The old one-servant column and functions go.
drop function if exists public.assign_event_prep(uuid, uuid, text, text, date);
drop function if exists public.reassign_event_prep(uuid, uuid);
alter table public.event_preps drop column if exists servant_id;

-- Checks a list of servants: at least one, each active. Returns it without
-- repeats.
create or replace function public._valid_prep_servants(p_servants uuid[])
returns uuid[]
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v uuid[];
begin
  select coalesce(array_agg(distinct s), '{}') into v
  from unnest(coalesce(p_servants, '{}')) s where s is not null;
  if cardinality(v) = 0 then
    raise exception 'اختار خادم واحد على الأقل.' using errcode = 'P0001';
  end if;
  if exists (
       select 1 from unnest(v) s
       where not exists (
         select 1 from public.profiles p
         where p.id = s and p.is_active and not p.is_hidden
           and p.role::text in ('servant', 'general_servant'))) then
    raise exception 'خادم من اللي اخترتهم مش متاح.' using errcode = 'P0001';
  end if;
  return v;
end;
$$;
revoke all on function public._valid_prep_servants(uuid[]) from public, anon, authenticated;

create or replace function public.assign_event_prep(
  p_event uuid, p_servants uuid[], p_title text, p_brief text, p_due date
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event    public.events;
  v_id       uuid;
  v_title    text := btrim(coalesce(p_title, ''));
  v_servants uuid[];
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin assigns a prep' using errcode = '42501';
  end if;
  select * into v_event from public.events where id = p_event;
  if v_event.id is null then
    raise exception 'النشاط مش موجود.' using errcode = 'P0001';
  end if;
  if v_title = '' then
    raise exception 'اكتب موضوع التحضير.' using errcode = 'P0001';
  end if;
  v_servants := public._valid_prep_servants(p_servants);
  if exists (
       select 1 from public.event_preps x
       join public.event_prep_servants s on s.prep_id = x.id
       where x.event_id = p_event and s.servant_id = any (v_servants)
         and lower(x.title) = lower(v_title) and x.status <> 'accepted') then
    raise exception 'التحضير ده مطلوب من خادم من دول بالفعل.' using errcode = 'P0001';
  end if;

  insert into public.event_preps (event_id, assigned_by, title, brief, due_date)
  values (p_event, auth.uid(), v_title,
          nullif(btrim(coalesce(p_brief, '')), ''), p_due)
  returning id into v_id;
  insert into public.event_prep_servants (prep_id, servant_id)
  select v_id, s from unnest(v_servants) s;

  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (v_id, 'assigned', nullif(btrim(coalesce(p_brief, '')), ''),
          auth.uid(), public._hub_actor_name());

  perform public._hub_notify(v_servants, 'prep_assigned',
    'تحضير مطلوب منك: ' || v_title,
    'طُلب منك «' || v_title || '» لـ «' || v_event.title || '»'
      || case when cardinality(v_servants) > 1
              then ' (مع ' || (cardinality(v_servants) - 1) || ' كمان)' else '' end
      || case when p_due is null then '' else ' قبل ' || p_due::text end,
    p_event);
  return v_id;
end;
$$;

-- Sets the servants of a prep not sent yet (or sent back) to exactly
-- [p_servants]. Its files and timeline stay; those added and removed are told.
-- With none of the old servants left it starts again as asked.
create or replace function public.set_event_prep_servants(
  p_id uuid, p_servants uuid[]
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep    public.event_preps;
  v_event   public.events;
  v_want    uuid[];
  v_had     uuid[];
  v_added   uuid[];
  v_removed uuid[];
  v_from    text;
  v_to      text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin moves a prep' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null then
    raise exception 'التحضير مش موجود.' using errcode = 'P0001';
  end if;
  if v_prep.status not in ('assigned', 'commented') then
    raise exception 'التحضير ده اتبعت أو اتقبل، مينفعش يتغيّر.' using errcode = 'P0001';
  end if;
  v_want := public._valid_prep_servants(p_servants);
  v_had := public._prep_servants(p_id);
  select coalesce(array_agg(s), '{}') into v_added
    from unnest(v_want) s where not (s = any (v_had));
  select coalesce(array_agg(s), '{}') into v_removed
    from unnest(v_had) s where not (s = any (v_want));
  if cardinality(v_added) = 0 and cardinality(v_removed) = 0 then
    return;
  end if;
  if exists (
       select 1 from public.event_preps x
       join public.event_prep_servants s on s.prep_id = x.id
       where x.event_id = v_prep.event_id and x.id <> p_id
         and s.servant_id = any (v_added)
         and lower(x.title) = lower(v_prep.title) and x.status <> 'accepted') then
    raise exception 'التحضير ده مطلوب من خادم من دول بالفعل.' using errcode = 'P0001';
  end if;

  select string_agg(full_name, '، ' order by full_name) into v_from
    from public.profiles where id = any (v_had);
  select string_agg(full_name, '، ' order by full_name) into v_to
    from public.profiles where id = any (v_want);

  delete from public.event_prep_servants
   where prep_id = p_id and servant_id = any (v_removed);
  insert into public.event_prep_servants (prep_id, servant_id)
  select p_id, s from unnest(v_added) s;
  -- All new hands: it starts again as asked (a helper added does not).
  if not (v_had && v_want) then
    update public.event_preps
       set status = 'assigned', admin_comment = null, submitted_at = null
     where id = p_id;
  end if;

  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (p_id, 'reassigned', coalesce(v_from, '') || ' ← ' || coalesce(v_to, ''),
          auth.uid(), public._hub_actor_name());

  select * into v_event from public.events where id = v_prep.event_id;
  perform public._hub_notify(v_added, 'prep_assigned',
    'تحضير مطلوب منك: ' || v_prep.title,
    'طُلب منك «' || v_prep.title || '» لـ «' || v_event.title || '»'
      || case when v_prep.due_date is null then ''
              else ' قبل ' || v_prep.due_date::text end,
    v_prep.event_id);
  perform public._hub_notify(v_removed, 'resp_changed', 'اتشال منك تحضير',
    '«' || v_prep.title || '» لـ «' || v_event.title || '» بقى مع خادم تاني',
    v_prep.event_id);
end;
$$;

create or replace function public.submit_event_prep(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep  public.event_preps;
  v_event public.events;
  v_name  text := public._hub_actor_name();
  v_body  text;
begin
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or not public.is_prep_servant(p_id) then
    raise exception 'not your prep' using errcode = '42501';
  end if;
  if v_prep.status not in ('assigned', 'commented') then
    raise exception 'التحضير ده اتبعت بالفعل.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.event_prep_photos where prep_id = p_id) then
    raise exception 'ضيف صورة أو ملف قبل الإرسال.' using errcode = 'P0001';
  end if;

  update public.event_preps
     set status = 'pending', submitted_at = now()
   where id = p_id;
  insert into public.event_prep_events (prep_id, kind, author_id, author_name)
  values (p_id,
          case when v_prep.status = 'commented' then 'resent' else 'submitted' end,
          auth.uid(), v_name);

  select * into v_event from public.events where id = v_prep.event_id;
  v_body := v_name || ' بعت «' || v_prep.title || '» لـ «' || v_event.title || '»';
  perform public.notify_admins('event_prep_submitted', 'تحضير جديد للمراجعة',
    v_body, v_prep.event_id);
  perform public._hub_notify(
    array(select e.leader_id from public.events e
           where e.id = v_prep.event_id and e.leader_id is not null
             and not (e.leader_id = any (public._prep_servants(p_id)))),
    'event_prep_submitted', 'تحضير جديد للمراجعة', v_body, v_prep.event_id);
  -- The others on it know it went.
  perform public._hub_notify(
    array(select s from unnest(public._prep_servants(p_id)) s
           where s is distinct from auth.uid()),
    'event_prep_submitted', 'اتبعت التحضير', v_body, v_prep.event_id);
end;
$$;

create or replace function public.review_event_prep(
  p_id uuid, p_status text, p_comment text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep    public.event_preps;
  v_event   public.events;
  v_comment text := nullif(btrim(coalesce(p_comment, '')), '');
begin
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or not public.can_review_event(v_prep.event_id) then
    raise exception 'only a reviewer reviews a prep' using errcode = '42501';
  end if;
  -- Nobody accepts a prep they are on (a leader may also be asked for one).
  if public.is_prep_servant(p_id) then
    raise exception 'you cannot review your own prep' using errcode = '42501';
  end if;
  if p_status not in ('commented', 'accepted') then
    raise exception 'invalid status' using errcode = 'P0001';
  end if;
  if v_prep.status <> 'pending' then
    raise exception 'التحضير ده اتراجع أو اتبعت تاني، حدّث الصفحة' using errcode = 'P0001';
  end if;
  if p_status = 'commented' and v_comment is null then
    raise exception 'اكتب التعليق قبل الإرجاع.' using errcode = 'P0001';
  end if;

  update public.event_preps
     set status = p_status, admin_comment = v_comment,
         reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_id;
  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (p_id, case when p_status = 'accepted' then 'accepted' else 'comment' end,
          v_comment, auth.uid(), public._hub_actor_name());

  select * into v_event from public.events where id = v_prep.event_id;
  perform public._hub_notify(public._prep_servants(p_id), 'event_prep_reviewed',
    case when p_status = 'accepted' then 'اتقبل تحضيرك ✅' else 'تعليق على تحضيرك' end,
    '«' || v_prep.title || '» لـ «' || v_event.title || '»'
      || case when v_comment is null then '' else ': ' || v_comment end,
    v_prep.event_id);
end;
$$;

-- A reminder from أمين الخدمة for a prep nobody has started; at most one every
-- 6 hours per prep.
create or replace function public.nudge_event_prep(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep     public.event_preps;
  v_event    public.events;
  v_body     text;
  v_servants uuid[];
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin nudges' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or v_prep.status <> 'assigned' then
    raise exception 'الخادم بدأ في التحضير ده بالفعل.' using errcode = 'P0001';
  end if;
  select * into v_event from public.events where id = v_prep.event_id;
  v_servants := public._prep_servants(p_id);
  v_body := 'أمين الخدمة بيفكّرك بتحضير «' || v_prep.title || '» لـ «'
            || v_event.title || '»';
  if exists (
       select 1 from public.notifications n
       where n.kind = 'event_prep_nudge' and n.user_id = any (v_servants)
         and n.ref_id = v_prep.event_id and n.body = v_body
         and n.created_at > now() - interval '6 hours') then
    raise exception 'اتبعتله تذكير من شوية، استنى شوية.' using errcode = 'P0001';
  end if;
  perform public._hub_notify(v_servants, 'event_prep_nudge',
    'تذكير بتحضير', v_body, v_prep.event_id);
end;
$$;

-- The activity's preps with who they are from and their files. A reviewer
-- sees all; a servant only those they are on.
create or replace function public.event_prep_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(row order by ord), '[]'::jsonb)
  from (
    select
      case p.status when 'pending' then 0 when 'assigned' then 1
                    when 'commented' then 2 else 3 end as ord,
      jsonb_build_object(
        'id', p.id, 'event_id', p.event_id,
        'servants', coalesce((
          select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.full_name)
                           order by s.full_name)
          from public.event_prep_servants ps
          join public.profiles s on s.id = ps.servant_id
          where ps.prep_id = p.id), '[]'::jsonb),
        'title', p.title, 'brief', p.brief, 'due_date', p.due_date,
        'status', p.status, 'admin_comment', p.admin_comment,
        'submitted_at', p.submitted_at,
        'photos', coalesce((
          select jsonb_agg(jsonb_build_object(
            'id', f.id, 'prep_id', f.prep_id,
            'storage_path', f.storage_path, 'created_at', f.created_at)
            order by f.created_at)
          from public.event_prep_photos f where f.prep_id = p.id), '[]'::jsonb)
      ) as row
    from public.event_preps p
    where p.event_id = p_event
      and public.auth_role() is not null
      and (public.is_prep_servant(p.id) or public.can_review_event(p_event))
  ) t;
$$;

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
    'i_lead',      public.is_event_leader(p_event))
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;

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
                             and x.status = 'commented'))), '{}'::jsonb)
  from public.events e
  where public.auth_role() is not null
    and e.event_date >= current_date - 30;
$$;

-- The day before: as in 20261222006, with every servant of a prep told.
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
    join public.events e on e.id = j.event_id and e.event_date >= v_today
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
    join public.events e on e.id = x.event_id and e.event_date >= v_today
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
    where e.payment_deadline = v_tomorrow and e.event_date >= v_today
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

  return v_sent;
end;
$$;
revoke all on function public.notify_event_due(boolean, date)
  from public, anon, authenticated;

-- ================================================================ checklist

alter table public.event_responsibility_items
  add column if not exists servant_id uuid
    references public.profiles (id) on delete set null;
create index if not exists event_resp_items_servant_idx
  on public.event_responsibility_items (servant_id);

-- A job's servant (or the admin) gives a line to a servant, or takes it back
-- (null). One not on the job yet joins it, so they see and tick the line.
create or replace function public.set_job_item_servant(p_item uuid, p_servant uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_item public.event_responsibility_items;
  v_job  public.event_responsibilities;
  v_event text;
begin
  select * into v_item from public.event_responsibility_items where id = p_item;
  if v_item.id is null then
    raise exception 'البند مش موجود.' using errcode = 'P0001';
  end if;
  if not public.is_job_member(v_item.responsibility_id) then
    raise exception 'only the job''s servants give out its lines' using errcode = '42501';
  end if;
  if p_servant is not distinct from v_item.servant_id then
    return;
  end if;
  if p_servant is not null and not exists (
       select 1 from public.profiles p
       where p.id = p_servant and p.is_active and not p.is_hidden
         and p.role::text in ('servant', 'general_servant')) then
    raise exception 'الخادم ده مش متاح.' using errcode = 'P0001';
  end if;

  update public.event_responsibility_items set servant_id = p_servant
   where id = p_item;
  if p_servant is null then
    return;
  end if;

  select * into v_job from public.event_responsibilities
   where id = v_item.responsibility_id;
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  values (v_job.id, p_servant)
  on conflict do nothing;

  if p_servant is distinct from auth.uid() then
    select title into v_event from public.events where id = v_job.event_id;
    perform public._hub_notify(array[p_servant], 'resp_handover', 'بند ليك 📋',
      '«' || v_item.text || '» في «' || v_job.title || '» — ' || v_event
        || ' (من ' || public._hub_actor_name() || ')',
      v_job.event_id);
  end if;
end;
$$;
revoke all on function public.set_job_item_servant(uuid, uuid) from public, anon;
grant execute on function public.set_job_item_servant(uuid, uuid) to authenticated;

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
    order by r.due_date nulls last, r.created_at), '[]'::jsonb)
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'assign_event_prep(uuid, uuid[], text, text, date)',
    'set_event_prep_servants(uuid, uuid[])',
    'submit_event_prep(uuid)', 'review_event_prep(uuid, text, text)',
    'nudge_event_prep(uuid)', 'event_prep_list(uuid)',
    'event_hub_summary(uuid)', 'event_hub_summaries()',
    'event_job_list(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
