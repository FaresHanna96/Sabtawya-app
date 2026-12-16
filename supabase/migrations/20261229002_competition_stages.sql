-- The year's competitions: each one (a group) has stages, each stage papers.
--  * A stage holds papers in date order; the stages follow each other, and so
--    do the groups: one paper each Saturday in the whole year.
--  * Every group has its own levels:
--  * «اول» from first_pct of the marks so far, «تانى» from second_pct, «تالت»
--    from third_pct.
--  * The whole setup is read and saved in one call, and saving is refused when
--    someone else changed it meanwhile.
-- App versions already installed add papers without a stage, as before.

-- ================================================================ tables
create table if not exists public.competition_groups (
  id          uuid primary key default gen_random_uuid(),
  year_id     uuid not null references public.attendance_years(id) on delete cascade,
  position    smallint not null,
  name        text not null check (btrim(name) <> ''),
  first_pct   smallint not null default 85,
  second_pct  smallint not null default 50,
  third_pct   smallint not null default 1,
  constraint competition_groups_year_position_key
    unique (year_id, position) deferrable initially immediate,
  constraint competition_groups_levels_order check (
    100 >= first_pct and first_pct > second_pct
    and second_pct > third_pct and third_pct >= 1
  )
);

-- [position] runs through the whole year.
create table if not exists public.competition_stages (
  id        uuid primary key default gen_random_uuid(),
  year_id   uuid not null references public.attendance_years(id) on delete cascade,
  group_id  uuid not null references public.competition_groups(id) on delete cascade,
  position  smallint not null,
  name      text not null check (btrim(name) <> ''),
  constraint competition_stages_year_position_key
    unique (year_id, position) deferrable initially immediate
);

create index if not exists competition_stages_group_idx
  on public.competition_stages (group_id);

alter table public.competitions
  add column if not exists stage_id uuid
    references public.competition_stages(id) on delete set null;
create index if not exists competitions_stage_idx on public.competitions (stage_id);

-- Checked after the whole statement, so moving several papers by a week in one
-- statement may pass through each other's old dates.
alter table public.competitions drop constraint if exists competitions_week_date_key;
alter table public.competitions
  add constraint competitions_week_date_key
    unique (week_date) deferrable initially immediate;

-- Read like the papers; written only by the functions below.
alter table public.competition_stages enable row level security;
alter table public.competition_groups enable row level security;
revoke all on public.competition_stages, public.competition_groups from anon, authenticated;
grant select on public.competition_stages, public.competition_groups to authenticated;

drop policy if exists competition_stages_select on public.competition_stages;
create policy competition_stages_select on public.competition_stages
  for select to authenticated
  using (public.is_admin() or public.has_permission('competitions'));

drop policy if exists competition_groups_select on public.competition_groups;
create policy competition_groups_select on public.competition_groups
  for select to authenticated
  using (public.is_admin() or public.has_permission('competitions'));

-- ================================================================ triggers
-- A paper in a stage belongs to the stage's year, whatever its date.
create or replace function public.competition_fill_year()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.stage_id is not null then
    select year_id into new.year_id
      from public.competition_stages where id = new.stage_id;
  elsif tg_op = 'INSERT' then
    new.year_id := coalesce(new.year_id, public.competition_year_for(new.week_date));
  elsif new.week_date is distinct from old.week_date then
    new.year_id := coalesce(public.competition_year_for(new.week_date), new.year_id);
  end if;
  return new;
end;
$$;

drop trigger if exists competitions_fill_year on public.competitions;
create trigger competitions_fill_year
  before insert or update of week_date, stage_id on public.competitions
  for each row execute function public.competition_fill_year();

-- A whole year's papers are added at once: no notice for each of them.
create or replace function public.notify_competition_added()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.stage_id is not null then
    return new;
  end if;
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select id, 'competition_added', 'مسابقة جديدة 🏆',
         new.title || ' — ' || to_char(new.week_date, 'YYYY-MM-DD'),
         new.id
  from public.profiles
  where public.profile_has_permission(profiles, 'competitions');
  return new;
exception when others then
  return new;
end;
$$;

-- ================================================================ reading
-- [p_cap] limits the mark counts: the version only cares whether a paper has
-- any, or every mark entered would refuse the next save.
create or replace function public.competition_setup_body(p_year uuid, p_cap int)
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with papers as (
    select c.stage_id, c.week_date,
           jsonb_build_object(
             'id', c.id, 'title', c.title, 'maxMark', c.max_mark,
             'weekDate', c.week_date,
             'marks', least(p_cap, (select count(*) from public.competition_marks m
                                     where m.competition_id = c.id))) as paper
      from public.competitions c
     where c.year_id = p_year
  )
  select jsonb_build_object(
    'groups', coalesce(
      (select jsonb_agg(jsonb_build_object('id', g.id, 'name', g.name,
                'levels', jsonb_build_object('first', g.first_pct,
                  'second', g.second_pct, 'third', g.third_pct),
                'stages', coalesce(
                  (select jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name,
                            'papers', coalesce(
                              (select jsonb_agg(p.paper order by p.week_date)
                                 from papers p where p.stage_id = s.id), '[]'::jsonb))
                          order by s.position)
                     from public.competition_stages s where s.group_id = g.id),
                  '[]'::jsonb))
              order by g.position)
         from public.competition_groups g where g.year_id = p_year),
      '[]'::jsonb),
    'unstaged', coalesce(
      (select jsonb_agg(p.paper order by p.week_date)
         from papers p where p.stage_id is null), '[]'::jsonb));
$$;

create or replace function public.competition_setup(p_year uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not coalesce(public.is_admin() or public.has_permission('competitions'), false) then
    raise exception 'مش مسموح لك بالمسابقات' using errcode = '42501';
  end if;
  return public.competition_setup_body(p_year, 1000000)
    || jsonb_build_object('version', md5(public.competition_setup_body(p_year, 1)::text));
end;
$$;

-- ================================================================ saving
-- Saves the groups, their levels, stages and papers as [p_setup] lists them,
-- in order. Without an id = new; what is left out is removed.
-- Papers outside the stages stay as they are unless a stage lists them.
create or replace function public.save_competition_setup(
  p_year uuid, p_version text, p_setup jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_groups jsonb;
  v_stages jsonb;
  v_papers jsonb;
begin
  if not coalesce(public.is_admin() or public.has_permission('competitions'), false) then
    raise exception 'مش مسموح لك بالمسابقات' using errcode = '42501';
  end if;
  -- One save at a time, and no first mark while it runs.
  perform 1 from public.attendance_years where id = p_year for no key update;
  if not found then
    raise exception 'السنة مش موجودة' using errcode = 'P0002';
  end if;
  perform 1 from public.competitions where year_id = p_year for update;
  if p_version is distinct from (public.competition_setup(p_year) ->> 'version') then
    raise exception 'حد تاني عدّل المسابقات. افتح الصفحة تاني' using errcode = 'PT409';
  end if;

  -- The lists as rows, with an id for each new one.
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', coalesce(g.value ->> 'id', gen_random_uuid()::text),
           'new', g.value ->> 'id' is null,
           'position', g.ordinality,
           'name', btrim(g.value ->> 'name'),
           'first', g.value #> '{levels,first}',
           'second', g.value #> '{levels,second}',
           'third', g.value #> '{levels,third}',
           'stages', coalesce(g.value -> 'stages', '[]'::jsonb))), '[]'::jsonb)
    into v_groups
    from jsonb_array_elements(coalesce(p_setup -> 'groups', '[]'::jsonb))
         with ordinality g;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', coalesce(s.value ->> 'id', gen_random_uuid()::text),
           'new', s.value ->> 'id' is null,
           'group_id', g ->> 'id',
           'position', (g ->> 'position')::int * 100 + s.ordinality,
           'name', btrim(s.value ->> 'name'),
           'papers', coalesce(s.value -> 'papers', '[]'::jsonb))), '[]'::jsonb)
    into v_stages
    from jsonb_array_elements(v_groups) g,
         jsonb_array_elements(g -> 'stages') with ordinality s;

  select coalesce(jsonb_agg(jsonb_build_object(
           'id', coalesce(p.value ->> 'id', gen_random_uuid()::text),
           'new', p.value ->> 'id' is null,
           'stage_id', s ->> 'id',
           'position', (s ->> 'position')::int * 1000 + p.ordinality,
           'title', btrim(p.value ->> 'title'),
           'max_mark', p.value -> 'maxMark',
           'week_date', p.value ->> 'weekDate')), '[]'::jsonb)
    into v_papers
    from jsonb_array_elements(v_stages) s,
         jsonb_array_elements(s -> 'papers') with ordinality p;

  -- ── checks ──────────────────────────────────────────────────────────────
  if exists (select 1 from jsonb_array_elements(v_groups) g
              where coalesce(g ->> 'name', '') = '') then
    raise exception 'اكتب اسم المسابقة' using errcode = '23514';
  end if;
  if exists (select 1 from jsonb_array_elements(v_stages) s
              where coalesce(s ->> 'name', '') = '') then
    raise exception 'اكتب اسم المرحلة' using errcode = '23514';
  end if;
  if exists (select 1 from jsonb_array_elements(v_papers) p
              where coalesce(p ->> 'title', '') = '') then
    raise exception 'اكتب اسم الورقة' using errcode = '23514';
  end if;
  if exists (select 1 from jsonb_array_elements(v_papers) p
              where not coalesce((p ->> 'max_mark')::int between 1 and 100, false)) then
    raise exception 'الدرجة النهائية لازم تبقى من 1 لـ 100' using errcode = '23514';
  end if;
  if (select count(*) <> count(distinct g ->> 'id') from jsonb_array_elements(v_groups) g)
     or (select count(*) <> count(distinct s ->> 'id') from jsonb_array_elements(v_stages) s)
     or (select count(*) <> count(distinct p ->> 'id') from jsonb_array_elements(v_papers) p) then
    raise exception 'ورقة أو مرحلة متكررة' using errcode = '23514';
  end if;
  if exists (select 1 from jsonb_array_elements(v_groups) g
              where not (g ->> 'new')::boolean and not exists (
                select 1 from public.competition_groups x
                 where x.id = (g ->> 'id')::uuid and x.year_id = p_year))
     or exists (select 1 from jsonb_array_elements(v_stages) s
              where not (s ->> 'new')::boolean and not exists (
                select 1 from public.competition_stages x
                 where x.id = (s ->> 'id')::uuid and x.year_id = p_year))
     or exists (select 1 from jsonb_array_elements(v_papers) p
              where not (p ->> 'new')::boolean and not exists (
                select 1 from public.competitions x
                 where x.id = (p ->> 'id')::uuid and x.year_id = p_year)) then
    raise exception 'الورقة أو المرحلة مش موجودة' using errcode = 'P0002';
  end if;
  if exists (
    select 1 from public.competitions c
     where c.year_id = p_year
       and exists (select 1 from public.competition_marks m where m.competition_id = c.id)
       and ((c.stage_id is not null and not exists (
               select 1 from jsonb_array_elements(v_papers) p
                where (p ->> 'id')::uuid = c.id))
            or exists (
               select 1 from jsonb_array_elements(v_papers) p
                where (p ->> 'id')::uuid = c.id
                  and (p ->> 'week_date')::date is distinct from c.week_date))
  ) then
    raise exception 'الورقة اللي ليها درجات ماينفعش تتنقل أو تتحذف' using errcode = '23514';
  end if;
  if exists (
    select 1 from jsonb_array_elements(v_papers) p
     where p ->> 'week_date' is null
        or (extract(isodow from (p ->> 'week_date')::date) <> 6 and not exists (
              select 1 from public.competition_marks m
               where m.competition_id = (p ->> 'id')::uuid))
  ) then
    raise exception 'الورقة لازم تبقى يوم سبت' using errcode = '23514';
  end if;
  if exists (
    select 1 from (
      select (p ->> 'week_date')::date as day,
             lag((p ->> 'week_date')::date) over (order by (p ->> 'position')::int) as before
        from jsonb_array_elements(v_papers) p) d
     where d.day <= d.before
  ) then
    raise exception 'تواريخ الأوراق لازم تبقى بالترتيب' using errcode = '23514';
  end if;
  if exists (
    select 1 from jsonb_array_elements(v_groups) g
     where not coalesce(100 >= (g ->> 'first')::int
                        and (g ->> 'first')::int > (g ->> 'second')::int
                        and (g ->> 'second')::int > (g ->> 'third')::int
                        and (g ->> 'third')::int >= 1, false)
  ) then
    raise exception 'نسب المستويات لازم تبقى بالترتيب من 1 لـ 100' using errcode = '23514';
  end if;

  -- ── writing ─────────────────────────────────────────────────────────────
  -- What goes first, then what moves (all at once), then what is new: nothing
  -- ever lands on a place still taken.
  delete from public.competitions c
   where c.year_id = p_year and c.stage_id is not null
     and not exists (select 1 from jsonb_array_elements(v_papers) p
                      where (p ->> 'id')::uuid = c.id);
  delete from public.competition_stages x
   where x.year_id = p_year
     and not exists (select 1 from jsonb_array_elements(v_stages) s
                      where (s ->> 'id')::uuid = x.id);

  delete from public.competition_groups x
   where x.year_id = p_year
     and not exists (select 1 from jsonb_array_elements(v_groups) g
                      where (g ->> 'id')::uuid = x.id);

  update public.competition_groups x
     set name = g ->> 'name', position = (g ->> 'position')::smallint,
         first_pct = (g ->> 'first')::smallint,
         second_pct = (g ->> 'second')::smallint,
         third_pct = (g ->> 'third')::smallint
    from jsonb_array_elements(v_groups) g
   where x.id = (g ->> 'id')::uuid;
  insert into public.competition_groups
         (id, year_id, position, name, first_pct, second_pct, third_pct)
  select (g ->> 'id')::uuid, p_year, (g ->> 'position')::smallint, g ->> 'name',
         (g ->> 'first')::smallint, (g ->> 'second')::smallint,
         (g ->> 'third')::smallint
    from jsonb_array_elements(v_groups) g
   where (g ->> 'new')::boolean;

  update public.competition_stages x
     set name = s ->> 'name', position = (s ->> 'position')::smallint,
         group_id = (s ->> 'group_id')::uuid
    from jsonb_array_elements(v_stages) s
   where x.id = (s ->> 'id')::uuid;
  insert into public.competition_stages (id, year_id, group_id, position, name)
  select (s ->> 'id')::uuid, p_year, (s ->> 'group_id')::uuid,
         (s ->> 'position')::smallint, s ->> 'name'
    from jsonb_array_elements(v_stages) s
   where (s ->> 'new')::boolean;

  update public.competitions c
     set title = p ->> 'title', max_mark = (p ->> 'max_mark')::smallint,
         week_date = (p ->> 'week_date')::date, stage_id = (p ->> 'stage_id')::uuid
    from jsonb_array_elements(v_papers) p
   where c.id = (p ->> 'id')::uuid
     and (c.title, c.max_mark, c.week_date, c.stage_id) is distinct from
         (p ->> 'title', (p ->> 'max_mark')::smallint,
          (p ->> 'week_date')::date, (p ->> 'stage_id')::uuid);
  insert into public.competitions
         (id, title, max_mark, week_date, stage_id, year_id, created_by)
  select (p ->> 'id')::uuid, p ->> 'title', (p ->> 'max_mark')::smallint,
         (p ->> 'week_date')::date, (p ->> 'stage_id')::uuid, p_year, auth.uid()
    from jsonb_array_elements(v_papers) p
   where (p ->> 'new')::boolean;

  return public.competition_setup(p_year);
end;
$$;

-- ================================================================ moving
-- Moves papers without marks, all at once: [{id, from, to}]. «from» is the
-- date the person saw; another one means somebody moved it meanwhile.
create or replace function public.move_competitions(p_year uuid, p_moves jsonb)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not coalesce(public.is_admin() or public.has_permission('competitions'), false) then
    raise exception 'مش مسموح لك بالمسابقات' using errcode = '42501';
  end if;
  perform 1 from public.attendance_years where id = p_year for no key update;
  perform 1 from public.competitions where year_id = p_year for update;

  if exists (
    select 1 from jsonb_array_elements(p_moves) m
     where not exists (
       select 1 from public.competitions c
        where c.id = (m ->> 'id')::uuid and c.year_id = p_year
          and c.stage_id is not null and c.week_date = (m ->> 'from')::date)
  ) then
    raise exception 'حد تاني عدّل المسابقات. افتح الصفحة تاني' using errcode = 'PT409';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_moves) m
      join public.competition_marks k on k.competition_id = (m ->> 'id')::uuid
  ) then
    raise exception 'الورقة اللي ليها درجات ماينفعش تتنقل أو تتحذف' using errcode = '23514';
  end if;
  if exists (
    select 1 from jsonb_array_elements(p_moves) m
     where extract(isodow from (m ->> 'to')::date) is distinct from 6
  ) then
    raise exception 'الورقة لازم تبقى يوم سبت' using errcode = '23514';
  end if;

  update public.competitions c
     set week_date = (m ->> 'to')::date
    from jsonb_array_elements(p_moves) m
   where c.id = (m ->> 'id')::uuid;

  if exists (
    select 1
      from public.competitions a
      join public.competition_stages sa on sa.id = a.stage_id
      join public.competition_stages sb
        on sb.year_id = sa.year_id and sb.position > sa.position
      join public.competitions b on b.stage_id = sb.id
     where sa.year_id = p_year and a.week_date > b.week_date
  ) then
    raise exception 'تواريخ الأوراق لازم تبقى بالترتيب' using errcode = '23514';
  end if;
end;
$$;

-- ================================================================ deleting
-- Deletes a group with its stages and papers. [p_marks] is how many marks the
-- person was told will go; only the admin deletes a group that has any.
create or replace function public.delete_competition_group(
  p_group uuid, p_version text, p_marks int)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_year  uuid;
  v_marks int;
begin
  if not coalesce(public.is_admin() or public.has_permission('competitions'), false) then
    raise exception 'مش مسموح لك بالمسابقات' using errcode = '42501';
  end if;
  select year_id into v_year from public.competition_groups where id = p_group;
  if not found then
    raise exception 'المسابقة مش موجودة' using errcode = 'P0002';
  end if;
  perform 1 from public.attendance_years where id = v_year for no key update;
  perform 1 from public.competitions where year_id = v_year for update;
  select count(*) into v_marks
    from public.competition_marks m
    join public.competitions c on c.id = m.competition_id
    join public.competition_stages s on s.id = c.stage_id
   where s.group_id = p_group;
  if v_marks <> p_marks
     or p_version is distinct from (public.competition_setup(v_year) ->> 'version') then
    raise exception 'حد تاني عدّل المسابقات. افتح الصفحة تاني' using errcode = 'PT409';
  end if;
  if v_marks > 0 and not coalesce(public.is_admin(), false) then
    raise exception 'المسابقة اللي ليها درجات أمين الخدمة بس يحذفها' using errcode = '42501';
  end if;
  delete from public.competitions c
   using public.competition_stages s
   where s.id = c.stage_id and s.group_id = p_group;
  delete from public.competition_groups where id = p_group;
end;
$$;

-- ================================================================ grants
revoke all on function public.competition_setup_body(uuid, int) from public, anon, authenticated;
revoke all on function public.competition_setup(uuid) from public, anon;
revoke all on function public.save_competition_setup(uuid, text, jsonb) from public, anon;
revoke all on function public.move_competitions(uuid, jsonb) from public, anon;
revoke all on function public.delete_competition_group(uuid, text, int) from public, anon;
grant execute on function public.delete_competition_group(uuid, text, int) to authenticated;
grant execute on function public.competition_setup(uuid) to authenticated;
grant execute on function public.save_competition_setup(uuid, text, jsonb) to authenticated;
grant execute on function public.move_competitions(uuid, jsonb) to authenticated;
