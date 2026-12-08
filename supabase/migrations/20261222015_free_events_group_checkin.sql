-- Free activities, and boarding a group of children in one call.
--
-- 1. An activity may cost nothing (a free يوم روحي): cost >= 0.
-- 2. set_event_checkins: ticks (or unticks) several children at once, with
--    the same rules as set_event_checkin, all or nothing. Trip day saves a
--    whole class with one call instead of one per child.

alter table public.events drop constraint if exists events_cost_check;
alter table public.events add constraint events_cost_check check (cost >= 0);

create or replace function public.set_event_checkins(
  p_event uuid, p_children uuid[], p_on boolean)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_day   date;
  v_back  date;
  v_today date := (now() at time zone 'Africa/Cairo')::date;
  v_child uuid;
begin
  if not public.can_check_in(p_event) then
    raise exception 'مش مسموح لك تسجّل الركوب في النشاط ده' using errcode = '42501';
  end if;
  select event_date, coalesce(return_date, event_date) into v_day, v_back
    from public.events where id = p_event;
  if v_day is null or v_today < v_day - 1 or v_today > v_back + 1 then
    raise exception 'تسجيل الركوب بيفتح يوم الرحلة بس' using errcode = 'P0001';
  end if;
  foreach v_child in array coalesce(p_children, '{}') loop
    if not public.event_is_booked(p_event, v_child) then
      raise exception 'المخدوم ده مش حاجز في الرحلة' using errcode = 'P0001';
    end if;
  end loop;
  if p_on then
    insert into public.event_checkins (event_id, child_id, checked_by)
    select p_event, c, auth.uid() from unnest(p_children) as c
    on conflict (event_id, child_id) do nothing;
  else
    delete from public.event_checkins
     where event_id = p_event and child_id = any(p_children);
  end if;
end;
$$;

revoke all on function public.set_event_checkins(uuid, uuid[], boolean) from public, anon;
grant execute on function public.set_event_checkins(uuid, uuid[], boolean) to authenticated;
