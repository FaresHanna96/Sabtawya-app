-- Boarding rules in one place.
--
-- 1. set_event_checkins: a bus leader may tick only the children of their own
--    bus (20261222015 let them tick anyone booked, on any bus).
-- 2. set_event_checkin (one child) stays for older app builds, and now just
--    calls set_event_checkins, so the two can never differ again.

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
  v_all   boolean := public._can_check_in_all(p_event);
  v_mine  uuid := public.my_event_bus(p_event);
  v_child uuid;
begin
  if not (v_all or (public.auth_role() is not null and v_mine is not null)) then
    raise exception 'مش مسموح لك تسجّل الركوب في النشاط ده' using errcode = '42501';
  end if;
  select event_date, coalesce(return_date, event_date) into v_day, v_back
    from public.events where id = p_event;
  if v_day is null or v_today < v_day - 1 or v_today > v_back + 1 then
    raise exception 'تسجيل الركوب بيفتح يوم الرحلة بس' using errcode = 'P0001';
  end if;
  foreach v_child in array coalesce(p_children, '{}') loop
    -- coalesce: a child of a class on no bus is no bus leader's.
    if not v_all
       and not coalesce(public._child_bus(p_event, v_child) = v_mine, false) then
      raise exception 'مش مسموح لك تسجّل الركوب في النشاط ده' using errcode = '42501';
    end if;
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

create or replace function public.set_event_checkin(p_event uuid, p_child uuid, p_on boolean)
returns void
language sql
security definer
set search_path = public, pg_temp
as $$
  select public.set_event_checkins(p_event, array[p_child], p_on);
$$;
revoke all on function public.set_event_checkin(uuid, uuid, boolean) from public, anon;
grant execute on function public.set_event_checkin(uuid, uuid, boolean) to authenticated;
