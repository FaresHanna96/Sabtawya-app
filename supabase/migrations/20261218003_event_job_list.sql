-- Event hub, part 3: reading. A servant cannot read other people's profiles,
-- so the jobs of an activity (with the names of whoever is on them) and the
-- list of servants to hand a job to come from these two functions.

create or replace function public.event_job_list(p_event uuid)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', r.id,
      'event_id', r.event_id,
      'title', r.title,
      'note', r.note,
      'due_date', r.due_date,
      'state', r.state,
      'self_added', r.self_added,
      'created_at', r.created_at,
      'assignees', coalesce((
        select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.full_name)
                         order by p.full_name)
        from public.event_responsibility_assignees a
        join public.profiles p on p.id = a.servant_id
        where a.responsibility_id = r.id), '[]'::jsonb),
      'items', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'id', i.id, 'text', i.text, 'done', i.done,
                 'position', i.position)
               order by i.position, i.created_at)
        from public.event_responsibility_items i
        where i.responsibility_id = r.id), '[]'::jsonb))
    order by r.due_date nulls last, r.created_at), '[]'::jsonb)
  from public.event_responsibilities r
  where r.event_id = p_event and public.auth_role() is not null;
$$;

create or replace function public.hub_servants()
returns table (id uuid, name text)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.id, p.full_name
  from public.profiles p
  where public.auth_role() is not null
    and p.is_active and not p.is_hidden
    and p.role::text in ('servant', 'general_servant')
  order by p.full_name;
$$;

revoke all on function public.event_job_list(uuid) from public, anon;
grant execute on function public.event_job_list(uuid) to authenticated;
revoke all on function public.hub_servants() from public, anon;
grant execute on function public.hub_servants() to authenticated;
