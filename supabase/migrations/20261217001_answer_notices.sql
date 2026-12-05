-- Whoever asks hears the answers. A servant answering the question of an
-- announcement tells the person who sent it; a servant answering «مين جاي؟» on
-- an event tells everyone who asked it there («اسأل الخدام»). Each notice
-- opens the announcement or the event.
--
-- So the asker is not flooded, answers are grouped: while the asker has not
-- opened their notice about that question, each new answer rewrites it (the
-- count so far and the latest answer) and moves it to the top of the bell,
-- without another push. Once it is read, the next answer starts a new notice,
-- which is pushed. A changed answer counts as an answer; tapping the same
-- choice again does not. Nobody hears about their own answer.
--
-- The admin's list of announcements also carries the count of each choice.

-- When each grouped notice started counting. It goes with its notice.
create table if not exists public.answer_notices (
  notification_id uuid primary key
    references public.notifications (id) on delete cascade,
  since           timestamptz not null default now()
);

alter table public.answer_notices enable row level security;
revoke all on public.answer_notices from anon, authenticated;

-- Who asked «مين جاي؟» on an event, and when they last did.
create table if not exists public.event_rsvp_askers (
  event_id uuid not null references public.events (id) on delete cascade,
  user_id  uuid not null references public.profiles (id) on delete cascade,
  asked_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

alter table public.event_rsvp_askers enable row level security;
revoke all on public.event_rsvp_askers from anon, authenticated;

-- "ردّين" / "3 ردود" / "11 رد".
create or replace function public.answers_phrase(p_count int)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select case
           when p_count = 2 then 'ردّين'
           when p_count between 3 and 10 then p_count || ' ردود'
           else p_count || ' رد'
         end;
$$;

revoke all on function public.answers_phrase(int) from public, anon, authenticated;

-- The asker's unread notice of [p_kind] about [p_ref] and when it started
-- counting; nulls when there is none.
create or replace function public.open_answer_notice(
  p_user uuid, p_kind text, p_ref uuid,
  out notice_id uuid, out since timestamptz
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select n.id, coalesce(an.since, n.created_at)
  from public.notifications n
  left join public.answer_notices an on an.notification_id = n.id
  where n.user_id = p_user and n.kind = p_kind and n.ref_id = p_ref
    and n.read_at is null
  order by n.created_at desc
  limit 1;
$$;

revoke all on function public.open_answer_notice(uuid, text, uuid)
  from public, anon, authenticated;

-- Writes the notice: rewrites the open one (no new push), or adds one.
create or replace function public.put_answer_notice(
  p_user uuid, p_kind text, p_ref uuid, p_notice uuid,
  p_title text, p_body text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_id uuid;
begin
  if p_notice is not null then
    update public.notifications
    set title = p_title, body = p_body, created_at = now()
    where id = p_notice;
    return;
  end if;
  insert into public.notifications (user_id, kind, title, body, ref_id)
  values (p_user, p_kind, p_title, p_body, p_ref)
  returning id into v_id;
  insert into public.answer_notices (notification_id, since) values (v_id, now());
end;
$$;

revoke all on function public.put_answer_notice(uuid, text, uuid, uuid, text, text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The question of an announcement -> the person who sent it.
-- ---------------------------------------------------------------------------
create or replace function public.notify_poll_answer()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_a      public.announcements;
  v_name   text;
  v_choice text;
  v_notice uuid;
  v_since  timestamptz;
  v_count  int;
  v_title  text;
  v_body   text;
begin
  if tg_op = 'UPDATE' and new.choices is not distinct from old.choices then
    return new;
  end if;

  select * into v_a from public.announcements where id = new.announcement_id;
  if v_a.id is null or v_a.created_by is null
     or v_a.created_by = new.user_id
     or not exists (select 1 from public.profiles p
                    where p.id = v_a.created_by and p.is_active) then
    return new;
  end if;

  select full_name into v_name from public.profiles where id = new.user_id;
  select string_agg(v_a.poll_options[c + 1], '، ' order by c) into v_choice
  from unnest(new.choices) c;

  select o.notice_id, o.since into v_notice, v_since
  from public.open_answer_notice(v_a.created_by, 'poll_answer', v_a.id) o;

  if v_notice is not null then
    select count(*) into v_count
    from public.announcement_answers x
    where x.announcement_id = v_a.id
      and x.user_id <> v_a.created_by
      and x.answered_at >= v_since;
  end if;

  if coalesce(v_count, 1) <= 1 then
    v_title := 'ردّ جديد على سؤالك 🗳️';
    v_body  := coalesce(v_name, 'خادم')
               || case when tg_op = 'UPDATE' then ' غيّر ردّه: ' else ': ' end
               || '«' || coalesce(v_choice, '') || '» — ' || v_a.title;
  else
    v_title := 'ردود جديدة على سؤالك 🗳️';
    v_body  := v_a.title || ': ' || public.answers_phrase(v_count)
               || ' لحد دلوقتي، آخرهم ' || coalesce(v_name, 'خادم')
               || ': «' || coalesce(v_choice, '') || '»';
  end if;

  perform public.put_answer_notice(
    v_a.created_by, 'poll_answer', v_a.id, v_notice, v_title, v_body);
  return new;
exception when others then
  return new;
end;
$$;

revoke all on function public.notify_poll_answer() from public, anon, authenticated;

drop trigger if exists announcement_answers_notify on public.announcement_answers;
create trigger announcement_answers_notify
  after insert or update of choices on public.announcement_answers
  for each row execute function public.notify_poll_answer();

-- ---------------------------------------------------------------------------
-- «مين جاي؟» -> everyone who asked it on that event.
-- ---------------------------------------------------------------------------
create or replace function public.notify_rsvp_answer()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_e      public.events;
  v_name   text;
  v_choice text := case new.choice
                     when 0 then 'جاي'
                     when 1 then 'مش جاي'
                     else 'لسه مش عارف'
                   end;
  v_asker  uuid;
  v_notice uuid;
  v_since  timestamptz;
  v_count  int;
  v_title  text;
  v_body   text;
begin
  if tg_op = 'UPDATE' and new.choice is not distinct from old.choice then
    return new;
  end if;

  select * into v_e from public.events where id = new.event_id;
  if v_e.id is null then
    return new;
  end if;
  select full_name into v_name from public.profiles where id = new.user_id;

  for v_asker in
    select k.user_id from public.event_rsvp_askers k
    join public.profiles p on p.id = k.user_id and p.is_active
    where k.event_id = new.event_id and k.user_id <> new.user_id
  loop
    v_notice := null;
    v_since  := null;
    v_count  := null;
    select o.notice_id, o.since into v_notice, v_since
    from public.open_answer_notice(v_asker, 'rsvp_answer', v_e.id) o;

    if v_notice is not null then
      select count(*) into v_count
      from public.event_rsvps r
      where r.event_id = v_e.id
        and r.user_id <> v_asker
        and r.answered_at >= v_since;
    end if;

    if coalesce(v_count, 1) <= 1 then
      v_title := 'ردّ على «مين جاي؟» 🎉';
      v_body  := coalesce(v_name, 'خادم')
                 || case when tg_op = 'UPDATE' then ' غيّر ردّه: ' else ': ' end
                 || v_choice || ' — ' || v_e.title;
    else
      v_title := 'ردود على «مين جاي؟» 🎉';
      v_body  := v_e.title || ': ' || public.answers_phrase(v_count)
                 || ' لحد دلوقتي، آخرهم ' || coalesce(v_name, 'خادم')
                 || ': ' || v_choice;
    end if;

    perform public.put_answer_notice(
      v_asker, 'rsvp_answer', v_e.id, v_notice, v_title, v_body);
  end loop;
  return new;
exception when others then
  return new;
end;
$$;

revoke all on function public.notify_rsvp_answer() from public, anon, authenticated;

drop trigger if exists event_rsvps_notify on public.event_rsvps;
create trigger event_rsvps_notify
  after insert or update of choice on public.event_rsvps
  for each row execute function public.notify_rsvp_answer();

-- Asking now also remembers who asked (as in 20261213002 otherwise).
create or replace function public.ask_event_rsvp(p_event uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_e    public.events;
  v_sent integer;
begin
  if not public.can_run_event_rsvp() then
    raise exception 'not allowed to ask' using errcode = '42501';
  end if;
  select * into v_e from public.events where id = p_event;
  if v_e.id is null
     or v_e.event_date < (now() at time zone 'Africa/Cairo')::date then
    raise exception 'النشاط ده عدّى، الردود اتقفلت.' using errcode = 'P0001';
  end if;

  insert into public.event_rsvp_askers (event_id, user_id)
  values (p_event, auth.uid())
  on conflict (event_id, user_id) do update set asked_at = now();

  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'event_rsvp', 'جاي معانا؟ 🎉',
         v_e.title || ' — ' || to_char(v_e.event_date, 'YYYY-MM-DD'),
         p_event
  from public.profiles p
  where p.is_active and not p.is_hidden and p.id <> auth.uid()
    and p.role::text in ('servant', 'general_servant')
    and not exists (
      select 1 from public.event_rsvps r
      where r.event_id = p_event and r.user_id = p.id)
    and not exists (
      select 1 from public.notifications n
      where n.kind = 'event_rsvp' and n.ref_id = p_event and n.user_id = p.id
        and n.created_at > now() - interval '1 day');
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;

-- Taking an announcement or an event away clears the answers' notices too.
create or replace function public.announcement_deleted()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.notifications
  where kind in ('announcement', 'poll_reminder', 'poll_answer')
    and ref_id = old.id;
  return old;
end;
$$;

create or replace function public.event_rsvp_cleanup()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.notifications
  where kind in ('event_rsvp', 'rsvp_answer') and ref_id = old.id;
  return old;
end;
$$;

-- The admin's list also carries how many chose each choice. The return type
-- changes, so the function is dropped and made again.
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
  answered_count  int,
  poll_counts     int[]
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
           where x.announcement_id = a.id)::int,
         case when a.poll_options is not null then array(
           select (select count(*) from public.announcement_answers x
                   where x.announcement_id = a.id
                     and (i - 1)::smallint = any (x.choices))::int
           from generate_series(1, cardinality(a.poll_options)) i
           order by i) end
  from public.announcements a
  left join public.profiles s on s.id = a.created_by
  where public.is_admin()
  order by a.created_at desc
  limit 200;
$$;

revoke all on function public.announcements_summary() from public, anon;
grant execute on function public.announcements_summary() to authenticated;
