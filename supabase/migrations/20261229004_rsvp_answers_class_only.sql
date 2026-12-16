-- A خادم who asked «جاي معانا؟» hears only their class's answers. On an event
-- with no leader, comparing them to its empty leader_id gave null, which let
-- every servant's answer through. Otherwise as in 20261222012.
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
    union
    select p.id from public.profiles p
    where p.id = v_e.leader_id and p.is_active and p.id <> new.user_id
  loop
    v_all := public.asks_all_servants(v_asker) or v_asker is not distinct from v_e.leader_id;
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
