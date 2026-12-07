-- «هيحتاج أتوبيسات» left out when an activity is made: on for a رحلة or a
-- مؤتمر, off otherwise (the form always sends it).
alter table public.events alter column needs_buses drop default;

create or replace function public.events_needs_buses_default()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.needs_buses := coalesce(new.needs_buses, new.kind in ('trip', 'conference'));
  return new;
end;
$$;
drop trigger if exists events_needs_buses_default on public.events;
create trigger events_needs_buses_default before insert on public.events
  for each row execute function public.events_needs_buses_default();
