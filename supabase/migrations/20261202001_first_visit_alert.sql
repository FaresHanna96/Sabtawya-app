-- «أول مرة يحضر، اتصل بأهله»: when a child's first-ever attendance is saved, the
-- servants of that class get a bell entry (pushed by notifications_push).
--
-- A trigger, not a call from the app, so attendance saved offline and synced
-- later alerts too. "First time" is the child's first row with any of the four
-- marks, in any year.
--
--   * first_visit_alerts remembers the child, so unticking and ticking again,
--     or two servants saving, alerts once;
--   * a Saturday older than two weeks never alerts (back-filling history);
--   * every servant of the class is told, the one who saved too: the call to
--     the family is theirs to make.

create table if not exists public.first_visit_alerts (
  child_id   uuid primary key references public.children (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- Internal bookkeeping: no policy, nobody reads it through the API.
alter table public.first_visit_alerts enable row level security;
revoke all on public.first_visit_alerts from anon, authenticated;

create or replace function public.notify_first_visit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  v_class  uuid;
  v_date   date;
  v_child  public.children;
  v_class_name text;
  v_new    integer;
begin
  select s.class_id, s.session_date into v_class, v_date
  from public.attendance_sessions s
  where s.id = new.session_id and not s.children_off;
  if v_class is null or v_date < v_today - 14 or v_date > v_today then
    return new;
  end if;

  -- Present on any other Saturday: not the first time.
  if exists (
    select 1 from public.attendance_records r
    where r.child_id = new.child_id
      and r.session_id <> new.session_id
      and (r.sunday_school or r.vespers or r.mass or r.confession)
  ) then
    return new;
  end if;

  select * into v_child from public.children c
  where c.id = new.child_id and c.is_active;
  if v_child.id is null then
    return new;
  end if;

  insert into public.first_visit_alerts (child_id)
  values (new.child_id)
  on conflict do nothing;
  get diagnostics v_new = row_count;
  if v_new = 0 then
    return new;
  end if;

  select name into v_class_name from public.classes where id = v_class;

  -- The app reads the child's name as the body up to ' (فصل '.
  insert into public.notifications (user_id, kind, title, body, ref_id, child_id)
  select cs.servant_id,
         'first_visit',
         case when v_child.gender::text = 'girl'
              then 'أول مرة تحضر، اتصل بأهلها'
              else 'أول مرة يحضر، اتصل بأهله' end,
         v_child.full_name || ' (فصل ' || coalesce(v_class_name, '') || ')',
         v_class,
         v_child.id
  from public.class_servants cs
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
  where cs.class_id = v_class;

  return new;
exception when others then
  -- An alert never fails a save.
  return new;
end;
$$;

revoke all on function public.notify_first_visit() from public, anon, authenticated;

drop trigger if exists attendance_first_visit on public.attendance_records;
create trigger attendance_first_visit
  after insert or update on public.attendance_records
  for each row
  when (new.sunday_school or new.vespers or new.mass or new.confession)
  execute function public.notify_first_visit();
