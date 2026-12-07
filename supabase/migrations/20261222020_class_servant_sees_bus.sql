-- A servant of a class sees the bus their class rides (its number, leader
-- and classes), to look at only. As in 20261222018 otherwise: the admin, the
-- leader and the servants on «توزيع الأتوبيسات» see every bus, a bus leader
-- their own.
create or replace function public.event_bus_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with me as (
    select public.can_edit_buses(p_event) as all_ok,
           public.my_event_bus(p_event) as my_bus
  ), shown as (
    select b.* from public.event_buses b, me
    where b.event_id = p_event
      and (me.all_ok or b.id = me.my_bus
           or exists (select 1 from public.event_bus_classes bc
                      join public.class_servants cs on cs.class_id = bc.class_id
                      where bc.bus_id = b.id and cs.servant_id = auth.uid()))
  )
  select jsonb_build_object(
    'buses', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', b.id,
               'number', b.number,
               'leader_id', b.leader_id,
               'leader_name', p.full_name,
               'class_ids', coalesce((
                 select jsonb_agg(bc.class_id)
                 from public.event_bus_classes bc where bc.bus_id = b.id), '[]'::jsonb))
             order by b.number)
      from shown b
      left join public.profiles p on p.id = b.leader_id), '[]'::jsonb),
    'classes', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', cl.id,
               'name', cl.name,
               'booked', x.n)
             order by cl.sort_order, cl.name)
      from public.classes cl
      join lateral (
        select count(*) as n from public.children c
        where c.class_id = cl.id and public.event_is_booked(p_event, c.id)) x on true
      where (select all_ok from me) and (cl.is_active or x.n > 0)
         or exists (select 1 from shown s
                     join public.event_bus_classes bc on bc.bus_id = s.id
                     where bc.class_id = cl.id)), '[]'::jsonb))
  where public.auth_role() is not null;
$$;
