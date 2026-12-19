-- «جاي معانا؟» → «كل الخدام»: each servant comes with their class, ordered by
-- class (as the classes are ordered), then by name. Those with no class
-- (أمين الخدمة, a خادم عام) come last. Phones not updated yet read only
-- full_name and choice, so the extra columns don't bother them.

-- The returned columns change, so the function is made again.
drop function if exists public.event_rsvp_list(uuid);

create function public.event_rsvp_list(p_event uuid)
returns table (
  full_name   text,
  choice      smallint,
  class_name  text,
  class_order integer
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.full_name, r.choice, c.name, c.sort_order
  from public.profiles p
  left join public.event_rsvps r on r.event_id = p_event and r.user_id = p.id
  -- One class per servant; the first by the classes' order should there be more.
  left join lateral (
    select cl.name, cl.sort_order
      from public.class_servants cs
      join public.classes cl on cl.id = cs.class_id
     where cs.servant_id = p.id
     order by cl.sort_order, cl.name
     limit 1) c on true
  where (public.can_run_event_rsvp() or public.is_event_leader(p_event))
    and p.is_active and not p.is_hidden
    and (r.user_id is not null
         or p.role::text in ('servant', 'general_servant'))
  order by c.sort_order nulls last, c.name, p.full_name;
$$;

revoke all on function public.event_rsvp_list(uuid) from public, anon;
grant execute on function public.event_rsvp_list(uuid) to authenticated;

notify pgrst, 'reload schema';
