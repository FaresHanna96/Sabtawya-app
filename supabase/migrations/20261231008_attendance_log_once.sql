-- Taking a class's attendance is one entry in the activity log (سجل النشاط),
-- not one per child: who took it, the class, the Saturday, and how many came
-- and how many did not.
--
-- The app writes one Saturday as a few requests (one per kind of mark, then the
-- absent children), so a statement does not equal one taking: what the same
-- person writes next for the same session is added to the entry already there.
--
--  * A taking: the first records of a session. More children the same person
--    adds within 30 minutes are the rest of it (a slow or offline phone).
--  * A correction: marks changed later, or a child added later. It stays an
--    entry of its own and, for one child, reads as it always did. Several
--    children corrected in one save (within 2 minutes) share one entry.
--
-- Every entry keeps the ids of its children (`child_ids`), so a child's own
-- history and the log's search by child still find it. The entity stays
-- 'attendance_records', so the log's filter and the apps already installed keep
-- working. Entries already in the log are left as they are.

create or replace function public.write_attendance_log()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_session  uuid;
  v_actor    text;
  v_class_id uuid;
  v_class    text;
  v_date     date;
  v_kind     text;
  v_log      public.activity_log;
  v_ids      jsonb;
  v_action   text;
  v_entity   text;
  v_details  jsonb;
begin
  select full_name into v_actor from public.profiles where id = auth.uid();

  for v_session in select distinct session_id from new_rows order by session_id
  loop
    -- One writer at a time per session, so two phones cannot both be "first".
    perform pg_advisory_xact_lock(hashtextextended('attendance_log:' || v_session, 0));

    select c.id, c.name, s.session_date into v_class_id, v_class, v_date
    from public.attendance_sessions s
    join public.classes c on c.id = s.class_id
    where s.id = v_session;

    v_kind := 'correction';
    v_log := null;
    if tg_op = 'INSERT' then
      select * into v_log from public.activity_log l
      where l.entity = 'attendance_records'
        and l.actor_id is not distinct from auth.uid()
        and l.details ->> 'session_id' = v_session::text
        and l.details ->> 'kind' = 'taking'
        and l.created_at > now() - interval '30 minutes'
      order by l.created_at desc, l.id desc limit 1;
      if v_log.id is not null or not exists (
        select 1 from public.attendance_records r
        where r.session_id = v_session
          and r.id not in (select n.id from new_rows n)
      ) then
        v_kind := 'taking';
      end if;
    end if;
    if v_kind = 'correction' then
      select * into v_log from public.activity_log l
      where l.entity = 'attendance_records'
        and l.actor_id is not distinct from auth.uid()
        and l.details ->> 'session_id' = v_session::text
        and l.details ->> 'kind' = 'correction'
        and l.created_at > now() - interval '2 minutes'
      order by l.created_at desc, l.id desc limit 1;
    end if;

    -- The children of this entry: the ones it had and the ones just written.
    select jsonb_agg(distinct x.id) into v_ids
    from (
      select n.child_id::text as id from new_rows n where n.session_id = v_session
      union all
      select jsonb_array_elements_text(coalesce(v_log.details -> 'child_ids', '[]'::jsonb))
    ) x;

    v_action := lower(tg_op);
    v_entity := v_session::text;
    v_details := jsonb_build_object(
      'kind', v_kind,
      'session_id', v_session,
      'session_date', v_date,
      'class_id', v_class_id,
      'class_name', v_class,
      'child_ids', v_ids);

    if v_kind = 'taking' then
      v_details := v_details || (
        select jsonb_build_object(
          'present', count(*) filter (where r.sunday_school or r.vespers or r.mass or r.confession),
          'absent', count(*) filter (where not (r.sunday_school or r.vespers or r.mass or r.confession)))
        from public.attendance_records r where r.session_id = v_session);
    elsif jsonb_array_length(v_ids) = 1 then
      select r.id::text, v_details || jsonb_build_object(
               'score', r.score,
               'child_id', r.child_id,
               'child_name', c.full_name,
               'sunday_school', r.sunday_school,
               'vespers', r.vespers,
               'mass', r.mass,
               'confession', r.confession)
        into v_entity, v_details
      from public.attendance_records r
      join public.children c on c.id = r.child_id
      where r.session_id = v_session and r.child_id = (v_ids ->> 0)::uuid;
    else
      v_action := 'update';
      v_details := v_details || jsonb_build_object('child_names', (
        select jsonb_agg(c.full_name order by c.full_name)
        from public.children c
        where c.id in (select jsonb_array_elements_text(v_ids)::uuid)));
    end if;

    if v_log.id is null then
      insert into public.activity_log (actor_id, actor_name, action, entity, entity_id, details)
      values (auth.uid(), v_actor, v_action, 'attendance_records', v_entity, v_details);
    else
      update public.activity_log
      set action = v_action, entity_id = v_entity, details = v_details
      where id = v_log.id;
    end if;
  end loop;

  return null;
end;
$$;

revoke all on function public.write_attendance_log() from public, anon, authenticated;

-- A trigger that sees all the rows of a statement takes one event only.
drop trigger if exists attendance_records_activity on public.attendance_records;
drop trigger if exists attendance_records_activity_insert on public.attendance_records;
drop trigger if exists attendance_records_activity_update on public.attendance_records;
create trigger attendance_records_activity_insert
  after insert on public.attendance_records
  referencing new table as new_rows
  for each statement execute function public.write_attendance_log();
create trigger attendance_records_activity_update
  after update on public.attendance_records
  referencing new table as new_rows
  for each statement execute function public.write_attendance_log();

-- ---------------------------------------------------------------- a child's history

-- As in 20261118005, and an entry for the whole class counts for each child in it.
create or replace function public.child_change_history(p_child_id uuid)
returns table (
  id         bigint,
  created_at timestamptz,
  actor_name text,
  action     text,
  entity     text,
  changed    text[],
  changes    jsonb
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select l.id, l.created_at, l.actor_name, l.action, l.entity,
         coalesce(array(select jsonb_array_elements_text(l.details -> 'changed')),
                  '{}'::text[]),
         coalesce(l.details -> 'changes', '{}'::jsonb)
  from public.activity_log l
  where exists (
          select 1 from public.children c
          where c.id = p_child_id and public.can_access_class(c.class_id))
    and l.action in ('insert', 'update')
    and ((l.entity = 'children' and l.entity_id = p_child_id::text)
      or (l.entity = 'attendance_records'
          and (l.details ->> 'child_id' = p_child_id::text
            or l.details -> 'child_ids' ? p_child_id::text)))
    -- An edit that only touched the visit fields is not a profile change.
    and not (l.entity = 'children' and l.action = 'update'
      and jsonb_array_length(coalesce(l.details -> 'changed', '[]'::jsonb)) > 0
      and not exists (
        select 1 from jsonb_array_elements_text(l.details -> 'changed') f
        where f not in ('last_phone_visit_date', 'last_phone_visit_notes',
                        'last_home_visit_date', 'last_home_visit_notes')))
  order by l.created_at desc
  limit 150;
$$;

revoke all on function public.child_change_history(uuid) from public, anon;
grant execute on function public.child_change_history(uuid) to authenticated;
