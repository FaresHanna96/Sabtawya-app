-- «مين جاي؟» on نشاطات ترفيهية: each servant says whether he is coming, from
-- the event itself. He sees the servants of his class, أمين الخدمة sees all of
-- them and may ask those who have not answered.

-- choice: 0 جاي, 1 مش جاي, 2 لسه مش عارف.
create table if not exists public.event_rsvps (
  event_id    uuid not null references public.events (id) on delete cascade,
  user_id     uuid not null references public.profiles (id) on delete cascade,
  choice      smallint not null check (choice between 0 and 2),
  answered_at timestamptz not null default now(),
  primary key (event_id, user_id)
);

alter table public.event_rsvps enable row level security;

drop policy if exists event_rsvps_select on public.event_rsvps;
create policy event_rsvps_select on public.event_rsvps
  for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- Written only through set_event_rsvp.
revoke all on public.event_rsvps from anon, authenticated;
grant select on public.event_rsvps to authenticated;

-- My view of one event: my answer, the counts, and the other servants of my
-- class with theirs. Null when the event is gone or the account is not active.
create or replace function public.event_rsvp(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'closed', e.event_date < (now() at time zone 'Africa/Cairo')::date,
    'mine',   (select r.choice from public.event_rsvps r
               where r.event_id = e.id and r.user_id = auth.uid()),
    'counts', (select jsonb_agg((
                        select count(*) from public.event_rsvps r
                        join public.profiles p
                          on p.id = r.user_id and p.is_active and not p.is_hidden
                        where r.event_id = e.id and r.choice = i)
                      order by i)
               from generate_series(0, 2) i),
    'class',  coalesce((
                select jsonb_agg(jsonb_build_object(
                         'full_name', p.full_name, 'choice', r.choice)
                       order by p.full_name)
                from public.profiles p
                left join public.event_rsvps r
                  on r.event_id = e.id and r.user_id = p.id
                where p.is_active and not p.is_hidden and p.id <> auth.uid()
                  and exists (
                    select 1 from public.class_servants theirs
                    join public.class_servants mine
                      on mine.class_id = theirs.class_id
                     and mine.servant_id = auth.uid()
                    where theirs.servant_id = p.id)),
                '[]'::jsonb))
  from public.events e
  where e.id = p_event and public.auth_role() is not null;
$$;

revoke all on function public.event_rsvp(uuid) from public, anon;
grant execute on function public.event_rsvp(uuid) to authenticated;

create or replace function public.set_event_rsvp(
  p_event  uuid,
  p_choice smallint
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_date date;
begin
  if public.auth_role() is null then
    raise exception 'not an active account' using errcode = '42501';
  end if;
  select event_date into v_date from public.events where id = p_event;
  if v_date is null then
    raise exception 'النشاط ده اتشال.' using errcode = 'P0001';
  end if;
  if v_date < (now() at time zone 'Africa/Cairo')::date then
    raise exception 'النشاط ده عدّى، الردود اتقفلت.' using errcode = 'P0001';
  end if;

  insert into public.event_rsvps (event_id, user_id, choice)
  values (p_event, auth.uid(), p_choice)
  on conflict (event_id, user_id)
  do update set choice = excluded.choice, answered_at = now();

  return public.event_rsvp(p_event);
end;
$$;

revoke all on function public.set_event_rsvp(uuid, smallint) from public, anon;
grant execute on function public.set_event_rsvp(uuid, smallint) to authenticated;

-- Admin only: every servant account with its answer (null = not yet).
create or replace function public.event_rsvp_list(p_event uuid)
returns table (
  full_name text,
  choice    smallint
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.full_name, r.choice
  from public.profiles p
  left join public.event_rsvps r on r.event_id = p_event and r.user_id = p.id
  where public.is_admin()
    and p.is_active and not p.is_hidden
    and (r.user_id is not null
         or p.role::text in ('servant', 'general_servant'))
  order by p.full_name;
$$;

revoke all on function public.event_rsvp_list(uuid) from public, anon;
grant execute on function public.event_rsvp_list(uuid) to authenticated;

-- «اسأل الخدام»: a bell entry and push to those who have not answered, at most
-- one a day each. Returns how many were asked now.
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
  if not public.is_admin() then
    raise exception 'only the admin can ask' using errcode = '42501';
  end if;
  select * into v_e from public.events where id = p_event;
  if v_e.id is null
     or v_e.event_date < (now() at time zone 'Africa/Cairo')::date then
    raise exception 'النشاط ده عدّى، الردود اتقفلت.' using errcode = 'P0001';
  end if;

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

revoke all on function public.ask_event_rsvp(uuid) from public, anon;
grant execute on function public.ask_event_rsvp(uuid) to authenticated;

create or replace function public.event_rsvp_cleanup()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  delete from public.notifications
  where kind = 'event_rsvp' and ref_id = old.id;
  return old;
end;
$$;

revoke all on function public.event_rsvp_cleanup() from public, anon, authenticated;

drop trigger if exists events_clear_rsvp_bells on public.events;
create trigger events_clear_rsvp_bells
  after delete on public.events
  for each row execute function public.event_rsvp_cleanup();
