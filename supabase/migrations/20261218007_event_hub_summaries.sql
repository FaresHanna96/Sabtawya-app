-- Event hub, part 7: the numbers for every recent or coming activity in one
-- call (the activities list and the servant's home), keyed by activity id.
create or replace function public.event_hub_summaries()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_object_agg(e.id, jsonb_build_object(
    'jobs_total', (select count(*) from public.event_responsibilities r
                    where r.event_id = e.id),
    'jobs_done', (select count(*) from public.event_responsibilities r
                   where r.event_id = e.id and r.state = 'done'),
    'preps_total', (select count(*) from public.event_preps x
                     where x.event_id = e.id),
    'preps_accepted', (select count(*) from public.event_preps x
                        where x.event_id = e.id and x.status = 'accepted'),
    'my_open_jobs', (select count(*) from public.event_responsibilities r
                      where r.event_id = e.id and r.state <> 'done'
                        and exists (select 1
                              from public.event_responsibility_assignees a
                              where a.responsibility_id = r.id
                                and a.servant_id = auth.uid())),
    'my_preps_todo', (select count(*) from public.event_preps x
                       where x.event_id = e.id and x.servant_id = auth.uid()
                         and x.status = 'assigned'),
    'my_preps_returned', (select count(*) from public.event_preps x
                           where x.event_id = e.id and x.servant_id = auth.uid()
                             and x.status = 'commented'))), '{}'::jsonb)
  from public.events e
  where public.auth_role() is not null
    and e.event_date >= current_date - 30;
$$;
revoke all on function public.event_hub_summaries() from public, anon;
grant execute on function public.event_hub_summaries() to authenticated;
