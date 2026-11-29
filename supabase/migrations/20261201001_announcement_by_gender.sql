-- Announcements to «خدام الولاد» / «خدام البنات»: the male or female accounts,
-- by profiles.gender (an account with none saved gets neither). General
-- servants follow the sender's switch instead of their gender: on, all of them
-- get it; off, none of them do.

alter table public.announcements
  add column if not exists include_general boolean not null default false;

alter table public.announcements
  drop constraint if exists announcements_audience_check;
alter table public.announcements
  add constraint announcements_audience_check
  check (audience in
    ('all', 'servants', 'general', 'boys', 'girls', 'classes', 'people'));

-- The 5-argument function goes: keeping both would make an older app's call
-- ambiguous. It resolves to this one by the defaults.
drop function if exists public.send_announcement(text, text, text, uuid[], uuid[]);

create or replace function public.send_announcement(
  p_title           text,
  p_body            text,
  p_audience        text,
  p_class_ids       uuid[]  default '{}',
  p_servant_ids     uuid[]  default '{}',
  p_include_general boolean default false
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_id      uuid;
  v_count   int;
  v_general boolean :=
    p_audience in ('boys', 'girls') and coalesce(p_include_general, false);
begin
  if not public.is_admin() then
    raise exception 'only the admin can send announcements' using errcode = '42501';
  end if;

  insert into public.announcements
    (title, body, audience, class_ids, servant_ids, include_general, created_by)
  values (btrim(p_title), btrim(p_body), p_audience,
          coalesce(p_class_ids, '{}'),
          case when p_audience = 'people'
               then coalesce(p_servant_ids, '{}') else '{}'::uuid[] end,
          v_general,
          auth.uid())
  returning id into v_id;

  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'announcement', btrim(p_title), btrim(p_body), v_id
  from public.profiles p
  where p.is_active
    and not p.is_hidden
    and p.id <> auth.uid()
    and case
          when p_audience = 'all'      then true
          when p_audience = 'servants' then p.role = 'servant'
          when p_audience = 'general'  then p.role = 'general_servant'
          when p_audience in ('boys', 'girls') then
            case
              when p.role = 'general_servant' then v_general
              else coalesce(
                     p.gender::text =
                       case p_audience when 'boys' then 'boy' else 'girl' end,
                     false)
            end
          when p_audience = 'classes'  then exists (
                 select 1 from public.class_servants cs
                 where cs.servant_id = p.id
                   and cs.class_id = any (p_class_ids))
          when p_audience = 'people'   then p.id = any (p_servant_ids)
          else false
        end;
  get diagnostics v_count = row_count;

  if v_count = 0 then
    raise exception 'مفيش حد هيوصله الإعلان ده (مفيش خدام في الاختيار ده). اختار جمهور تاني.'
      using errcode = 'P0001';
  end if;

  return jsonb_build_object('id', v_id, 'recipients', v_count);
end;
$$;

revoke all on function public.send_announcement(text, text, text, uuid[], uuid[], boolean) from public, anon;
grant execute on function public.send_announcement(text, text, text, uuid[], uuid[], boolean) to authenticated;

-- The admin's list also says whether general servants were added. The return
-- type changes, so the function is dropped and made again.
drop function if exists public.announcements_summary();

create function public.announcements_summary()
returns table (
  id              uuid,
  title           text,
  body            text,
  audience        text,
  class_names     text[],
  sender_name     text,
  created_at      timestamptz,
  recipients      int,
  read_count      int,
  servant_names   text[],
  include_general boolean
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select a.id, a.title, a.body, a.audience,
         coalesce(array(
           select c.name from public.classes c
           where c.id = any (a.class_ids)
           order by c.sort_order, c.name), '{}'::text[]),
         s.full_name,
         a.created_at,
         (select count(*) from public.notifications n
           where n.kind = 'announcement' and n.ref_id = a.id)::int,
         (select count(*) from public.notifications n
           where n.kind = 'announcement' and n.ref_id = a.id
             and n.read_at is not null)::int,
         coalesce(array(
           select p.full_name from public.profiles p
           where p.id = any (a.servant_ids)
           order by p.full_name), '{}'::text[]),
         a.include_general
  from public.announcements a
  left join public.profiles s on s.id = a.created_by
  where public.is_admin()
  order by a.created_at desc
  limit 200;
$$;

revoke all on function public.announcements_summary() from public, anon;
grant execute on function public.announcements_summary() to authenticated;
