-- معارض الطايو: a معرض is held for a range of days in one academic year. Children
-- spend their طايو there (only the amount is recorded) or just come. The طايو
-- itself stays calculated; spends are kept apart so levels and rankings never drop.
-- Managers: the admin, a خادم عام, and a خادم given «إدارة معارض الطايو».

-- ================================================================ permission
alter table public.profiles drop constraint if exists profiles_permissions_valid;
alter table public.profiles add constraint profiles_permissions_valid check (
  permissions <@ array['view_all_classes', 'attendance_all', 'competitions',
                       'events_all', 'events_create', 'tayio_fairs']::text[]
  and (not (permissions && array['attendance_all', 'competitions',
                                 'events_all', 'tayio_fairs']::text[])
       or 'view_all_classes' = any (permissions))
);

create or replace function public.notify_permissions_added()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.notifications (user_id, kind, title, body)
  select new.id, 'permission_' || p.key, 'صلاحية جديدة 🔑',
         p.body || '. ربنا يبارك خدمتك'
  from (values
    (1, 'view_all_classes',
        'بقيت تقدر تشوف كل الفصول والمخدومين والحضور والتقارير'),
    (2, 'attendance_all', 'بقيت تقدر تسجّل حضور أي فصل'),
    (3, 'competitions', 'بقيت تقدر تضيف المسابقات وتسجّل درجاتها'),
    (4, 'events_all', 'بقيت تقدر تسجّل حجز ودفع أي مخدوم في الرحلات'),
    (5, 'events_create', 'بقيت تقدر تضيف رحلة أو نشاط جديد'),
    (6, 'tayio_fairs', 'بقيت تقدر تعمل معارض الطايو وتديرها')
  ) as p(n, key, body)
  where p.key = any (new.permissions)
    and not (p.key = any (old.permissions))
  order by p.n;
  return new;
exception when others then
  return new;
end;
$$;

-- has_permission() already says yes for an active خادم عام.
create or replace function public.can_manage_fairs()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.is_admin() or public.has_permission('tayio_fairs');
$$;

revoke all on function public.can_manage_fairs() from public, anon;
grant execute on function public.can_manage_fairs() to authenticated;

-- ================================================================ tables
create table if not exists public.tayio_fairs (
  id         uuid primary key default gen_random_uuid(),
  year_id    uuid not null references public.attendance_years (id) on delete cascade,
  name       text not null check (length(btrim(name)) > 0),
  starts_on  date not null,
  ends_on    date not null,
  -- Closed early by a manager; clearing it reopens the معرض.
  closed_at  timestamptz,
  created_by uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  constraint tayio_fairs_range check (starts_on <= ends_on)
);
create index if not exists tayio_fairs_year_idx on public.tayio_fairs (year_id, starts_on);

create table if not exists public.tayio_spends (
  id          uuid primary key default gen_random_uuid(),
  fair_id     uuid not null references public.tayio_fairs (id) on delete cascade,
  child_id    uuid not null references public.children (id) on delete cascade,
  -- The child's class when it was recorded (children move up at «قفل السنة»).
  class_id    uuid references public.classes (id) on delete set null,
  amount      integer not null check (amount > 0),
  recorded_by uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now()
);
create index if not exists tayio_spends_fair_idx on public.tayio_spends (fair_id);
create index if not exists tayio_spends_child_idx on public.tayio_spends (child_id);

create table if not exists public.tayio_fair_visits (
  fair_id    uuid not null references public.tayio_fairs (id) on delete cascade,
  child_id   uuid not null references public.children (id) on delete cascade,
  class_id   uuid references public.classes (id) on delete set null,
  marked_by  uuid references public.profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (fair_id, child_id)
);
create index if not exists tayio_fair_visits_child_idx on public.tayio_fair_visits (child_id);

-- Open: today (Cairo) in the range and not closed early.
create or replace function public.fair_is_open(p_fair uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce((
    select f.closed_at is null
       and (now() at time zone 'Africa/Cairo')::date between f.starts_on and f.ends_on
      from public.tayio_fairs f where f.id = p_fair), false);
$$;

revoke all on function public.fair_is_open(uuid) from public, anon;
grant execute on function public.fair_is_open(uuid) to authenticated;

-- ================================================================ range rules
-- Inside its year, no overlap with another معرض of that year, and around every
-- spend and visit already recorded. The year row is locked so two saves at once
-- can't both slip in.
create or replace function public.tayio_fairs_check_range()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_year  public.attendance_years;
  v_other public.tayio_fairs;
begin
  select * into v_year from public.attendance_years where id = new.year_id for update;
  if new.starts_on < v_year.start_date or new.ends_on > v_year.end_date then
    raise exception 'المعرض لازم يكون جوه السنة (% ← %)',
      v_year.start_date, v_year.end_date;
  end if;

  select * into v_other from public.tayio_fairs f
   where f.year_id = new.year_id and f.id <> new.id
     and f.starts_on <= new.ends_on and new.starts_on <= f.ends_on
   limit 1;
  if found then
    raise exception 'الفترة دي داخلة في «%» (% ← %)',
      v_other.name, v_other.starts_on, v_other.ends_on;
  end if;

  if tg_op = 'UPDATE' and exists (
       select 1 from (
         select (s.created_at at time zone 'Africa/Cairo')::date as d
           from public.tayio_spends s where s.fair_id = new.id
         union all
         select (v.created_at at time zone 'Africa/Cairo')::date
           from public.tayio_fair_visits v where v.fair_id = new.id) x
        where x.d < new.starts_on or x.d > new.ends_on) then
    raise exception 'فيه صرف متسجّل برا الفترة دي';
  end if;
  return new;
end;
$$;

drop trigger if exists tayio_fairs_check_range on public.tayio_fairs;
create trigger tayio_fairs_check_range
  before insert or update of year_id, starts_on, ends_on on public.tayio_fairs
  for each row execute function public.tayio_fairs_check_range();

-- ================================================================ access
alter table public.tayio_fairs enable row level security;
alter table public.tayio_spends enable row level security;
alter table public.tayio_fair_visits enable row level security;

revoke all on public.tayio_fairs, public.tayio_spends, public.tayio_fair_visits from anon;
grant select, insert, update, delete on public.tayio_fairs to authenticated;
grant select on public.tayio_spends, public.tayio_fair_visits to authenticated;

drop policy if exists tayio_fairs_select on public.tayio_fairs;
create policy tayio_fairs_select on public.tayio_fairs
  for select to authenticated using (public.auth_role() is not null);

drop policy if exists tayio_fairs_insert on public.tayio_fairs;
create policy tayio_fairs_insert on public.tayio_fairs
  for insert to authenticated
  with check (public.can_manage_fairs() and created_by = auth.uid());

drop policy if exists tayio_fairs_update on public.tayio_fairs;
create policy tayio_fairs_update on public.tayio_fairs
  for update to authenticated
  -- The admin, or whoever created it (while they still may).
  using (public.is_admin() or (public.can_manage_fairs() and created_by = auth.uid()))
  with check (public.is_admin() or (public.can_manage_fairs() and created_by = auth.uid()));

drop policy if exists tayio_fairs_delete on public.tayio_fairs;
create policy tayio_fairs_delete on public.tayio_fairs
  for delete to authenticated
  using (public.is_admin() or (public.can_manage_fairs() and created_by = auth.uid()));

-- What a servant may read follows the children they may read.
drop policy if exists tayio_spends_select on public.tayio_spends;
create policy tayio_spends_select on public.tayio_spends
  for select to authenticated
  using (public.is_admin() or public.serves_class(class_id)
    or public.has_permission('view_all_classes')
    or exists (select 1 from public.children c
                where c.id = child_id and public.serves_class(c.class_id)));

drop policy if exists tayio_fair_visits_select on public.tayio_fair_visits;
create policy tayio_fair_visits_select on public.tayio_fair_visits
  for select to authenticated
  using (public.is_admin() or public.serves_class(class_id)
    or public.has_permission('view_all_classes')
    or exists (select 1 from public.children c
                where c.id = child_id and public.serves_class(c.class_id)));
