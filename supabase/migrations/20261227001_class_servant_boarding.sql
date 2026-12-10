-- A servant records the boarding of the children of their own class, whether
-- or not the class is on a bus yet. As before: whoever edits the buses ticks
-- everyone, and a bus leader ticks the children of their bus.

-- Whether the caller may tick this child.
create or replace function public._can_check_in_child(p_event uuid, p_child uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null
     and (public._can_check_in_all(p_event)
          -- coalesce: a child of a class on no bus is no bus leader's.
          or coalesce(public._child_bus(p_event, p_child)
                        = public.my_event_bus(p_event), false)
          or coalesce(public.serves_class(
                (select c.class_id from public.children c where c.id = p_child)),
              false));
$$;
revoke all on function public._can_check_in_child(uuid, uuid) from public, anon, authenticated;

-- Who may open the boarding list: whoever ticks everyone, a bus leader, or a
-- servant with a booked child in their class.
create or replace function public.can_check_in(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public._can_check_in_all(p_event)
      or (public.auth_role() is not null
          and (public.my_event_bus(p_event) is not null
               or exists (select 1 from public.class_servants cs
                          join public.children c on c.class_id = cs.class_id
                          where cs.servant_id = auth.uid()
                            and public.event_is_booked(p_event, c.id))));
$$;

-- The boarding list with each child's bus: only the children the caller ticks.
create or replace function public.event_checkin_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with me as (
    select public._can_check_in_all(p_event) as all_ok,
           public.my_event_bus(p_event) as my_bus
  )
  select coalesce(jsonb_agg(jsonb_build_object(
           'child_id', c.id,
           'child_name', c.full_name,
           'class_id', c.class_id,
           'class_name', cl.name,
           'class_order', coalesce(cl.sort_order, 0),
           'bus_id', b.id,
           'bus_number', b.number,
           'checked', ck.child_id is not null)
         order by b.number nulls last, coalesce(cl.sort_order, 0), cl.name, c.full_name),
         '[]'::jsonb)
  from me, public.children c
  left join public.classes cl on cl.id = c.class_id
  left join public.event_bus_classes bc on bc.event_id = p_event and bc.class_id = c.class_id
  left join public.event_buses b on b.id = bc.bus_id
  left join public.event_checkins ck on ck.event_id = p_event and ck.child_id = c.id
  where public.auth_role() is not null
    and (me.all_ok
         or (me.my_bus is not null and b.id = me.my_bus)
         or exists (select 1 from public.class_servants cs
                     where cs.class_id = c.class_id and cs.servant_id = auth.uid()))
    and public.event_is_booked(p_event, c.id);
$$;

-- As in 20261222016, with the rule above. All or nothing.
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
    if not v_all and not public._can_check_in_child(p_event, v_child) then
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
