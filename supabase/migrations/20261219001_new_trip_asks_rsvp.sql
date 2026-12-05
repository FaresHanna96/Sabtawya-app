-- A new trip or activity asks «جاي معانا؟» right in its notice: servants
-- answer with one tap when they open it. The one who added it counts as the
-- asker (their card shows when they asked and who has not answered, and they
-- hear the answers), and is not asked themself. «اسأل» does not ask the
-- same people again within a day of that notice.

create or replace function public.notify_event_added()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_open boolean :=
    new.event_date >= (now() at time zone 'Africa/Cairo')::date;
begin
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'event_added',
         case when v_open then 'رحلة أو نشاط جديد 🎉 جاي معانا؟'
              else 'رحلة أو نشاط جديد 🎉' end,
         new.title || ' — ' || to_char(new.event_date, 'YYYY-MM-DD')
           || case when v_open then E'\nافتحه وقول جاي ولا لأ بضغطة.' else '' end,
         new.id
  from public.profiles p
  where p.is_active and not p.is_hidden
    and p.role in ('servant', 'general_servant')
    and p.id is distinct from new.created_by;

  if v_open and new.created_by is not null then
    begin
      insert into public.event_rsvp_askers (event_id, user_id)
      values (new.id, new.created_by)
      on conflict (event_id, user_id) do nothing;
    exception when others then
      null;
    end;
  end if;
  return new;
exception when others then
  return new;
end;
$$;

-- Unchanged but for counting the new-trip notice as asked.
create or replace function public.ask_event_rsvp(p_event uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_e    public.events;
  v_all  boolean := public.asks_all_servants(auth.uid());
  v_sent integer;
begin
  if public.auth_role() is null then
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
    and (v_all or public.share_a_class(auth.uid(), p.id))
    and not exists (
      select 1 from public.event_rsvps r
      where r.event_id = p_event and r.user_id = p.id)
    and not exists (
      select 1 from public.notifications n
      where n.kind in ('event_rsvp', 'event_added') and n.ref_id = p_event
        and n.user_id = p.id
        and n.created_at > now() - interval '1 day');
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;
