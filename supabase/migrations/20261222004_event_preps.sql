-- Event hub, part 4: preps — the SPIRITUAL preparations of an activity (the
-- trip's word, a reflection, a saint's story, hymns), like lesson preps and
-- separate from the logistics jobs. أمين الخدمة gives a topic to a servant;
-- the servant uploads photos / a PDF; أمين الخدمة or the event's leader sends
-- it back with a comment or accepts it. Every step tells the right people.

create table if not exists public.event_preps (
  id           uuid        primary key default gen_random_uuid(),
  event_id     uuid        not null references public.events (id) on delete cascade,
  servant_id   uuid        not null references public.profiles (id) on delete cascade,
  assigned_by  uuid        references public.profiles (id) on delete set null,
  title        text        not null check (length(btrim(title)) > 0),
  brief        text,
  due_date     date,
  status       text        not null default 'assigned'
               check (status in ('assigned', 'pending', 'commented', 'accepted')),
  admin_comment text,
  reviewed_by  uuid        references public.profiles (id) on delete set null,
  reviewed_at  timestamptz,
  submitted_at timestamptz,
  created_at   timestamptz not null default now()
);
create index if not exists event_preps_event_idx on public.event_preps (event_id);
create index if not exists event_preps_servant_idx on public.event_preps (servant_id);

create table if not exists public.event_prep_photos (
  id           uuid        primary key default gen_random_uuid(),
  prep_id      uuid        not null references public.event_preps (id) on delete cascade,
  storage_path text        not null,
  created_at   timestamptz not null default now()
);
create index if not exists event_prep_photos_prep_idx
  on public.event_prep_photos (prep_id);

create table if not exists public.event_prep_events (
  id          uuid        primary key default gen_random_uuid(),
  prep_id     uuid        not null references public.event_preps (id) on delete cascade,
  kind        text        not null
              check (kind in ('assigned', 'submitted', 'comment', 'accepted', 'resent')),
  body        text,
  author_id   uuid        references public.profiles (id) on delete set null,
  author_name text,
  created_at  timestamptz not null default clock_timestamp()
);
create index if not exists event_prep_events_prep_idx
  on public.event_prep_events (prep_id, created_at);

-- ---------------------------------------------------------------- RLS

alter table public.event_preps        enable row level security;
alter table public.event_prep_photos  enable row level security;
alter table public.event_prep_events  enable row level security;

revoke all on public.event_preps, public.event_prep_photos,
              public.event_prep_events from anon, authenticated;
grant select on public.event_preps, public.event_prep_photos,
                public.event_prep_events to authenticated;
grant insert, delete on public.event_prep_photos to authenticated;

drop policy if exists event_preps_select on public.event_preps;
create policy event_preps_select on public.event_preps
for select to authenticated
using (servant_id = auth.uid() or public.can_review_event(event_id));

drop policy if exists event_prep_events_select on public.event_prep_events;
create policy event_prep_events_select on public.event_prep_events
for select to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and (p.servant_id = auth.uid() or public.can_review_event(p.event_id))));

drop policy if exists event_prep_photos_select on public.event_prep_photos;
create policy event_prep_photos_select on public.event_prep_photos
for select to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and (p.servant_id = auth.uid() or public.can_review_event(p.event_id))));

-- The owner changes photos only while the prep is theirs to work on.
drop policy if exists event_prep_photos_insert on public.event_prep_photos;
create policy event_prep_photos_insert on public.event_prep_photos
for insert to authenticated
with check (exists (
  select 1 from public.event_preps p
  where p.id = prep_id and p.servant_id = auth.uid()
    and p.status in ('assigned', 'commented')));

drop policy if exists event_prep_photos_delete on public.event_prep_photos;
create policy event_prep_photos_delete on public.event_prep_photos
for delete to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id and p.servant_id = auth.uid()
    and p.status in ('assigned', 'commented')));

-- Storage: files live at <event_prep_id>/<file> in servant-submissions (admins
-- are already covered by the ss_* policies).
drop policy if exists eps_select on storage.objects;
create policy eps_select on storage.objects
for select to authenticated
using (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id = (split_part(name, '/', 1))::uuid
      and (p.servant_id = auth.uid() or public.can_review_event(p.event_id))));

drop policy if exists eps_insert on storage.objects;
create policy eps_insert on storage.objects
for insert to authenticated
with check (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id = (split_part(name, '/', 1))::uuid
      and p.servant_id = auth.uid()
      and p.status in ('assigned', 'commented')));

drop policy if exists eps_delete on storage.objects;
create policy eps_delete on storage.objects
for delete to authenticated
using (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id = (split_part(name, '/', 1))::uuid
      and p.servant_id = auth.uid()
      and p.status in ('assigned', 'commented')));

-- ---------------------------------------------------------------- RPCs

create or replace function public.assign_event_prep(
  p_event uuid, p_servant uuid, p_title text, p_brief text, p_due date
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event public.events;
  v_id    uuid;
  v_title text := btrim(coalesce(p_title, ''));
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
  if not exists (
       select 1 from public.profiles p
       where p.id = p_servant and p.is_active and not p.is_hidden
         and p.role::text in ('servant', 'general_servant')) then
    raise exception 'الخادم ده مش متاح.' using errcode = 'P0001';
  end if;
  if exists (
       select 1 from public.event_preps x
       where x.event_id = p_event and x.servant_id = p_servant
         and lower(x.title) = lower(v_title) and x.status <> 'accepted') then
    raise exception 'التحضير ده مطلوب من الخادم ده بالفعل.' using errcode = 'P0001';
  end if;

  insert into public.event_preps
    (event_id, servant_id, assigned_by, title, brief, due_date)
  values (p_event, p_servant, auth.uid(), v_title,
          nullif(btrim(coalesce(p_brief, '')), ''), p_due)
  returning id into v_id;

  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (v_id, 'assigned', nullif(btrim(coalesce(p_brief, '')), ''),
          auth.uid(), public._hub_actor_name());

  perform public._hub_notify(array[p_servant], 'prep_assigned',
    'تحضير مطلوب منك: ' || v_title,
    'طُلب منك «' || v_title || '» لـ «' || v_event.title || '»'
      || case when p_due is null then '' else ' قبل ' || p_due::text end,
    p_event);
  return v_id;
end;
$$;

create or replace function public.cancel_event_prep(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep public.event_preps;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin cancels a prep' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null then
    return;
  end if;
  if v_prep.status <> 'assigned' then
    raise exception 'الخادم بدأ في التحضير ده، مينفعش يتلغي.' using errcode = 'P0001';
  end if;
  delete from public.event_preps where id = p_id;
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
begin
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or v_prep.servant_id is distinct from auth.uid() then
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
  perform public.notify_admins('event_prep_submitted',
    'تحضير جديد للمراجعة',
    v_name || ' بعت «' || v_prep.title || '» لـ «' || v_event.title || '»',
    v_prep.event_id);
  perform public._hub_notify(
    array(select e.leader_id from public.events e
           where e.id = v_prep.event_id and e.leader_id is not null),
    'event_prep_submitted', 'تحضير جديد للمراجعة',
    v_name || ' بعت «' || v_prep.title || '» لـ «' || v_event.title || '»',
    v_prep.event_id);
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
  -- Nobody accepts their own prep (a leader may also be asked for one).
  if v_prep.servant_id = auth.uid() then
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
  perform public._hub_notify(array[v_prep.servant_id], 'event_prep_reviewed',
    case when p_status = 'accepted' then 'اتقبل تحضيرك ✅' else 'تعليق على تحضيرك' end,
    '«' || v_prep.title || '» لـ «' || v_event.title || '»'
      || case when v_comment is null then '' else ': ' || v_comment end,
    v_prep.event_id);
end;
$$;

-- The activity's preps with who they are from and their files. A reviewer
-- sees all; a servant only their own (servants cannot read other profiles).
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
        'id', p.id, 'event_id', p.event_id, 'servant_id', p.servant_id,
        'servant_name', coalesce(s.full_name, ''),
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
    left join public.profiles s on s.id = p.servant_id
    where p.event_id = p_event
      and public.auth_role() is not null
      and (p.servant_id = auth.uid() or public.can_review_event(p_event))
  ) t;
$$;

-- The overview's numbers, now with preps.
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
                        where x.event_id = p_event and x.servant_id = auth.uid()
                          and x.status = 'assigned'),
    'my_preps_returned', (select count(*) from public.event_preps x
                        where x.event_id = p_event and x.servant_id = auth.uid()
                          and x.status = 'commented'),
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
    'assign_event_prep(uuid, uuid, text, text, date)', 'cancel_event_prep(uuid)',
    'submit_event_prep(uuid)', 'review_event_prep(uuid, text, text)',
    'event_prep_list(uuid)', 'event_hub_summary(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
