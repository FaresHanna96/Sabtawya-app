-- An إجازة or a نشاط ترفيهي now says why. إجازة: a Coptic feast or something typed.
-- نشاط ترفيهي: a party, a trip, a fun day, or something typed. The app asks for it; both columns stay optional so older app versions keep saving.
-- Every notice about the day names the reason.

alter table public.lesson_breaks
  add column if not exists reason text,
  add column if not exists reason_detail text;

alter table public.lesson_breaks
  drop constraint if exists lesson_breaks_reason_check;
alter table public.lesson_breaks
  add constraint lesson_breaks_reason_check
  check (reason in ('feast', 'trip', 'party', 'fun_day', 'other'));

alter table public.lesson_breaks
  drop constraint if exists lesson_breaks_reason_detail_check;
alter table public.lesson_breaks
  add constraint lesson_breaks_reason_detail_check
  check (char_length(reason_detail) <= 40);

-- A reason must fit the day: a feast is only an إجازة's; a party, a trip and a fun day
-- only a نشاط ترفيهي's (an older app can change the kind and leave the reason behind). A feast
-- or «other» needs its detail; the rest take none.
create or replace function public.lesson_breaks_tidy_reason()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.reason_detail := nullif(btrim(new.reason_detail), '');
  if (new.reason in ('feast', 'other') and new.reason_detail is null)
     or (new.reason = 'feast' and new.kind <> 'holiday')
     or (new.reason in ('trip', 'party', 'fun_day') and new.kind <> 'activity') then
    new.reason := null;
  end if;
  if new.reason is null or new.reason not in ('feast', 'other') then
    new.reason_detail := null;
  end if;
  return new;
end;
$$;

drop trigger if exists lesson_breaks_tidy_reason on public.lesson_breaks;
create trigger lesson_breaks_tidy_reason
  before insert or update on public.lesson_breaks
  for each row execute function public.lesson_breaks_tidy_reason();

-- «إجازة: عيد الصليب» — the same words the app shows.
create or replace function public.lesson_break_title(
  p_kind text, p_reason text, p_detail text
) returns text
language sql
immutable
as $$
  select case when p_kind = 'activity' then 'نشاط ترفيهي' else 'إجازة' end
    || coalesce(': ' || case p_reason
                           when 'trip' then 'رحلة'
                           when 'party' then 'حفلة'
                           when 'fun_day' then 'يوم ترفيهي'
                           else p_detail
                         end, '');
$$;

-- The three notices, as in 20261126006, with the title above.
create or replace function public.notify_lesson_break()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform public.notify_servants(
    'lesson_changed',
    public.lesson_break_title(new.kind, new.reason, new.reason_detail)
      || case when new.kind = 'activity' then ' 🎉' else ' 🏖️' end
      || ' يوم ' || to_char(new.break_date, 'YYYY-MM-DD'),
    public.lesson_break_summary(new.kind, new.shift, new.attendance_taken));
  return new;
exception when others then
  return new;
end;
$$;

create or replace function public.notify_lesson_break_changed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.notifications (user_id, kind, title, body)
  select p.id, 'lesson_changed',
         'حصل تغيير: '
           || public.lesson_break_title(new.kind, new.reason, new.reason_detail)
           || ' يوم ' || to_char(new.break_date, 'YYYY-MM-DD'),
         public.lesson_break_summary(new.kind, new.shift, new.attendance_taken)
  from public.profiles p
  where p.is_active and not p.is_hidden and p.role in ('servant', 'general_servant');
  return new;
exception when others then
  return new;
end;
$$;

drop trigger if exists lesson_breaks_notify_change on public.lesson_breaks;
create trigger lesson_breaks_notify_change
  after update of kind, shift, attendance_taken, reason, reason_detail
  on public.lesson_breaks
  for each row
  when ((old.kind, old.shift, old.attendance_taken, old.reason, old.reason_detail)
        is distinct from
        (new.kind, new.shift, new.attendance_taken, new.reason, new.reason_detail))
  execute function public.notify_lesson_break_changed();

create or replace function public.notify_lesson_prep(
  p_force boolean default false,
  p_today date default null
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now       timestamp := now() at time zone 'Africa/Cairo';
  v_today     date := coalesce(p_today, v_now::date);
  v_sat       date;
  v_year      int;
  v_newyear   date;
  v_start     date;
  v_weeks     int;
  v_lesson    int;
  v_month     int;
  v_week      int;
  v_sent      integer;
  v_break     public.lesson_breaks;
begin
  if not p_force and (extract(isodow from v_now) <> 5 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  v_sat := v_today + 1;
  if extract(isodow from v_sat) <> 6 then
    return 0;
  end if;
  -- Postponed or cancelled: no lesson tomorrow, so no prep reminder. The servants of
  -- the classes are told instead, once, so nobody comes in or prepares for nothing.
  select * into v_break from public.lesson_breaks b where b.break_date = v_sat;
  if found then
    insert into public.notifications (user_id, kind, title, body)
    select distinct cs.servant_id,
           'lesson_changed',
           case when v_break.shift then 'درس بكرة اتأجل' else 'مفيش درس بكرة' end,
           'بكرة ' || public.lesson_break_title(
               v_break.kind, v_break.reason, v_break.reason_detail)
             || '، يعني مفيش تحضير النهارده 😊' || E'\n'
             || public.lesson_break_summary(
                  v_break.kind, v_break.shift, v_break.attendance_taken)
    from public.class_servants cs
    join public.classes c on c.id = cs.class_id and c.is_active
    join public.profiles p on p.id = cs.servant_id and p.is_active and not p.is_hidden
    where not exists (
      select 1 from public.notifications n
      where n.user_id = cs.servant_id and n.kind = 'lesson_changed'
        and n.title = case when v_break.shift then 'درس بكرة اتأجل' else 'مفيش درس بكرة' end
        and n.created_at > now() - interval '20 hours'
    );
    get diagnostics v_sent = row_count;
    return v_sent;
  end if;

  v_year := extract(year from v_sat)::int;
  v_newyear := make_date(v_year, 9,
    case when (v_year + 1) % 4 = 0 and ((v_year + 1) % 100 <> 0 or (v_year + 1) % 400 = 0)
         then 12 else 11 end);
  if v_sat < v_newyear then
    v_year := v_year - 1;
    v_newyear := make_date(v_year, 9,
      case when (v_year + 1) % 4 = 0 and ((v_year + 1) % 100 <> 0 or (v_year + 1) % 400 = 0)
           then 12 else 11 end);
  end if;
  v_start := v_newyear;
  while extract(isodow from v_start) <> 6 loop
    v_start := v_start + 1;
  end loop;
  if v_sat < v_start then
    return 0;
  end if;

  v_weeks := (v_sat - v_start) / 7;
  v_lesson := v_weeks - (select count(*) from public.lesson_breaks b
                         where b.shift and b.break_date >= v_start and b.break_date < v_sat);
  if v_lesson < 0 or v_lesson >= 48 then
    return 0;
  end if;
  v_month := v_lesson / 4 + 1;
  v_week  := v_lesson % 4 + 1;

  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'lesson_prep_reminder',
         'حضّر درس بكرة 📖',
         'يلا نحضّر درس فصل ' || c.name || ': ' || l.title
           || case when l.page is not null then ' (ص ' || l.page || ')' else '' end
           || ' قبل خدمة بكرة. ربنا يبارك تعبك',
         c.id
  from public.classes c
  join public.lessons l
    on l.coptic_month = v_month and l.week = v_week
   and l.grade::text = substring(c.name from '^\s*([3-6])')
  join public.class_servants cs on cs.class_id = c.id
  join public.profiles p on p.id = cs.servant_id and p.is_active and not p.is_hidden
  where c.is_active
    and not exists (
      select 1
      from public.servant_lesson_preps sp
      join public.attendance_sessions s on s.id = sp.session_id
      where sp.servant_id = cs.servant_id and s.class_id = c.id and s.session_date = v_sat
    )
    and not exists (
      select 1 from public.notifications n
      where n.user_id = cs.servant_id and n.kind = 'lesson_prep_reminder'
        and n.ref_id = c.id
        and n.created_at > now() - interval '20 hours'
    );
  get diagnostics v_sent = row_count;
  return v_sent;
end;
$$;

revoke all on function public.lesson_breaks_tidy_reason(),
  public.lesson_break_title(text, text, text),
  public.notify_lesson_break(), public.notify_lesson_break_changed(),
  public.notify_lesson_prep(boolean, date)
  from public, anon, authenticated;
