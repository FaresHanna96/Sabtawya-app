-- توزيع الافتقاد becomes weekly. Children are no longer given to a servant for
-- good: every Saturday (the week's first day, as on the follow-up page) the old
-- split is cleared, and «وزّع بالتساوي» splits only that week's absentees who
-- still need a call or a visit. The Sunday push says plainly who follows whom.

-- ---------------------------------------------------------------- history

-- Giving out and clearing the weekly split is not a change to the child: keep
-- it out of the child's change history.
drop trigger if exists children_activity on public.children;
drop trigger if exists children_activity_update on public.children;
create trigger children_activity after insert or delete on public.children
  for each row execute function public.write_activity_log();
create trigger children_activity_update after update on public.children
  for each row
  when ((to_jsonb(old) - array['follow_servant_id', 'updated_at', 'updated_by'])
        is distinct from
        (to_jsonb(new) - array['follow_servant_id', 'updated_at', 'updated_by']))
  execute function public.write_activity_log();

-- ---------------------------------------------------------------- reset

-- Saturday 00:00 Cairo: last week's split goes.
create or replace function public.reset_follow_split()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_count integer;
begin
  update public.children
     set follow_servant_id = null
   where follow_servant_id is not null;
  get diagnostics v_count = row_count;
  return v_count;
end;
$$;

revoke all on function public.reset_follow_split() from public, anon, authenticated;

select cron.unschedule('weekly-follow-reset')
where exists (select 1 from cron.job where jobname = 'weekly-follow-reset');
-- Friday 22:00 UTC: Saturday 00:00 in Cairo in winter, 01:00 in summer.
select cron.schedule('weekly-follow-reset', '0 22 * * 5',
  'select public.reset_follow_split()');

-- Start the new way now: drop the old permanent split.
select public.reset_follow_split();

-- ---------------------------------------------------------------- split

-- As in 20261211001, but only this week's absentees are given out: absent on
-- the last session, with no call or visit since Saturday (and since they last
-- came), the same children the follow-up page lists as to do.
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
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  v_sat    date := v_today - ((extract(isodow from v_today)::integer + 1) % 7);
  v_year   uuid;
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

  select id into v_year from public.attendance_years where is_current limit 1;
  if v_year is null then
    return;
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
  join public.v_child_attendance_streak s
    on s.child_id = c.id and s.year_id = v_year and s.absent_streak >= 1
  where c.class_id = p_class_id and c.is_active and c.follow_servant_id is null
    and not exists (
      select 1 from public.child_visit_logs v
      where v.child_id = c.id and v.visit_date >= v_sat
        and (s.last_present_date is null or v.visit_date >= s.last_present_date)
    );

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

    -- Where this servant's children of the week live; with none yet, start
    -- from the northernmost home still free.
    v_lat := null;
    v_lng := null;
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

revoke all on function public.preview_follow_split(uuid) from public, anon;
grant execute on function public.preview_follow_split(uuid) to authenticated;

-- ---------------------------------------------------------------- Sunday push

-- «1 مخدوم», «2 مخدومين», «5 مخدومين», «12 مخدوم».
create or replace function public.ar_children_count(p_n bigint)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select case when p_n = 1 then 'مخدوم واحد'
              when p_n = 2 then 'مخدومين'
              when p_n <= 10 then p_n || ' مخدومين'
              else p_n || ' مخدوم'
         end;
$$;

-- As in 20261222009, for the weekly split. Per class, a servant hears:
-- * with children given to them: exactly whom to call (and for how long each
--   one has been away), plus how many in the class nobody has taken yet;
-- * with the class split but nothing of theirs: only the ones nobody took;
-- * with the class not split yet: who was absent, and that a press on
--   «وزّع بالتساوي» tells every servant whom to call.
-- The admin hears the whole service: how many missed, how many still need a
-- call, how many nobody took, and the classes with the most.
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
    class_id uuid, label text, streak bigint, servant_id uuid, done boolean
  ) on commit drop;
  truncate _absent_child;

  insert into _absent_child
  select s.class_id,
         s.child_name ||
           case when s.absent_streak = 2 then ' (غايب أسبوعين)'
                when s.absent_streak between 3 and 10
                  then ' (غايب ' || s.absent_streak || ' أسابيع)'
                when s.absent_streak > 10
                  then ' (غايب ' || s.absent_streak || ' أسبوع)'
                else '' end,
         s.absent_streak,
         -- Given this week to someone still serving this class.
         (select cs.servant_id
            from public.children c
            join public.class_servants cs
              on cs.class_id = c.class_id and cs.servant_id = c.follow_servant_id
            join public.profiles p
              on p.id = cs.servant_id and p.is_active and not p.is_hidden
                 and p.role = 'servant'
           where c.id = s.child_id),
         -- Already called or visited since Saturday: the page shows them as done.
         exists (
           select 1 from public.child_visit_logs v
           where v.child_id = s.child_id and v.visit_date >= v_day
             and (s.last_present_date is null or v.visit_date >= s.last_present_date))
  from public.v_child_attendance_streak s
  join public.children ch on ch.id = s.child_id and ch.is_active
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
         'افتقاد الأسبوع ده ❤️',
         case
           -- «عليك تفتقد 2 مخدومين من فصل «5 ولاد»: أ (غايب 3 أسابيع)، ب.»
           when m.mine > 0 then
             'عليك تفتقد ' || public.ar_children_count(m.mine) ||
             ' من فصل «' || cl.name || '» الأسبوع ده: ' ||
             array_to_string(m.my_names, '، ') ||
             case when m.mine > 5 then ' وغيرهم' else '' end || '.' ||
             case when m.free > 0
                  then ' ولسه ' || public.ar_children_count(m.free) ||
                       ' غايبين من غير خادم، وزّعوهم من «متابعة الفصل».'
                  else '' end
           -- Split, but nothing of theirs: the ones nobody took.
           when m.split then
             'في فصل «' || cl.name || '» لسه ' ||
             public.ar_children_count(m.free) || ' غايبين من غير خادم: ' ||
             array_to_string(m.free_names, '، ') ||
             case when m.free > 5 then ' وغيرهم' else '' end ||
             '. وزّعوهم من «متابعة الفصل» أو افتقدهم إنت.'
           -- Not split yet this week.
           else
             'غاب ' || v_when || ' ' || public.ar_children_count(m.free) ||
             ' في فصل «' || cl.name || '»: ' ||
             array_to_string(m.free_names, '، ') ||
             case when m.free > 5 then ' وغيرهم' else '' end ||
             '. لسه متوزعوش: من «متابعة الفصل» اضغط «وزّع بالتساوي» عشان كل خادم يعرف هيفتقد مين.'
         end,
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  cross join lateral (
    select
      count(*) filter (where a.servant_id = cs.servant_id) as mine,
      (array_agg(a.label order by a.streak desc, a.label)
         filter (where a.servant_id = cs.servant_id))[1:5] as my_names,
      count(*) filter (where a.servant_id is null) as free,
      (array_agg(a.label order by a.streak desc, a.label)
         filter (where a.servant_id is null))[1:5] as free_names,
      exists (select 1 from public.children c
               where c.class_id = cl.id and c.is_active
                 and c.follow_servant_id is not null) as split
    from _absent_child a
    where a.class_id = cl.id and not a.done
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
  -- «غاب امبارح 14 مخدوم في الخدمة، لسه 9 مخدومين محتاجين افتقاد (4 منهم من
  --  غير خادم). أكتر الفصول: «5 ولاد» 4، «6 بنات» 3.»
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id,
         'absence_followup',
         'افتقاد الأسبوع ده ❤️',
         'غاب ' || v_when || ' ' || public.ar_children_count(t.absent) ||
           ' في الخدمة، لسه ' || public.ar_children_count(t.todo) ||
           ' محتاجين افتقاد' ||
           case when t.free = t.todo then ' ولسه متوزعوش على الخدام'
                when t.free > 0 then ' (' || t.free || ' منهم من غير خادم)'
                else '' end ||
           '. أكتر الفصول: ' || t.top || '.',
         null
  from public.profiles p
  cross join (
    select count(*) as absent,
           count(*) filter (where not a.done) as todo,
           count(*) filter (where not a.done and a.servant_id is null) as free,
           (select string_agg('«' || x.name || '» ' || x.n, '، ' order by x.n desc, x.name)
              from (select cl2.name, count(*) as n
                      from _absent_child a2
                      join public.classes cl2 on cl2.id = a2.class_id
                     where not a2.done
                     group by cl2.name
                     order by count(*) desc, cl2.name
                     limit 3) x) as top
    from _absent_child a
    join public.classes cl on cl.id = a.class_id
  ) t
  where p.is_active and not p.is_hidden
    and p.role in ('admin', 'general_servant')
    and t.todo > 0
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
revoke all on function public.ar_children_count(bigint) from public, anon;
