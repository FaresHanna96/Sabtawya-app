-- «مين غطّى؟» was removed from the app (578c1c5): nothing calls these any
-- more. Dropped without cascade so that, if something did depend on one, this
-- fails instead of taking it along.
drop function if exists public.record_substitute(date, uuid, uuid, uuid);
drop function if exists public.remove_substitute(uuid);
drop table if exists public.servant_substitutes;

-- Read by nothing since 20261127003 dropped it; 20261129003 brought it back
-- by mistake.
drop view if exists public.v_child_sunday_school;
