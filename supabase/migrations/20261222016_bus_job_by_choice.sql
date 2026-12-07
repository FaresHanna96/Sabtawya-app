-- «توزيع الباصات» is no longer made for every trip: it is a type the admin
-- (or the trip's leader) picks when adding a job. The jobs made on their own
-- by 20261222015 and never touched (nobody on them, nothing ticked, no buses)
-- go away.

drop trigger if exists events_bus_job on public.events;
drop function if exists public.events_bus_job();
drop function if exists public._ensure_bus_job(uuid);

delete from public.event_responsibilities r
 where r.kind = 'bus' and r.state = 'todo' and not r.self_added
   and not exists (select 1 from public.event_responsibility_assignees a
                    where a.responsibility_id = r.id)
   and not exists (select 1 from public.event_responsibility_items i
                    where i.responsibility_id = r.id)
   and not exists (select 1 from public.event_buses b where b.event_id = r.event_id);

-- Makes a job the activity's bus job (p_kind 'bus') or a plain one (null).
-- One bus job per activity.
create or replace function public.set_responsibility_kind(p_id uuid, p_kind text)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event uuid;
begin
  select event_id into v_event from public.event_responsibilities where id = p_id;
  if v_event is null or not public.can_manage_event(v_event) then
    raise exception 'مش مسموح لك تغيّر نوع المهمة' using errcode = '42501';
  end if;
  if p_kind is not null and p_kind <> 'bus' then
    raise exception 'نوع مهمة مش معروف' using errcode = 'P0001';
  end if;
  if p_kind = 'bus' and exists (
       select 1 from public.event_responsibilities r
       where r.event_id = v_event and r.kind = 'bus' and r.id <> p_id) then
    raise exception 'فيه مهمة توزيع باصات للنشاط ده بالفعل' using errcode = 'P0001';
  end if;
  update public.event_responsibilities set kind = p_kind where id = p_id;
end;
$$;
revoke all on function public.set_responsibility_kind(uuid, text) from public, anon;
grant execute on function public.set_responsibility_kind(uuid, text) to authenticated;
