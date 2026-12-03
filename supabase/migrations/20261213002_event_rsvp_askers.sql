-- Besides أمين الخدمة, a خادم عام and a خادم given either events switch may ask
-- «مين جاي؟» from the event and see everyone's answer.

create or replace function public.can_run_event_rsvp()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null
     and coalesce(public.is_admin()
       or public.is_general_servant()
       or public.has_permission('events_all')
       or public.has_permission('events_create'), false);
$$;

revoke all on function public.can_run_event_rsvp() from public, anon;
grant execute on function public.can_run_event_rsvp() to authenticated;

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
  where public.can_run_event_rsvp()
    and p.is_active and not p.is_hidden
    and (r.user_id is not null
         or p.role::text in ('servant', 'general_servant'))
  order by p.full_name;
$$;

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
