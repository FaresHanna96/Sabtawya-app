-- «وسائل الإيضاح» of an event prep: PDFs, pictures and links, of two kinds.
--   * from_manager: what أمين الخدمة or the activity's leader attaches to the
--     request (a reference, a picture, a video link). They add and remove them
--     at any time.
--   * not from_manager: the servant's own aids, kept apart from the prep's
--     files. They add and remove them while the prep is theirs to work on.
-- Everyone who sees the prep sees its aids. Files live with the prep's files,
-- at <prep_id>/<file> in servant-submissions.

create table if not exists public.event_prep_aids (
  id           uuid        primary key default gen_random_uuid(),
  prep_id      uuid        not null references public.event_preps (id) on delete cascade,
  from_manager boolean     not null,
  kind         text        not null check (kind in ('file', 'link')),
  title        text        not null check (length(btrim(title)) between 1 and 120),
  url          text,
  storage_path text,
  mime         text,
  created_by   uuid        references public.profiles (id) on delete set null default auth.uid(),
  created_at   timestamptz not null default now(),
  constraint event_prep_aids_one_source check (
    (kind = 'link' and url is not null and storage_path is null)
    or (kind = 'file' and storage_path is not null and url is null)
  ),
  constraint event_prep_aids_web_link check (url is null or url ~* '^https?://')
);
create index if not exists event_prep_aids_prep_idx
  on public.event_prep_aids (prep_id, created_at);

alter table public.event_prep_aids enable row level security;
revoke all on public.event_prep_aids from anon, authenticated;
grant select, insert, delete on public.event_prep_aids to authenticated;

drop policy if exists event_prep_aids_select on public.event_prep_aids;
create policy event_prep_aids_select on public.event_prep_aids
for select to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and (public.is_prep_servant(p.id) or public.can_review_event(p.event_id))));

drop policy if exists event_prep_aids_insert on public.event_prep_aids;
create policy event_prep_aids_insert on public.event_prep_aids
for insert to authenticated
with check (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and case when from_manager
             then public.can_manage_event(p.event_id)
             else public.is_prep_servant(p.id)
                  and p.status in ('assigned', 'commented') end));

drop policy if exists event_prep_aids_delete on public.event_prep_aids;
create policy event_prep_aids_delete on public.event_prep_aids
for delete to authenticated
using (exists (
  select 1 from public.event_preps p
  where p.id = prep_id
    and case when from_manager
             then public.can_manage_event(p.event_id)
             else public.is_prep_servant(p.id)
                  and p.status in ('assigned', 'commented') end));

-- Storage: the prep's servants already write at <prep_id>/ (eps_insert) and
-- admins anywhere in the bucket; the activity's leader now may too, for the
-- aids they attach.
drop policy if exists eps_manager_insert on storage.objects;
create policy eps_manager_insert on storage.objects
for insert to authenticated
with check (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id::text = split_part(name, '/', 1)
      and public.can_manage_event(p.event_id)));

drop policy if exists eps_manager_delete on storage.objects;
create policy eps_manager_delete on storage.objects
for delete to authenticated
using (
  bucket_id = 'servant-submissions'
  and exists (
    select 1 from public.event_preps p
    where p.id::text = split_part(name, '/', 1)
      and public.can_manage_event(p.event_id)));

-- The activity's preps, now with their aids.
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
          from public.event_prep_photos f where f.prep_id = p.id), '[]'::jsonb),
        'aids', coalesce((
          select jsonb_agg(jsonb_build_object(
            'id', a.id, 'prep_id', a.prep_id, 'from_manager', a.from_manager,
            'kind', a.kind, 'title', a.title, 'url', a.url,
            'storage_path', a.storage_path, 'mime', a.mime)
            order by a.created_at)
          from public.event_prep_aids a where a.prep_id = p.id), '[]'::jsonb)
      ) as row
    from public.event_preps p
    where p.event_id = p_event
      and public.auth_role() is not null
      and (public.is_prep_servant(p.id) or public.can_review_event(p_event))
  ) t;
$$;
