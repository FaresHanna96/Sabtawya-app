-- «قفل السنة»: the new year, the class promotion, the servants' new classes and
-- the year's awards are saved by one call, so they happen together or not at all.

-- Set on the year that was closed. This, not the archived class names, is what
-- stops a second promotion.
alter table public.attendance_years
  add column if not exists promoted_at timestamptz;

-- The old promotion archived under the NEW year's name, so the year it closed
-- is the one before that.
update public.attendance_years closed
   set promoted_at = now()
  from public.attendance_years y
 where exists (select 1 from public.classes c
                where c.name in ('6 ولاد ' || y.name, '6 بنات ' || y.name))
   and closed.id = (select p.id from public.attendance_years p
                     where p.start_date < y.start_date
                     order by p.start_date desc limit 1)
   and closed.promoted_at is null;

-- The winners as they were on the day: badges count only active children, so
-- they cannot be worked out again once the 6 classes are archived.
create table if not exists public.year_awards (
  year_id    uuid        not null references public.attendance_years (id) on delete cascade,
  child_id   uuid        not null references public.children (id) on delete cascade,
  title      text        not null,
  child_name text        not null,
  class_name text        not null,
  points     int         not null,
  created_at timestamptz not null default now(),
  primary key (year_id, child_id, title)
);

alter table public.year_awards enable row level security;

drop policy if exists year_awards_admin on public.year_awards;
create policy year_awards_admin on public.year_awards
  for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

revoke all on public.year_awards from anon;
grant select, insert, update, delete on public.year_awards to authenticated;

-- The winners of each class from the whole year's points, ties sharing a title.
-- Points are counted as «نجم السنة» counts them (child_badges).
create or replace function public.year_end_awards(p_year uuid)
returns table (
  child_id   uuid,
  child_name text,
  class_id   uuid,
  class_name text,
  title      text,
  points     int
)
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
with taken as (
  select s.id as session_id, s.class_id
    from public.attendance_sessions s
   where s.year_id = p_year
     and s.session_date <= current_date
     and exists (select 1 from public.attendance_records r where r.session_id = s.id)
     and not exists (select 1 from public.lesson_breaks b
                      where b.break_date = s.session_date
                        and not (b.kind = 'activity' and b.attendance_taken))
),
totals as (
  select ch.id as child_id, ch.full_name as child_name,
         c.id as class_id, c.name as class_name, c.sort_order,
         sum(coalesce(r.score, 0))::int as points,
         count(*) filter (where coalesce(r.score, 0) > 0)::numeric
           / count(*) as present_share
    from public.children ch
    join public.classes c on c.id = ch.class_id and c.is_active
    join taken t on t.class_id = ch.class_id
    left join public.attendance_records r
           on r.session_id = t.session_id and r.child_id = ch.id
   where ch.is_active
   group by ch.id, ch.full_name, c.id, c.name, c.sort_order
),
ranked as (
  select t.*, dense_rank() over (partition by t.class_id order by t.points desc) as place
    from totals t
),
awards as (
  select r.*, case r.place when 1 then 'نجم السنة'
                           when 2 then 'المركز التاني'
                           else 'المركز التالت' end as title,
         r.place::int as kind
    from ranked r
   where r.place <= 3 and r.points > 0
  union all
  select r.*, 'مواظب', 4
    from ranked r
   where r.present_share >= 0.85
)
select a.child_id, a.child_name, a.class_id, a.class_name, a.title, a.points
  from awards a
 order by a.sort_order, a.class_name, a.kind, a.child_name;
$$;

-- What is still unfinished in a year: warnings only.
create or replace function public.year_end_check(p_year uuid)
returns jsonb
language sql
stable
security invoker
set search_path = public, pg_temp
as $$
  select jsonb_build_object(
    'untaken', (
      select count(*) from public.attendance_sessions s
        join public.classes c on c.id = s.class_id and c.is_active
       where s.year_id = p_year
         and s.session_date <= current_date
         and not exists (select 1 from public.attendance_records r where r.session_id = s.id)
         and not exists (select 1 from public.lesson_breaks b
                          where b.break_date = s.session_date
                            and not (b.kind = 'activity' and b.attendance_taken))),
    'pendingPreps', (
      select count(*) from public.servant_lesson_preps p
        join public.attendance_sessions s on s.id = p.session_id
       where s.year_id = p_year and p.status = 'pending'),
    'classesWithoutServants', (
      select coalesce(jsonb_agg(c.name order by c.sort_order), '[]'::jsonb)
        from public.classes c
       where c.is_active
         and not exists (select 1 from public.class_servants cs where cs.class_id = c.id))
  );
$$;

revoke all on function public.year_end_awards(uuid) from public, anon;
grant execute on function public.year_end_awards(uuid) to authenticated;
revoke all on function public.year_end_check(uuid) from public, anon;
grant execute on function public.year_end_check(uuid) to authenticated;

-- The 6 classes are archived with their children under the closing year's
-- name; 5, 4 and 3 move up as whole classes. Only close_year calls this.
create or replace function public.year_end_move_up(p_suffix text, p_dry_run boolean)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_gender   text;
  v_grade    int;
  v_class    public.classes;
  v_count    int;
  v_moves    jsonb := '[]'::jsonb;
  v_archived jsonb := '[]'::jsonb;
begin
  foreach v_gender in array array['ولاد', 'بنات'] loop
    select * into v_class from public.classes
     where is_active and name = '6 ' || v_gender;
    if found then
      select count(*) into v_count
        from public.children where class_id = v_class.id and is_active;
      v_archived := v_archived || jsonb_build_object(
        'name', v_class.name, 'to', v_class.name || ' ' || p_suffix, 'children', v_count);
      if not p_dry_run then
        update public.children set is_active = false where class_id = v_class.id;
        update public.classes
           set name = v_class.name || ' ' || p_suffix,
               sort_order = 100 + (6 - 3) * 2 + case when v_gender = 'ولاد' then 1 else 2 end,
               is_active = false
         where id = v_class.id;
      end if;
    end if;

    -- Highest first, so each name is free in turn.
    for v_grade in select g from generate_series(5, 3, -1) as g loop
      select * into v_class from public.classes
       where is_active and name = v_grade || ' ' || v_gender;
      if found then
        select count(*) into v_count
          from public.children where class_id = v_class.id and is_active;
        v_moves := v_moves || jsonb_build_object(
          'from', v_class.name, 'to', (v_grade + 1) || ' ' || v_gender, 'children', v_count);
        if not p_dry_run then
          update public.classes
             set name = (v_grade + 1) || ' ' || v_gender,
                 sort_order = (v_grade + 1 - 3) * 2 + case when v_gender = 'ولاد' then 1 else 2 end
           where id = v_class.id;
        end if;
      end if;
    end loop;
  end loop;

  return jsonb_build_object(
    'archived', v_archived,
    'moves', v_moves,
    'created', jsonb_build_array('3 ولاد', '3 بنات'));
end;
$$;

revoke all on function public.year_end_move_up(text, boolean) from public, anon, authenticated;

--   p_new_year       {name, startDate, endDate, pointsSundaySchool,
--                     pointsVespers, pointsMass, pointsConfession}
--   p_servant_moves  [{servantId, className}]  the class's name AFTER the
--                     promotion; null = no class. Anyone not listed stays.
--   p_awards         [{childId, title}]  chosen from year_end_awards
--   p_dry_run        returns the promotion preview and changes nothing
create or replace function public.close_year(
  p_new_year      jsonb default null,
  p_servant_moves jsonb default '[]'::jsonb,
  p_awards        jsonb default '[]'::jsonb,
  p_dry_run       boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_year  public.attendance_years;
  v_new   uuid;
  v_plan  jsonb;
  v_move  jsonb;
  v_class uuid;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'غير مصرح لك بقفل السنة' using errcode = '42501';
  end if;

  -- Locked, so two phones cannot close it at the same time.
  select * into v_year from public.attendance_years where is_current for update;
  if v_year.id is null then
    raise exception 'مفيش سنة حالية' using errcode = 'P0002';
  end if;
  if v_year.promoted_at is not null then
    raise exception 'السنة دي اتقفلت قبل كده' using errcode = '23505';
  end if;

  if p_dry_run then
    return public.year_end_move_up(v_year.name, true);
  end if;

  if (now() at time zone 'Africa/Cairo')::date <= v_year.end_date then
    raise exception 'السنة لسه ما خلصتش' using errcode = '22023';
  end if;
  if btrim(coalesce(p_new_year ->> 'name', '')) = '' then
    raise exception 'اسم السنة الجديدة مطلوب' using errcode = '22023';
  end if;

  -- 1. The awards, while the 6 classes are still active.
  insert into public.year_awards (year_id, child_id, title, child_name, class_name, points)
  select v_year.id, a.child_id, a.title, a.child_name, a.class_name, a.points
    from public.year_end_awards(v_year.id) a
    join jsonb_to_recordset(coalesce(p_awards, '[]'::jsonb))
           as chosen("childId" uuid, title text)
      on chosen."childId" = a.child_id and chosen.title = a.title
  on conflict (year_id, child_id, title) do nothing;

  -- 2. The new year, not current yet: switching first would give the old 6
  --    classes Saturdays in it.
  insert into public.attendance_years (
    name, start_date, end_date, session_weekday,
    points_sunday_school, points_vespers, points_mass, points_confession)
  values (
    btrim(p_new_year ->> 'name'),
    (p_new_year ->> 'startDate')::date,
    (p_new_year ->> 'endDate')::date,
    v_year.session_weekday,
    (p_new_year ->> 'pointsSundaySchool')::smallint,
    (p_new_year ->> 'pointsVespers')::smallint,
    (p_new_year ->> 'pointsMass')::smallint,
    (p_new_year ->> 'pointsConfession')::smallint)
  returning id into v_new;

  -- 3. The classes move up.
  v_plan := public.year_end_move_up(v_year.name, false);

  -- 4. Now the new year is current: Saturdays for the moved classes.
  update public.attendance_years set is_current = false where id = v_year.id;
  update public.attendance_years set is_current = true where id = v_new;

  -- 5. The new 3 classes, which get the new year's Saturdays only.
  insert into public.classes (name, sort_order)
  values ('3 ولاد', 1), ('3 بنات', 2);

  -- 6. Servants. Nobody keeps an archived class.
  delete from public.class_servants cs
   using public.classes c
   where c.id = cs.class_id
     and c.name in ('6 ولاد ' || v_year.name, '6 بنات ' || v_year.name);

  for v_move in select * from jsonb_array_elements(coalesce(p_servant_moves, '[]'::jsonb)) loop
    delete from public.class_servants
     where servant_id = (v_move ->> 'servantId')::uuid;
    if v_move ->> 'className' is not null then
      select id into v_class from public.classes
       where is_active and name = v_move ->> 'className';
      if v_class is null then
        raise exception 'الفصل «%» مش موجود', v_move ->> 'className' using errcode = 'P0002';
      end if;
      insert into public.class_servants (class_id, servant_id)
      values (v_class, (v_move ->> 'servantId')::uuid);
    end if;
  end loop;

  update public.attendance_years set promoted_at = now() where id = v_year.id;
  return v_plan;
end;
$$;

revoke all on function public.close_year(jsonb, jsonb, jsonb, boolean) from public, anon;
grant execute on function public.close_year(jsonb, jsonb, jsonb, boolean) to authenticated;

-- The old way, which archived under the new year's name and could run again
-- after close_year. Older app versions get an error instead.
drop function if exists public.promote_grades(text, boolean);
