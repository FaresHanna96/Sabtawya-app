-- تاريخ جدول السبت: who had each job on every past Saturday. So the history
-- stays, a deleted job is only hidden.

alter table public.duty_roles
  add column if not exists is_active boolean not null default true;

drop policy if exists duty_roles_delete on public.duty_roles;
revoke delete on public.duty_roles from authenticated;

-- Takes the job off the roster from today; past Saturdays keep it.
create or replace function public.delete_duty_role(p_role uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'only the admin edits the roster' using errcode = '42501';
  end if;
  update public.duty_roles set is_active = false where id = p_role;
  delete from public.duty_assignments
  where role_id = p_role
    and session_date >= (now() at time zone 'Africa/Cairo')::date;
end;
$$;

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

  for v_role in select id from public.duty_roles where is_active loop
    perform public.duty_fill_role(v_role.id, greatest(v_until, coalesce(
      (select max(session_date) from public.duty_assignments
        where role_id = v_role.id), v_until)));
  end loop;

  select count(*) into v_count from public.duty_assignments
  where session_date between public.duty_next_day(v_weekday) and v_until;
  return v_count;
end;
$$;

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
        where r.is_active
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

-- Past Saturdays, newest first, in the shape of duty_board.
create or replace function public.duty_history(p_limit integer default 52)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles where id = auth.uid() and is_active) then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'date', d.day,
      'is_break', false,
      'jobs', (
        select jsonb_agg(jsonb_build_object(
          'role_id', r.id,
          'role', r.name,
          'class_name', c.name,
          'servant_id', a.servant_id,
          'servant', p.full_name,
          'turn_servant_id', a.turn_servant_id,
          'edited', a.edited_by is not null
        ) order by r.sort, r.created_at, r.name)
        from public.duty_assignments a
        join public.duty_roles r on r.id = a.role_id
        left join public.classes c on c.id = r.class_id
        left join public.profiles p on p.id = a.servant_id
        where a.session_date = d.day
      )
    ) order by d.day desc)
    from (
      select distinct session_date as day
      from public.duty_assignments x
      where x.session_date < (now() at time zone 'Africa/Cairo')::date
        -- A day turned into إجازة after it was filled had no jobs.
        and not exists (
          select 1 from public.lesson_breaks b where b.break_date = x.session_date)
      order by day desc
      limit greatest(1, least(p_limit, 200))
    ) d
  ), '[]'::jsonb);
end;
$$;

revoke all on function public.delete_duty_role(uuid), public.duty_history(integer)
  from public, anon;
grant execute on function public.delete_duty_role(uuid), public.duty_history(integer)
  to authenticated;
