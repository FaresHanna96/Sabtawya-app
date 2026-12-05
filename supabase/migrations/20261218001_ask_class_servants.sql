-- «اسأل خدام فصلي»: every خادم may ask «جاي معانا؟» on an event, and it
-- reaches only the servants of their own class(es) who have not answered.
-- أمين الخدمة and a خادم عام still ask every servant («اسأل الخدام»). A خادم
-- with an events switch now asks their class too; seeing everyone's answer
-- (event_rsvp_list) is unchanged.
--
-- Whoever asked hears about the answers (20261217001); a خادم who asked hears
-- only about the answers of their class's servants.

-- Whether [p_user] asks the whole service, not one class.
create or replace function public.asks_all_servants(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce((select p.role::text in ('admin', 'general_servant')
                   from public.profiles p where p.id = p_user), false);
$$;

revoke all on function public.asks_all_servants(uuid) from public, anon, authenticated;

-- Whether [p_a] and [p_b] serve a class together.
create or replace function public.share_a_class(p_a uuid, p_b uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.class_servants x
    join public.class_servants y on y.class_id = x.class_id
    where x.servant_id = p_a and y.servant_id = p_b);
$$;

revoke all on function public.share_a_class(uuid, uuid) from public, anon, authenticated;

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
      where n.kind = 'event_rsvp' and n.ref_id = p_event and n.user_id = p.id
        and n.created_at > now() - interval '1 day');
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;

-- As in 20261217001, but a خادم who asked hears only about their class.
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
  v_all    boolean;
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
    v_all := public.asks_all_servants(v_asker);
    if not v_all and not public.share_a_class(v_asker, new.user_id) then
      continue;
    end if;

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
        and r.answered_at >= v_since
        and (v_all or public.share_a_class(v_asker, r.user_id));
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

-- My view of one event (as in 20261213001) also says when I last asked, so the
-- one who asked sees it.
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
    'asked_at', (select k.asked_at from public.event_rsvp_askers k
                 where k.event_id = e.id and k.user_id = auth.uid()),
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
