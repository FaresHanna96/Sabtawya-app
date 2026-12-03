-- «ولادي»: each child can have one follow-up servant (الخادم المتابع) among the
-- servants of their class. Null means nobody yet.

alter table public.children
  add column if not exists follow_servant_id uuid
    references public.profiles (id) on delete set null;
create index if not exists children_follow_servant_idx
  on public.children (follow_servant_id);

-- ---------------------------------------------------------------- the rule

-- The servant must serve the child's class. A move to another class clears it.
create or replace function public.check_follow_servant()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'UPDATE' and new.class_id is distinct from old.class_id
     and new.follow_servant_id is not distinct from old.follow_servant_id then
    new.follow_servant_id := null;
  end if;
  if new.follow_servant_id is not null
     and (tg_op = 'INSERT'
          or new.follow_servant_id is distinct from old.follow_servant_id)
     and not exists (
       select 1 from public.class_servants cs
       where cs.class_id = new.class_id
         and cs.servant_id = new.follow_servant_id) then
    raise exception 'الخادم ده مش من خدام الفصل' using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists children_follow_servant on public.children;
create trigger children_follow_servant
  before insert or update on public.children
  for each row execute function public.check_follow_servant();

-- A servant leaving a class no longer follows its children.
create or replace function public.clear_follow_servant()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'UPDATE' and new.class_id = old.class_id
     and new.servant_id = old.servant_id then
    return null;
  end if;
  update public.children
     set follow_servant_id = null
   where class_id = old.class_id and follow_servant_id = old.servant_id;
  return null;
end;
$$;

drop trigger if exists class_servants_clear_follow on public.class_servants;
create trigger class_servants_clear_follow
  after delete or update on public.class_servants
  for each row execute function public.clear_follow_servant();

revoke all on function public.check_follow_servant() from public, anon, authenticated;
revoke all on function public.clear_follow_servant() from public, anon, authenticated;

-- ---------------------------------------------------------------- calls

-- Who can be given children, per class (names only).
create or replace function public.class_follow_servants(p_class_ids uuid[])
returns table (class_id uuid, servant_id uuid, full_name text)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select cs.class_id, cs.servant_id, p.full_name
  from public.class_servants cs
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
  where cs.class_id = any (p_class_ids)
    and (public.can_access_class(cs.class_id)
         or public.auth_role() = 'general_servant')
  order by p.full_name, cs.servant_id;
$$;

-- Sets (or with null clears) the servant of several children at once: the admin,
-- or a servant of the children's class.
create or replace function public.assign_follow_servant(
  p_child_ids uuid[],
  p_servant_id uuid
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer;
begin
  if exists (
    select 1 from public.children c
    where c.id = any (p_child_ids)
      and not coalesce(public.can_access_class(c.class_id), false)
  ) then
    raise exception 'التوزيع لخدام الفصل والأمين بس' using errcode = '42501';
  end if;

  update public.children
     set follow_servant_id = p_servant_id
   where id = any (p_child_ids)
     and follow_servant_id is distinct from p_servant_id;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

-- Proposes a servant for every child of the class who has none. Changes nothing:
-- the app saves the previewed list through assign_follow_servant. Totals are kept
-- even; each servant takes the homes nearest to the ones they already have, and
-- children without a place on the map go by name.
create or replace function public.preview_follow_split(p_class_id uuid)
returns table (
  child_id    uuid,
  child_name  text,
  servant_id  uuid,
  servant_name text,
  by_location boolean
)
language plpgsql
volatile
security definer
set search_path = public, pg_temp
as $$
#variable_conflict use_column
declare
  v_ids    uuid[];
  v_counts integer[];
  v_quota  integer[];
  v_left   uuid[];
  v_take   uuid[];
  v_lat    double precision;
  v_lng    double precision;
  v_i      integer;
  v_best   integer;
  v_n      integer;
begin
  if not coalesce(public.can_access_class(p_class_id), false) then
    raise exception 'التوزيع لخدام الفصل والأمين بس' using errcode = '42501';
  end if;

  select array_agg(s.id order by s.n, s.name, s.id),
         array_agg(s.n order by s.n, s.name, s.id)
    into v_ids, v_counts
  from (
    select p.id, p.full_name as name,
           (select count(*)::integer from public.children c
             where c.class_id = p_class_id and c.is_active
               and c.follow_servant_id = p.id) as n
    from public.class_servants cs
    join public.profiles p
      on p.id = cs.servant_id and p.is_active and not p.is_hidden
    where cs.class_id = p_class_id
  ) s;
  if v_ids is null then
    return;
  end if;

  select coalesce(array_agg(c.id order by c.full_name, c.id), '{}')
    into v_left
  from public.children c
  where c.class_id = p_class_id and c.is_active and c.follow_servant_id is null;

  -- One child at a time to whoever has the fewest.
  v_quota := array_fill(0, array[cardinality(v_ids)]);
  for v_n in 1 .. cardinality(v_left) loop
    v_best := 1;
    for v_i in 2 .. cardinality(v_ids) loop
      if v_counts[v_i] + v_quota[v_i] < v_counts[v_best] + v_quota[v_best] then
        v_best := v_i;
      end if;
    end loop;
    v_quota[v_best] := v_quota[v_best] + 1;
  end loop;

  for v_i in 1 .. cardinality(v_ids) loop
    continue when v_quota[v_i] = 0;

    -- Where this servant's children live; with none yet, start from the
    -- northernmost home still free.
    select avg(c.latitude), avg(c.longitude) into v_lat, v_lng
    from public.children c
    where c.class_id = p_class_id and c.is_active
      and c.follow_servant_id = v_ids[v_i]
      and c.latitude is not null and c.longitude is not null;
    if v_lat is null then
      select c.latitude, c.longitude into v_lat, v_lng
      from public.children c
      where c.id = any (v_left)
        and c.latitude is not null and c.longitude is not null
      order by c.latitude desc, c.longitude, c.id
      limit 1;
    end if;

    -- Nearest homes first, then the ones with no place, by name.
    select array_agg(t.id) into v_take
    from (
      select c.id
      from public.children c
      where c.id = any (v_left)
      order by (c.latitude is null or c.longitude is null),
               power(c.latitude - v_lat, 2)
                 + power((c.longitude - v_lng) * cos(radians(v_lat)), 2),
               c.full_name, c.id
      limit v_quota[v_i]
    ) t;

    return query
      select c.id, c.full_name, p.id, p.full_name,
             c.latitude is not null and c.longitude is not null
      from public.children c
      join public.profiles p on p.id = v_ids[v_i]
      where c.id = any (v_take)
      order by c.full_name, c.id;

    select coalesce(array_agg(x), '{}') into v_left
    from unnest(v_left) x
    where x <> all (v_take);
  end loop;
end;
$$;

revoke all on function public.class_follow_servants(uuid[]) from public, anon;
revoke all on function public.assign_follow_servant(uuid[], uuid) from public, anon;
revoke all on function public.preview_follow_split(uuid) from public, anon;
grant execute on function public.class_follow_servants(uuid[]) to authenticated;
grant execute on function public.assign_follow_servant(uuid[], uuid) to authenticated;
grant execute on function public.preview_follow_split(uuid) to authenticated;

-- ---------------------------------------------------------------- history

-- As in 20261117006, with the follow-up servant stored by name like the class.
create or replace function public.write_activity_log()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_row     record;
  v_actor   text;
  v_details jsonb := '{}'::jsonb;
  v_name    text;
  v_class   uuid;
begin
  v_row := coalesce(new, old);
  select full_name into v_actor from public.profiles where id = auth.uid();

  if tg_table_name = 'children' then
    v_details := jsonb_build_object(
      'name', v_row.full_name, 'class_id', v_row.class_id, 'child_id', v_row.id);
    if tg_op = 'UPDATE' then
      v_details := v_details || jsonb_build_object('changed', (
        select coalesce(jsonb_agg(n.key order by n.key), '[]'::jsonb)
        from jsonb_each(to_jsonb(new)) n
        where n.key not in ('updated_at', 'updated_by')
          and n.value is distinct from (to_jsonb(old) -> n.key)));
      -- What each field was and became (visits have their own history, so
      -- they are left out; the class and servant are stored by name).
      v_details := v_details || jsonb_build_object('changes', (
        select coalesce(jsonb_object_agg(n.key, jsonb_build_object(
                 'old', case n.key
                          when 'class_id' then
                            to_jsonb((select c.name from public.classes c
                                      where c.id = old.class_id))
                          when 'follow_servant_id' then
                            to_jsonb((select p.full_name from public.profiles p
                                      where p.id = old.follow_servant_id))
                          else to_jsonb(old) -> n.key end,
                 'new', case n.key
                          when 'class_id' then
                            to_jsonb((select c.name from public.classes c
                                      where c.id = new.class_id))
                          when 'follow_servant_id' then
                            to_jsonb((select p.full_name from public.profiles p
                                      where p.id = new.follow_servant_id))
                          else n.value end)), '{}'::jsonb)
        from jsonb_each(to_jsonb(new)) n
        where n.key not in ('updated_at', 'updated_by',
                            'last_phone_visit_date', 'last_phone_visit_notes',
                            'last_home_visit_date', 'last_home_visit_notes')
          and n.value is distinct from (to_jsonb(old) -> n.key)));
    end if;
  elsif tg_table_name = 'attendance_records' then
    select c.full_name, c.class_id into v_name, v_class
    from public.children c where c.id = v_row.child_id;
    v_details := jsonb_build_object(
      'session_id', v_row.session_id,
      'score', v_row.score,
      'child_id', v_row.child_id,
      'child_name', v_name,
      'class_id', v_class,
      'sunday_school', v_row.sunday_school,
      'vespers', v_row.vespers,
      'mass', v_row.mass,
      'confession', v_row.confession);
  elsif tg_table_name = 'class_servants' then
    select full_name into v_name from public.profiles where id = v_row.servant_id;
    v_details := jsonb_build_object(
      'class_id', v_row.class_id,
      'servant_id', v_row.servant_id,
      'servant_name', v_name);
  end if;

  insert into public.activity_log (actor_id, actor_name, action, entity, entity_id, details)
  values (auth.uid(), v_actor, lower(tg_op), tg_table_name, v_row.id::text, v_details);

  return null;
end;
$$;

-- ---------------------------------------------------------------- Sunday push

-- As in 20261128002, but a servant of a class that has been split hears about
-- their own children and the ones nobody follows, and nothing when neither
-- missed. A class with no child given out yet gets the same message as before.
create or replace function public.notify_absence_followup(p_force boolean default false)
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_day   date := v_today - ((extract(isodow from v_today)::integer + 1) % 7);
  v_when  text;
  v_year  uuid;
  v_sent  integer := 0;
  v_part  integer;
begin
  if not p_force and (extract(isodow from v_now) <> 7 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  select id into v_year from public.attendance_years where is_current limit 1;
  if v_year is null then
    return 0;
  end if;

  v_when := case v_today - v_day
              when 0 then 'النهارده'
              when 1 then 'امبارح'
              else 'السبت اللي فات'
            end;

  create temporary table if not exists _absent_child (
    class_id uuid, child_name text, streak bigint, servant_id uuid
  ) on commit drop;
  truncate _absent_child;

  insert into _absent_child
  select s.class_id, s.child_name, s.absent_streak,
         -- Followed only by someone still serving this class.
         (select cs.servant_id
            from public.children c
            join public.class_servants cs
              on cs.class_id = c.class_id and cs.servant_id = c.follow_servant_id
            join public.profiles p
              on p.id = cs.servant_id and p.is_active and not p.is_hidden
                 and p.role = 'servant'
           where c.id = s.child_id)
  from public.v_child_attendance_streak s
  where s.year_id = v_year and s.absent_streak >= 1
    and exists (
      select 1 from public.attendance_sessions ses
      where ses.class_id = s.class_id and ses.year_id = v_year
        and ses.session_date = v_day
        and exists (select 1 from public.attendance_records rec where rec.session_id = ses.id)
        and not exists (
          select 1 from public.lesson_breaks b
          where b.break_date = ses.session_date
            and not (b.kind = 'activity' and b.attendance_taken))
    );

  -- A servant: each class of theirs.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         'فصل ' || cl.name || ': ' ||
         case
           when m.mine > 0 then
             case when m.mine = 1 then 'مخدوم من ولادك غايب'
                  else m.mine || ' من ولادك غايبين'
             end || ' ' || v_when || ' (' || array_to_string(m.my_names, '، ') ||
             case when m.mine > 3 then ' وغيرهم' else '' end || ')' ||
             case when m.split and m.free > 0
                  then '، و' || m.free || ' من غير خادم' else '' end
           else
             case when m.free = 1 then 'مخدوم واحد غايب'
                  when m.free = 2 then 'مخدومين غايبين'
                  when m.free <= 10 then m.free || ' مخدومين غايبين'
                  else m.free || ' مخدوم غايبين'
             end || case when m.split then ' من غير خادم' else '' end ||
             ' ' || v_when || ' (' || array_to_string(m.free_names, '، ') ||
             case when m.free > 3 then ' وغيرهم' else '' end || ')'
         end || '. نطمن عليهم الأسبوع ده.',
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  cross join lateral (
    select
      count(*) filter (where a.servant_id = cs.servant_id) as mine,
      (array_agg(a.child_name order by a.streak desc, a.child_name)
         filter (where a.servant_id = cs.servant_id))[1:3] as my_names,
      count(*) filter (where a.servant_id is null) as free,
      (array_agg(a.child_name order by a.streak desc, a.child_name)
         filter (where a.servant_id is null))[1:3] as free_names,
      exists (select 1 from public.children c
               where c.class_id = cl.id and c.is_active
                 and c.follow_servant_id is not null) as split
    from _absent_child a
    where a.class_id = cl.id
  ) m
  where (m.mine > 0 or m.free > 0)
    and not exists (
      select 1 from public.notifications n
      where n.user_id = cs.servant_id and n.kind = 'absence_followup'
        and n.ref_id = cl.id
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  -- An admin or the general servant: the whole service.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         'في الخدمة ' ||
           case when t.absent = 1 then 'مخدوم واحد غايب'
                when t.absent = 2 then 'مخدومين غايبين'
                when t.absent <= 10 then t.absent || ' مخدومين غايبين'
                else t.absent || ' مخدوم غايبين'
           end || ' ' || v_when || '.',
         null
  from public.profiles p
  cross join (
    select count(*) as absent
    from _absent_child a
    join public.classes cl on cl.id = a.class_id
  ) t
  where p.is_active and not p.is_hidden
    and p.role in ('admin', 'general_servant')
    and t.absent > 0
    and not exists (
      select 1 from public.notifications n
      where n.user_id = p.id and n.kind = 'absence_followup'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  return v_sent;
end;
$function$;

revoke all on function public.notify_absence_followup(boolean) from public, anon, authenticated;
