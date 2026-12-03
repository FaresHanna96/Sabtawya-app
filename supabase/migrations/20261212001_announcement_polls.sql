-- Polls and RSVPs on announcements. أمين الخدمة may add one question to an
-- announcement; each person it reached answers it and may change the answer
-- until it closes. The admin sees who chose what; the others see counts only.

alter table public.announcements
  add column if not exists poll_options   text[],
  add column if not exists poll_multi     boolean not null default false,
  add column if not exists poll_closes_at timestamptz;

alter table public.announcements
  drop constraint if exists announcements_poll_size;
alter table public.announcements
  add constraint announcements_poll_size
  check (poll_options is null or cardinality(poll_options) between 2 and 6);

-- `choices` are positions in poll_options, counted from 0.
create table if not exists public.announcement_answers (
  announcement_id uuid not null
    references public.announcements (id) on delete cascade,
  user_id         uuid not null
    references public.profiles (id) on delete cascade,
  choices         smallint[] not null check (cardinality(choices) > 0),
  answered_at     timestamptz not null default now(),
  primary key (announcement_id, user_id)
);

alter table public.announcement_answers enable row level security;

drop policy if exists announcement_answers_select on public.announcement_answers;
create policy announcement_answers_select on public.announcement_answers
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- Written only through answer_announcement.
revoke all on public.announcement_answers from anon, authenticated;
grant select on public.announcement_answers to authenticated;

-- The 6-argument function goes: keeping both would make an older app's call
-- ambiguous. It resolves to this one by the defaults.
drop function if exists
  public.send_announcement(text, text, text, uuid[], uuid[], boolean);

create or replace function public.send_announcement(
  p_title           text,
  p_body            text,
  p_audience        text,
  p_class_ids       uuid[]      default '{}',
  p_servant_ids     uuid[]      default '{}',
  p_include_general boolean     default false,
  p_poll_options    text[]      default null,
  p_poll_multi      boolean     default false,
  p_poll_closes_at  timestamptz default null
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
  v_options text[];
begin
  if not public.is_admin() then
    raise exception 'only the admin can send announcements' using errcode = '42501';
  end if;

  if p_poll_options is not null then
    select array_agg(btrim(o) order by i) into v_options
    from unnest(p_poll_options) with ordinality as t(o, i)
    where btrim(coalesce(o, '')) <> '';
    if coalesce(cardinality(v_options), 0) not between 2 and 6 then
      raise exception 'السؤال محتاج من اختيارين لستة.' using errcode = 'P0001';
    end if;
    if (select count(distinct o) from unnest(v_options) o)
       <> cardinality(v_options) then
      raise exception 'فيه اختيار متكرر.' using errcode = 'P0001';
    end if;
    if p_poll_closes_at <= now() then
      raise exception 'ميعاد قفل الردود لازم يكون لسه جاي.' using errcode = 'P0001';
    end if;
  end if;

  insert into public.announcements
    (title, body, audience, class_ids, servant_ids, include_general, created_by,
     poll_options, poll_multi, poll_closes_at)
  values (btrim(p_title), btrim(p_body), p_audience,
          coalesce(p_class_ids, '{}'),
          case when p_audience = 'people'
               then coalesce(p_servant_ids, '{}') else '{}'::uuid[] end,
          v_general,
          auth.uid(),
          v_options,
          v_options is not null and coalesce(p_poll_multi, false),
          case when v_options is not null then p_poll_closes_at end)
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

revoke all on function public.send_announcement(
  text, text, text, uuid[], uuid[], boolean, text[], boolean, timestamptz)
  from public, anon;
grant execute on function public.send_announcement(
  text, text, text, uuid[], uuid[], boolean, text[], boolean, timestamptz)
  to authenticated;

-- The question as one person who got it sees it: their own answer and the
-- count of each choice, no names. Null when there is no question or it is not
-- theirs to see.
create or replace function public.announcement_poll(p_id uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'options',   a.poll_options,
    'multi',     a.poll_multi,
    'closes_at', a.poll_closes_at,
    'closed',    coalesce(a.poll_closes_at <= now(), false),
    'mine',      coalesce((
                   select to_jsonb(x.choices) from public.announcement_answers x
                   where x.announcement_id = a.id and x.user_id = auth.uid()),
                   '[]'::jsonb),
    'counts',    (
                   select jsonb_agg((
                            select count(*) from public.announcement_answers x
                            where x.announcement_id = a.id
                              and (i - 1)::smallint = any (x.choices))
                          order by i)
                   from generate_series(1, cardinality(a.poll_options)) i))
  from public.announcements a
  where a.id = p_id
    and a.poll_options is not null
    and (public.is_admin() or exists (
      select 1 from public.notifications n
      where n.kind = 'announcement' and n.ref_id = a.id
        and n.user_id = auth.uid()));
$$;

revoke all on function public.announcement_poll(uuid) from public, anon;
grant execute on function public.announcement_poll(uuid) to authenticated;

create or replace function public.answer_announcement(
  p_id      uuid,
  p_choices smallint[]
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_a       public.announcements;
  v_choices smallint[];
begin
  select * into v_a from public.announcements where id = p_id;
  if v_a.id is null or v_a.poll_options is null
     or not exists (
       select 1 from public.notifications n
       join public.profiles p on p.id = n.user_id and p.is_active
       where n.kind = 'announcement' and n.ref_id = p_id
         and n.user_id = auth.uid()) then
    raise exception 'this question was not sent to you' using errcode = '42501';
  end if;

  if v_a.poll_closes_at <= now() then
    raise exception 'الردود على السؤال ده اتقفلت.' using errcode = 'P0001';
  end if;

  select array_agg(distinct c order by c) into v_choices
  from unnest(p_choices) c;
  if v_choices is null
     or exists (select 1 from unnest(v_choices) c
                where c is null or c < 0 or c >= cardinality(v_a.poll_options))
     or (not v_a.poll_multi and cardinality(v_choices) > 1) then
    raise exception 'الاختيار مش مظبوط.' using errcode = 'P0001';
  end if;

  insert into public.announcement_answers (announcement_id, user_id, choices)
  values (p_id, auth.uid(), v_choices)
  on conflict (announcement_id, user_id)
  do update set choices = excluded.choices, answered_at = now();

  return public.announcement_poll(p_id);
end;
$$;

revoke all on function public.answer_announcement(uuid, smallint[]) from public, anon;
grant execute on function public.answer_announcement(uuid, smallint[]) to authenticated;

-- Admin only: everyone the question reached, with their choices (null = no
-- answer yet). Someone who answered and then cleared their bell still counts.
create or replace function public.announcement_answers_summary(p_id uuid)
returns table (
  user_id   uuid,
  full_name text,
  choices   smallint[]
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.id, p.full_name, x.choices
  from public.profiles p
  left join public.announcement_answers x
    on x.announcement_id = p_id and x.user_id = p.id
  where public.is_admin()
    and (x.user_id is not null or exists (
      select 1 from public.notifications n
      where n.kind = 'announcement' and n.ref_id = p_id and n.user_id = p.id))
  order by p.full_name;
$$;

revoke all on function public.announcement_answers_summary(uuid) from public, anon;
grant execute on function public.announcement_answers_summary(uuid) to authenticated;

-- «فكّرهم»: a bell entry and push to those who have not answered, at most one
-- a day each. Returns how many were reminded now.
create or replace function public.remind_announcement(p_id uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_a    public.announcements;
  v_sent integer;
begin
  if not public.is_admin() then
    raise exception 'only the admin can send reminders' using errcode = '42501';
  end if;

  select * into v_a from public.announcements where id = p_id;
  if v_a.id is null or v_a.poll_options is null
     or v_a.poll_closes_at <= now() then
    raise exception 'الردود على السؤال ده اتقفلت.' using errcode = 'P0001';
  end if;

  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'poll_reminder', v_a.title, 'لسه مستنيين ردك ❤️', p_id
  from public.profiles p
  where p.is_active and not p.is_hidden
    and exists (
      select 1 from public.notifications n
      where n.kind = 'announcement' and n.ref_id = p_id and n.user_id = p.id)
    and not exists (
      select 1 from public.announcement_answers x
      where x.announcement_id = p_id and x.user_id = p.id)
    and not exists (
      select 1 from public.notifications n
      where n.kind = 'poll_reminder' and n.ref_id = p_id and n.user_id = p.id
        and n.created_at > now() - interval '1 day');
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;

revoke all on function public.remind_announcement(uuid) from public, anon;
grant execute on function public.remind_announcement(uuid) to authenticated;

-- Taking an announcement back clears its reminders too.
create or replace function public.announcement_deleted()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.notifications
  where kind in ('announcement', 'poll_reminder') and ref_id = old.id;
  return old;
end;
$$;

-- The admin's list also carries the question and how many answered. The return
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
  include_general boolean,
  poll_options    text[],
  poll_closes_at  timestamptz,
  answered_count  int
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
         a.include_general,
         a.poll_options,
         a.poll_closes_at,
         (select count(*) from public.announcement_answers x
           where x.announcement_id = a.id)::int
  from public.announcements a
  left join public.profiles s on s.id = a.created_by
  where public.is_admin()
  order by a.created_at desc
  limit 200;
$$;

revoke all on function public.announcements_summary() from public, anon;
grant execute on function public.announcements_summary() to authenticated;
