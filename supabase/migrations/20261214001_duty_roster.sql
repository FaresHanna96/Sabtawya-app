-- جدول مهام السبت: each job goes round its servants in turn. Everyone reads the
-- roster; only أمين الخدمة changes it. No covers or swaps: to stand someone in,
-- the admin changes the name on that Saturday.

create table if not exists public.duty_roles (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (btrim(name) <> ''),
  -- null: الخدمة كلها
  class_id   uuid references public.classes (id) on delete cascade,
  sort       integer not null default 0,
  created_at timestamptz not null default now()
);

-- Who goes round each job, in order.
create table if not exists public.duty_role_members (
  role_id    uuid not null references public.duty_roles (id) on delete cascade,
  servant_id uuid not null references public.profiles (id) on delete cascade,
  sort       integer not null,
  primary key (role_id, servant_id)
);

create table if not exists public.duty_assignments (
  id              uuid primary key default gen_random_uuid(),
  role_id         uuid not null references public.duty_roles (id) on delete cascade,
  session_date    date not null,
  servant_id      uuid not null references public.profiles (id) on delete cascade,
  -- Whose turn it was: the rotation goes on from here even when the name was
  -- changed by hand.
  turn_servant_id uuid references public.profiles (id) on delete set null,
  -- Set when the admin changed the name: filling again leaves it alone.
  edited_by       uuid references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  constraint duty_assignments_unique unique (role_id, session_date)
);

alter table public.duty_roles        enable row level security;
alter table public.duty_role_members enable row level security;
alter table public.duty_assignments  enable row level security;

drop policy if exists duty_roles_select on public.duty_roles;
create policy duty_roles_select on public.duty_roles
  for select to authenticated using (true);
drop policy if exists duty_roles_delete on public.duty_roles;
create policy duty_roles_delete on public.duty_roles
  for delete to authenticated using (public.is_admin());
drop policy if exists duty_role_members_select on public.duty_role_members;
create policy duty_role_members_select on public.duty_role_members
  for select to authenticated using (true);
drop policy if exists duty_assignments_select on public.duty_assignments;
create policy duty_assignments_select on public.duty_assignments
  for select to authenticated using (true);

-- Written through the functions below (and the admin deletes a job).
revoke all on public.duty_roles, public.duty_role_members, public.duty_assignments
  from anon, authenticated;
grant select on public.duty_roles, public.duty_role_members, public.duty_assignments
  to authenticated;
grant delete on public.duty_roles to authenticated;

-- The first attendance day today or later, in Cairo.
create or replace function public.duty_next_day(p_weekday integer)
returns date
language sql
stable
set search_path = public, pg_temp
as $$
  select t + ((p_weekday - extract(isodow from t)::integer + 7) % 7)
  from (select (now() at time zone 'Africa/Cairo')::date as t) x;
$$;

-- Fills one job from the next attendance day up to p_until. Days with no lesson
-- (إجازة / نشاط) get nobody and use up nobody's turn; a name changed by hand
-- stays.
create or replace function public.duty_fill_role(p_role uuid, p_until date)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_weekday integer;
  v_end     date;
  v_from    date;
  v_day     date;
  v_sort    integer;
  v_turn    uuid;
begin
  select session_weekday, end_date into v_weekday, v_end
  from public.attendance_years where is_current limit 1;
  if v_weekday is null then
    return;
  end if;
  v_from := public.duty_next_day(v_weekday);

  delete from public.duty_assignments
  where role_id = p_role and session_date >= v_from and edited_by is null;

  -- The latest turn before today of someone still in the job.
  select m.sort into v_sort
  from public.duty_assignments a
  join public.duty_role_members m
    on m.role_id = a.role_id and m.servant_id = a.turn_servant_id
  where a.role_id = p_role and a.session_date < v_from
  order by a.session_date desc
  limit 1;

  v_day := v_from;
  while v_day <= least(p_until, v_end) loop
    if not exists (select 1 from public.lesson_breaks where break_date = v_day) then
      select m.servant_id, m.sort into v_turn, v_sort
      from public.duty_role_members m
      join public.profiles p
        on p.id = m.servant_id and p.is_active and not p.is_hidden
      where m.role_id = p_role
      order by (m.sort > coalesce(v_sort, -1)) desc, m.sort
      limit 1;
      if not found then
        return;
      end if;
      insert into public.duty_assignments
        (role_id, session_date, servant_id, turn_servant_id)
      values (p_role, v_day, v_turn, v_turn)
      on conflict (role_id, session_date)
        do update set turn_servant_id = excluded.turn_servant_id;
    end if;
    v_day := v_day + 7;
  end loop;
end;
$$;

-- «املا الجدول»: the next p_weeks attendance days of the current year.
create or replace function public.generate_duty_roster(p_weeks integer default 8)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_weekday integer;
  v_until   date;
  v_role    record;
  v_count   integer;
begin
  if not public.is_admin() then
    raise exception 'only the admin edits the roster' using errcode = '42501';
  end if;
  select session_weekday into v_weekday
  from public.attendance_years where is_current limit 1;
  if v_weekday is null then
    raise exception 'مفيش سنة حضور حالية.' using errcode = 'P0001';
  end if;
  v_until := public.duty_next_day(v_weekday)
             + 7 * (greatest(1, least(p_weeks, 52)) - 1);

  for v_role in select id from public.duty_roles loop
    perform public.duty_fill_role(v_role.id, greatest(v_until, coalesce(
      (select max(session_date) from public.duty_assignments
        where role_id = v_role.id), v_until)));
  end loop;

  select count(*) into v_count from public.duty_assignments
  where session_date between public.duty_next_day(v_weekday) and v_until;
  return v_count;
end;
$$;

-- Adds (p_id null) or changes a job and the order of its servants. Days already
-- filled are filled again with the new order.
create or replace function public.save_duty_role(
  p_id          uuid,
  p_name        text,
  p_class_id    uuid,
  p_servant_ids uuid[]
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_id    uuid := p_id;
  v_until date;
begin
  if not public.is_admin() then
    raise exception 'only the admin edits the roster' using errcode = '42501';
  end if;
  if btrim(coalesce(p_name, '')) = '' then
    raise exception 'اكتب اسم المهمة.' using errcode = 'P0001';
  end if;

  if v_id is null then
    insert into public.duty_roles (name, class_id, sort)
    values (btrim(p_name), p_class_id,
            coalesce((select max(sort) + 1 from public.duty_roles), 0))
    returning id into v_id;
  else
    update public.duty_roles set name = btrim(p_name), class_id = p_class_id
    where id = v_id;
    if not found then
      raise exception 'المهمة دي اتمسحت.' using errcode = 'P0001';
    end if;
  end if;

  delete from public.duty_role_members where role_id = v_id;
  insert into public.duty_role_members (role_id, servant_id, sort)
  select v_id, s, min(i)::integer
  from unnest(coalesce(p_servant_ids, '{}')) with ordinality as t(s, i)
  group by s;

  select max(session_date) into v_until
  from public.duty_assignments where role_id = v_id;
  if v_until is not null then
    perform public.duty_fill_role(v_id, v_until);
  end if;
  return v_id;
end;
$$;

-- One job on one day, by hand. Choosing the person whose turn it is puts the
-- day back to normal.
create or replace function public.set_duty_servant(
  p_role    uuid,
  p_date    date,
  p_servant uuid
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'only the admin edits the roster' using errcode = '42501';
  end if;
  insert into public.duty_assignments (role_id, session_date, servant_id, edited_by)
  values (p_role, p_date, p_servant, auth.uid())
  on conflict (role_id, session_date) do update
    set servant_id = excluded.servant_id,
        edited_by = case
          when duty_assignments.turn_servant_id = excluded.servant_id then null
          else excluded.edited_by
        end;
end;
$$;

-- The next p_weeks attendance days with every job, and who has it (null when
-- not filled). Names come from here: a servant does not read other profiles.
create or replace function public.duty_board(p_weeks integer default 5)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_weekday integer;
  v_end     date;
  v_from    date;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id = auth.uid() and is_active) then
    raise exception 'not allowed' using errcode = '42501';
  end if;
  select session_weekday, end_date into v_weekday, v_end
  from public.attendance_years where is_current limit 1;
  if v_weekday is null then
    return '[]'::jsonb;
  end if;
  v_from := public.duty_next_day(v_weekday);

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'date', d.day,
      'is_break', b.break_date is not null,
      'jobs', case when b.break_date is not null then '[]'::jsonb else coalesce((
        select jsonb_agg(jsonb_build_object(
          'role_id', r.id,
          'role', r.name,
          'class_name', c.name,
          'servant_id', a.servant_id,
          'servant', p.full_name,
          'turn_servant_id', a.turn_servant_id,
          'edited', a.edited_by is not null
        ) order by r.sort, r.created_at, r.name)
        from public.duty_roles r
        left join public.classes c on c.id = r.class_id
        left join public.duty_assignments a
          on a.role_id = r.id and a.session_date = d.day
        left join public.profiles p on p.id = a.servant_id
      ), '[]'::jsonb) end
    ) order by d.day)
    from (
      select v_from + 7 * i as day
      from generate_series(0, greatest(1, least(p_weeks, 52)) - 1) as i
    ) d
    left join public.lesson_breaks b on b.break_date = d.day
    where d.day <= v_end
  ), '[]'::jsonb);
end;
$$;

-- A reminder to whoever has a job: Friday 19:00 Cairo about tomorrow, and
-- Saturday 09:00 about today. Nothing goes out when nobody is filled in.
create or replace function public.notify_duty(p_force boolean default false)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now  timestamp := now() at time zone 'Africa/Cairo';
  -- Saturday: about today. Any other day (Friday): about tomorrow.
  v_today boolean := extract(isodow from v_now) = 6;
  v_day  date;
  v_sent integer := 0;
begin
  if not p_force and not (
       (extract(isodow from v_now) = 5 and extract(hour from v_now) = 19)
    or (v_today and extract(hour from v_now) = 9)) then
    return 0;
  end if;
  v_day := v_now::date + case when v_today then 0 else 1 end;
  if exists (select 1 from public.lesson_breaks where break_date = v_day) then
    return 0;
  end if;

  insert into public.notifications (user_id, kind, title, body)
  select a.servant_id,
         'duty_reminder',
         case when v_today then 'النهارده عليك: ' else 'بكرة عليك: ' end
           || string_agg(r.name, '، ' order by r.sort, r.name),
         'السبت ' || extract(day from v_day)::integer || ' ' ||
         (array['يناير','فبراير','مارس','أبريل','مايو','يونيو','يوليو',
                'أغسطس','سبتمبر','أكتوبر','نوفمبر','ديسمبر']
         )[extract(month from v_day)::integer]
  from public.duty_assignments a
  join public.duty_roles r on r.id = a.role_id
  join public.profiles p
    on p.id = a.servant_id and p.is_active and not p.is_hidden
  where a.session_date = v_day
    and not exists (
      select 1 from public.notifications n
      where n.user_id = a.servant_id and n.kind = 'duty_reminder'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_now::date
    )
  group by a.servant_id;
  get diagnostics v_sent = row_count;
  return v_sent;
end;
$$;

revoke all on function public.duty_next_day(integer),
  public.duty_fill_role(uuid, date), public.notify_duty(boolean)
  from public, anon, authenticated;
revoke all on function public.generate_duty_roster(integer),
  public.save_duty_role(uuid, text, uuid, uuid[]),
  public.set_duty_servant(uuid, date, uuid), public.duty_board(integer)
  from public, anon;
grant execute on function public.generate_duty_roster(integer),
  public.save_duty_role(uuid, text, uuid, uuid[]),
  public.set_duty_servant(uuid, date, uuid), public.duty_board(integer)
  to authenticated;

select cron.unschedule('friday-duty-reminder')
where exists (select 1 from cron.job where jobname = 'friday-duty-reminder');
-- 16:00 and 17:00 UTC: whichever is 19:00 in Cairo (summer or winter time).
select cron.schedule('friday-duty-reminder', '0 16,17 * * 5',
  'select public.notify_duty()');

select cron.unschedule('saturday-duty-reminder')
where exists (select 1 from cron.job where jobname = 'saturday-duty-reminder');
-- 06:00 and 07:00 UTC: whichever is 09:00 in Cairo.
select cron.schedule('saturday-duty-reminder', '0 6,7 * * 6',
  'select public.notify_duty()');

-- The starting jobs; they have nobody until the admin adds servants.
insert into public.duty_roles (name, sort)
select name, sort
from (values ('الباب', 0), ('الصلاة الافتتاحية', 1), ('المنبر', 2),
             ('ترنيمة / لحن', 3), ('صلاة', 4)) as t(name, sort)
where not exists (select 1 from public.duty_roles);
