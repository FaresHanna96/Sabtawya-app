-- صلاحيات إضافية: أمين الخدمة may switch some of a خادم عام's rights on for a
-- خادم, who keeps their class. A خادم عام holds all of them. Editing another
-- class's children, photos, visits and health notes stays closed:
-- can_access_class() is not changed.

alter table public.profiles
  add column if not exists permissions text[] not null default '{}';

alter table public.profiles drop constraint if exists profiles_permissions_valid;
alter table public.profiles add constraint profiles_permissions_valid check (
  permissions <@ array['view_all_classes', 'attendance_all',
                       'competitions', 'events_all']::text[]
  and (cardinality(permissions) = 0
       or 'view_all_classes' = any (permissions))
);

-- Whether one account holds a switch (for picking who is told what).
create or replace function public.profile_has_permission(
  p public.profiles, p_key text)
returns boolean
language sql
immutable
set search_path = public, pg_temp
as $$
  select coalesce(
    (p).is_active
    and ((p).role = 'general_servant'
         or ((p).role = 'servant' and p_key = any ((p).permissions))),
    false);
$$;

-- The same for the signed-in account (for row level security).
create or replace function public.has_permission(p_key text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (select public.profile_has_permission(p, p_key)
       from public.profiles p
      where p.id = auth.uid()),
    false);
$$;

revoke all on function public.profile_has_permission(public.profiles, text)
  from public, anon;
revoke all on function public.has_permission(text) from public, anon;
grant execute on function public.has_permission(text) to authenticated;

-- Only a خادم holds switches: any other role clears them.
create or replace function public.profiles_permissions_clear()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if new.role <> 'servant' then
    new.permissions := '{}';
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_permissions_clear on public.profiles;
create trigger profiles_permissions_clear
  before insert or update on public.profiles
  for each row execute function public.profiles_permissions_clear();

-- Only the admin changes the switches.
create or replace function public.profiles_guard()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if public.is_admin() or auth.uid() is null then
    return new;
  end if;

  if new.role is distinct from old.role then
    raise exception 'غير مصرح لك بتغيير الصلاحية' using errcode = '42501';
  end if;

  if new.is_active is distinct from old.is_active then
    raise exception 'غير مصرح لك بتغيير حالة التنشيط' using errcode = '42501';
  end if;

  if new.rejected_at is distinct from old.rejected_at
     or new.rejected_by is distinct from old.rejected_by then
    raise exception 'غير مصرح لك بمراجعة طلبات الانضمام' using errcode = '42501';
  end if;

  if new.is_hidden is distinct from old.is_hidden then
    raise exception 'غير مصرح لك بإخفاء الحساب' using errcode = '42501';
  end if;

  if new.permissions is distinct from old.permissions then
    raise exception 'غير مصرح لك بتغيير الصلاحية' using errcode = '42501';
  end if;

  return new;
end;
$$;

-- ── see every class ──────────────────────────────────────────────────────
alter policy classes_select on public.classes
  using (public.is_admin() or public.serves_class(id) or public.has_permission('view_all_classes'));

alter policy children_select on public.children
  using (public.is_admin() or public.serves_class(class_id) or public.has_permission('view_all_classes'));

alter policy attendance_sessions_select on public.attendance_sessions
  using (public.is_admin() or public.serves_class(class_id) or public.has_permission('view_all_classes'));

alter policy attendance_records_select on public.attendance_records
  using (public.is_admin() or public.has_permission('view_all_classes') or exists (
    select 1 from public.attendance_sessions s
    where s.id = attendance_records.session_id
      and public.serves_class(s.class_id)
  ));

-- ── take attendance for every class ──────────────────────────────────────
alter policy attendance_sessions_insert on public.attendance_sessions
  with check (public.can_access_class(class_id) or public.has_permission('attendance_all'));

alter policy attendance_sessions_update on public.attendance_sessions
  using (public.can_access_class(class_id) or public.has_permission('attendance_all'))
  with check (public.can_access_class(class_id) or public.has_permission('attendance_all'));

alter policy attendance_records_insert on public.attendance_records
  with check (public.has_permission('attendance_all') or exists (
    select 1 from public.attendance_sessions s
    where s.id = attendance_records.session_id
      and public.can_access_class(s.class_id)
  ));

alter policy attendance_records_update on public.attendance_records
  using (public.has_permission('attendance_all') or exists (
    select 1 from public.attendance_sessions s
    where s.id = attendance_records.session_id
      and public.can_access_class(s.class_id)
  ))
  with check (public.has_permission('attendance_all') or exists (
    select 1 from public.attendance_sessions s
    where s.id = attendance_records.session_id
      and public.can_access_class(s.class_id)
  ));

-- ── competitions ─────────────────────────────────────────────────────────
alter policy competitions_select on public.competitions
  using (public.is_admin() or public.has_permission('competitions'));

alter policy competitions_insert on public.competitions
  with check (public.is_admin() or public.has_permission('competitions'));

alter policy competitions_update on public.competitions
  using (public.is_admin() or public.has_permission('competitions'));

alter policy competition_marks_select on public.competition_marks
  using (public.is_admin() or public.has_permission('competitions'));

alter policy competition_marks_upsert on public.competition_marks
  with check (public.is_admin() or public.has_permission('competitions'));

alter policy competition_marks_update on public.competition_marks
  using (public.is_admin() or (public.has_permission('competitions') and marked_by = auth.uid()));

alter policy competition_marks_delete on public.competition_marks
  using (public.is_admin() or (public.has_permission('competitions') and marked_by = auth.uid()));

-- ── trips of every class ─────────────────────────────────────────────────
alter policy ep_select on public.event_payments
  using (public.is_admin() or public.has_permission('events_all') or exists (
    select 1 from public.children ch
    where ch.id = event_payments.child_id
      and public.serves_class(ch.class_id)
  ));

alter policy ep_insert on public.event_payments
  with check (public.is_admin() or public.has_permission('events_all') or exists (
    select 1 from public.children ch
    where ch.id = event_payments.child_id
      and public.serves_class(ch.class_id)
  ));

alter policy er_select on public.event_reservations
  using (public.is_admin() or public.has_permission('events_all') or exists (
    select 1 from public.children ch
    where ch.id = event_reservations.child_id
      and public.serves_class(ch.class_id)
  ));

alter policy er_insert on public.event_reservations
  with check (public.is_admin() or public.has_permission('events_all') or exists (
    select 1 from public.children ch
    where ch.id = event_reservations.child_id
      and public.serves_class(ch.class_id)
  ));

-- ── functions: the live ones, with the general servant test replaced ─────

CREATE OR REPLACE FUNCTION public.check_absence_alerts(p_session_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_class  uuid;
  v_year   uuid;
  v_date   date;
  v_latest date;
  v_levels integer[];
  v_actor  uuid := auth.uid();
  v_class_name text;
  v_sent   integer := 0;
  v_new    integer;
  r        record;
begin
  select s.class_id, s.year_id, s.session_date
    into v_class, v_year, v_date
  from public.attendance_sessions s
  where s.id = p_session_id;
  if v_class is null then
    return 0;
  end if;
  -- A Saturday with no lesson never raises an absence alert.
  if exists (select 1 from public.attendance_sessions s
             where s.id = p_session_id and s.children_off) then
    return 0;
  end if;
  if not (public.can_access_class(v_class) or public.has_permission('attendance_all')) then
    return 0;
  end if;

  -- Only the newest taken Saturday of the class.
  select max(s.session_date) into v_latest
  from public.attendance_sessions s
  where s.class_id = v_class
    and s.session_date <= current_date
    and not s.children_off
    and exists (select 1 from public.attendance_records rec where rec.session_id = s.id);
  if v_latest is distinct from v_date then
    return 0;
  end if;

  select array_agg(distinct trim(x)::integer)
    into v_levels
  from public.app_config c, unnest(string_to_array(c.value, ',')) x
  where c.key = 'absence_alert_levels' and trim(x) ~ '^\d{1,2}$';
  if v_levels is null or cardinality(v_levels) = 0 then
    v_levels := array[2, 3];
  end if;

  select name into v_class_name from public.classes where id = v_class;

  for r in
    select s.child_id, s.child_name, s.absent_streak
    from public.v_child_attendance_streak s
    where s.class_id = v_class
      and s.year_id = v_year
      and s.absent_streak = any (v_levels)
  loop
    insert into public.absence_alerts (child_id, year_id, level, last_absent_date)
    values (r.child_id, v_year, r.absent_streak, v_date)
    on conflict do nothing;
    get diagnostics v_new = row_count;
    if v_new = 0 then
      continue;
    end if;

    insert into public.notifications (user_id, kind, title, body, ref_id, child_id)
    select cs.servant_id,
           'absence_child',
           'وحشنا ' || r.child_name,
           r.child_name || ' غاب ' ||
             case when r.absent_streak = 2 then 'سبتين'
                  else r.absent_streak || ' سبوت' end ||
             ' ورا بعض (فصل ' || coalesce(v_class_name, '') || '). كلّمه واطمن عليه ❤️',
           v_class,
           r.child_id
    from public.class_servants cs
    join public.profiles p
      on p.id = cs.servant_id and p.is_active and not p.is_hidden
    where cs.class_id = v_class
      and cs.servant_id is distinct from v_actor;
    v_sent := v_sent + 1;
  end loop;

  return v_sent;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.class_health(p_year uuid)
 RETURNS TABLE(class_id uuid, class_name text, servants_count integer, active_children integer, held integer, taken integer, taken_late integer, present_pct numeric, prep_expected integer, prep_submitted integer, prep_accepted integer, absent_2plus integer, absent_followed integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
#variable_conflict use_column
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
begin
  if public.auth_role() is null then
    raise exception 'sign in to read class health' using errcode = '42501';
  end if;

  return query
  with sess as (
    select s.id, s.class_id, s.session_date,
           exists (select 1 from public.lesson_breaks b
                   where b.break_date = s.session_date and not (b.kind = 'activity' and b.attendance_taken)) as is_break,
           (select min(r.created_at) from public.attendance_records r
             where r.session_id = s.id) as first_saved
    from public.attendance_sessions s
    where s.year_id = p_year
      and s.session_date <= v_today
  ),
  counted as (
    select * from sess where not is_break
  ),
  marks as (
    select s.class_id,
           count(r.id)                                 as marked,
           count(r.id) filter (where r.score > 0)      as present
    from counted s
    join public.attendance_records r on r.session_id = s.id
    group by s.class_id
  ),
  servants as (
    select cs.class_id, array_agg(cs.servant_id) as ids
    from public.class_servants cs
    join public.profiles p on p.id = cs.servant_id and p.is_active and not p.is_hidden
    group by cs.class_id
  ),
  preps as (
    select s.class_id,
           -- Only an accepted prep counts.
           count(*) filter (where lp.status = 'accepted')  as submitted,
           count(*) filter (where lp.status = 'accepted')  as accepted
    from counted s
    join public.servant_lesson_preps lp on lp.session_id = s.id
    join servants sv on sv.class_id = s.class_id and lp.servant_id = any (sv.ids)
    group by s.class_id
  ),
  absent as (
    select st.class_id,
           count(*) as runs,
           count(*) filter (where exists (
             select 1 from public.child_visit_logs v
             where v.child_id = st.child_id
               and v.visit_date >= coalesce(st.last_present_date, date '1900-01-01')
           )) as followed
    from public.v_child_attendance_streak st
    where st.year_id = p_year and st.absent_streak >= 2
    group by st.class_id
  )
  select
    c.id,
    c.name,
    coalesce(cardinality(sv.ids), 0)::int,
    (select count(*) from public.children ch
      where ch.class_id = c.id and ch.is_active)::int,
    (select count(*) from counted k where k.class_id = c.id)::int,
    (select count(*) from counted k
      where k.class_id = c.id and k.first_saved is not null)::int,
    (select count(*) from counted k
      where k.class_id = c.id
        and (k.first_saved at time zone 'Africa/Cairo')::date > k.session_date + 1)::int,
    case when coalesce(m.marked, 0) = 0 then null
         else round(100.0 * m.present / m.marked, 1) end,
    (coalesce(cardinality(sv.ids), 0)
      * (select count(*) from counted k
          where k.class_id = c.id and not k.is_break))::int,
    coalesce(pr.submitted, 0)::int,
    coalesce(pr.accepted, 0)::int,
    coalesce(a.runs, 0)::int,
    coalesce(a.followed, 0)::int
  from public.classes c
  left join servants sv on sv.class_id = c.id
  left join marks    m  on m.class_id  = c.id
  left join preps    pr on pr.class_id = c.id
  left join absent   a  on a.class_id  = c.id
  where c.is_active
    and (public.is_admin() or public.has_permission('view_all_classes')
         or public.serves_class(c.id))
  order by c.sort_order, c.name;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.notify_absence_followup(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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

  create temporary table if not exists _absent (
    class_id uuid, absent bigint, names text[]
  ) on commit drop;
  truncate _absent;

  insert into _absent
  select s.class_id,
         count(*),
         (array_agg(s.child_name order by s.absent_streak desc, s.child_name))[1:3]
  from public.v_child_attendance_streak s
  where s.year_id = v_year and s.absent_streak >= 1
    -- Attendance was taken for the class that Saturday, and the day counts
    -- (the same rule as the view).
    and exists (
      select 1 from public.attendance_sessions ses
      where ses.class_id = s.class_id and ses.year_id = v_year
        and ses.session_date = v_day
        and exists (select 1 from public.attendance_records rec where rec.session_id = ses.id)
        and not exists (
          select 1 from public.lesson_breaks b
          where b.break_date = ses.session_date
            and not (b.kind = 'activity' and b.attendance_taken))
    )
  group by s.class_id;

  -- A servant: each class of theirs with absent children.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         'فصل ' || cl.name || ': ' ||
           case when a.absent = 1 then 'مخدوم واحد غايب'
                when a.absent = 2 then 'مخدومين غايبين'
                when a.absent <= 10 then a.absent || ' مخدومين غايبين'
                else a.absent || ' مخدوم غايبين'
           end || ' ' || v_when || ' (' || array_to_string(a.names, '، ') ||
           case when a.absent > 3 then ' وغيرهم' else '' end || '). نطمن عليهم الأسبوع ده.',
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join _absent a on a.class_id = cl.id
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  where not exists (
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
  cross join (select coalesce(sum(absent), 0) as absent from _absent) t
  where p.is_active and not p.is_hidden
    and (p.role = 'admin'
         or public.profile_has_permission(p, 'view_all_classes'))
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
$function$
;

CREATE OR REPLACE FUNCTION public.notify_missing_child_info(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_sent  integer := 0;
  v_part  integer;
begin
  if not p_force and (extract(isodow from v_now) <> 6 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  create temporary table if not exists _gaps (
    class_id uuid, no_birth bigint, short_name bigint, any_gap bigint
  ) on commit drop;
  truncate _gaps;

  insert into _gaps
  select class_id,
         count(*) filter (where no_birth),
         count(*) filter (where short_name),
         count(*) filter (where any_gap)
  from (
    select c.class_id,
           c.birth_date is null as no_birth,
           public.person_name_parts(c.full_name, c.gender) < 3 as short_name,
           (c.birth_date is null
            or public.person_name_parts(c.full_name, c.gender) < 3
            or (coalesce(btrim(c.mobile), '') = ''
                and coalesce(btrim(c.mother_mobile), '') = ''
                and coalesce(btrim(c.father_mobile), '') = '')
            or coalesce(btrim(c.mother_name), '') = ''
            or coalesce(btrim(c.father_name), '') = ''
            or coalesce(btrim(c.confession_father), '') = ''
            or coalesce(btrim(c.school), '') = ''
            or coalesce(btrim(c.address), '') = '') as any_gap
    from public.children c
    where c.is_active
  ) g
  group by class_id;

  -- A servant: their own class.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'missing_info',
         'فيه بيانات ناقصة 📝',
         'فصل ' || cl.name || ': ' ||
           case when g.no_birth > 0
             then g.no_birth || ' مخدوم ناقص تاريخ الميلاد' ||
                  case when g.any_gap > g.no_birth
                       then ' و' || (g.any_gap - g.no_birth) || ' ناقص بيانات تانية'
                       else '' end
             else g.any_gap || ' مخدوم ناقص بيانات'
           end ||
           case when g.short_name > 0
             then ' (منهم ' || g.short_name || ' محتاج الاسم ثلاثي)'
             else '' end || '. يلا نكمّلها النهارده.',
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join _gaps g on g.class_id = cl.id and g.any_gap > 0
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  where not exists (
    select 1 from public.notifications n
    where n.user_id = cs.servant_id and n.kind = 'missing_info'
      and (n.created_at at time zone 'Africa/Cairo')::date = v_today
  );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  -- An admin or the general servant: the whole service.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id,
         'missing_info',
         'فيه بيانات ناقصة 📝',
         'في الخدمة ' ||
           case when t.no_birth > 0
             then t.no_birth || ' مخدوم ناقص تاريخ الميلاد' ||
                  case when t.any_gap > t.no_birth
                       then ' و' || (t.any_gap - t.no_birth) || ' ناقص بيانات تانية'
                       else '' end
             else t.any_gap || ' مخدوم ناقص بيانات'
           end ||
           case when t.short_name > 0
             then ' (منهم ' || t.short_name || ' محتاج الاسم ثلاثي)'
             else '' end || '. يلا نكمّلها النهارده.',
         null
  from public.profiles p
  cross join (
    select coalesce(sum(no_birth), 0) as no_birth,
           coalesce(sum(short_name), 0) as short_name,
           coalesce(sum(any_gap), 0) as any_gap
    from _gaps
  ) t
  where p.is_active and not p.is_hidden
    and (p.role = 'admin'
         or public.profile_has_permission(p, 'view_all_classes'))
    and t.any_gap > 0
    and not exists (
      select 1 from public.notifications n
      where n.user_id = p.id and n.kind = 'missing_info'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  return v_sent;
end;
$function$
;

CREATE OR REPLACE FUNCTION public.notify_competition_added()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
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
$function$
;

CREATE OR REPLACE FUNCTION public.notify_servant_birthdays()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
  v_year  int  := extract(year from v_today);
  v_leap  boolean := (v_year % 4 = 0 and v_year % 100 <> 0) or v_year % 400 = 0;
begin
  insert into public.notifications (user_id, kind, title, body)
  select s.id, 'birthdays', 'عيد ميلاد النهارده 🎂',
         concat_ws(E'\n',
           case when kids.names is not null then 'المخدومين: ' || kids.names end,
           case when peers.names is not null then 'الخدام: ' || peers.names end,
           'متنساش تعيّد عليهم')
  from public.profiles s
  left join lateral (
    select string_agg(ch.full_name, '، ' order by ch.full_name) as names
    from public.children ch
    where ch.is_active and ch.birth_date is not null
      and (public.profile_has_permission(s, 'view_all_classes')
           or ch.class_id in (select class_id from public.class_servants where servant_id = s.id))
      and (
        (extract(month from ch.birth_date) = extract(month from v_today)
         and extract(day from ch.birth_date) = extract(day from v_today))
        or (not v_leap and extract(month from ch.birth_date) = 2
            and extract(day from ch.birth_date) = 29
            and extract(month from v_today) = 2 and extract(day from v_today) = 28)
      )
  ) kids on true
  left join lateral (
    select string_agg(o.full_name, '، ' order by o.full_name) as names
    from public.profiles o
    where o.is_active and o.id <> s.id
      and o.role in ('servant', 'general_servant') and o.birth_date is not null
      and (
        (extract(month from o.birth_date) = extract(month from v_today)
         and extract(day from o.birth_date) = extract(day from v_today))
        or (not v_leap and extract(month from o.birth_date) = 2
            and extract(day from o.birth_date) = 29
            and extract(month from v_today) = 2 and extract(day from v_today) = 28)
      )
  ) peers on true
  where s.is_active and s.role in ('servant', 'general_servant')
    and (kids.names is not null or peers.names is not null)
    and not exists (
      select 1 from public.notifications n
      where n.user_id = s.id and n.kind = 'birthdays'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
end;
$function$
;

CREATE OR REPLACE FUNCTION public.notify_lesson_edited()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'lesson_changed',
         'اتعدّل درس صف ' || new.grade,
         'درس ' || public.lesson_slot_label(new.coptic_month, new.week)
           || ' لصف ' || new.grade || ' بقى: ' || new.title
           || case when new.page is not null then ' (ص ' || new.page || ')' else '' end,
         new.id
  from public.profiles p
  where p.is_active and not p.is_hidden
    and (
      public.profile_has_permission(p, 'view_all_classes')
      or (p.role = 'servant' and exists (
            select 1
            from public.class_servants cs
            join public.classes c on c.id = cs.class_id and c.is_active
            where cs.servant_id = p.id
              and substring(c.name from '^\s*([3-6])') = new.grade::text))
    );
  return new;
exception when others then
  return new;
end;
$function$
;
