-- Rules for the competition marks.
--  * Whoever enters marks may correct or remove any mark; the mark keeps the
--    last person who saved it. (Before, only the admin could touch a mark
--    someone else gave, so saving a whole paper stopped halfway.)
--  * A mark is never above the paper's full mark.
--  * A paper always has a year, and a mark remembers the child's class: the
--    classes are renamed at «قفل السنة».
-- App versions already installed send none of this; the database fills it.

-- ================================================================ who
alter policy competition_marks_update on public.competition_marks
  using (public.is_admin() or public.has_permission('competitions'))
  with check (
    public.is_admin()
    or (public.has_permission('competitions') and marked_by = auth.uid())
  );

alter policy competition_marks_delete on public.competition_marks
  using (public.is_admin() or public.has_permission('competitions'));

-- ================================================================ marks
alter table public.competition_marks add column if not exists class_name text;

create or replace function public.competition_mark_check()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_max smallint;
begin
  select max_mark into v_max from public.competitions
   where id = new.competition_id;
  if new.mark > v_max then
    raise exception 'الدرجة أكبر من درجة المسابقة (%)', v_max
      using errcode = '23514';
  end if;
  if tg_op = 'INSERT' then
    select c.name into new.class_name
      from public.children ch
      join public.classes c on c.id = ch.class_id
     where ch.id = new.child_id;
  end if;
  return new;
end;
$$;

drop trigger if exists competition_marks_check on public.competition_marks;
create trigger competition_marks_check
  before insert or update of mark, competition_id on public.competition_marks
  for each row execute function public.competition_mark_check();

-- ================================================================ papers
create or replace function public.competition_max_check()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.max_mark < old.max_mark and exists (
    select 1 from public.competition_marks
     where competition_id = new.id and mark > new.max_mark
  ) then
    raise exception 'فيه درجات أكبر من %. عدّلها الأول', new.max_mark
      using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists competitions_max_check on public.competitions;
create trigger competitions_max_check
  before update of max_mark on public.competitions
  for each row execute function public.competition_max_check();

-- The year holding this date, else the current one.
create or replace function public.competition_year_for(p_date date)
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select id from public.attendance_years
   where p_date between start_date and end_date or is_current
   order by (p_date between start_date and end_date) desc, is_current desc
   limit 1;
$$;

create or replace function public.competition_fill_year()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    new.year_id := coalesce(new.year_id, public.competition_year_for(new.week_date));
  elsif new.week_date is distinct from old.week_date then
    new.year_id := coalesce(public.competition_year_for(new.week_date), new.year_id);
  end if;
  return new;
end;
$$;

drop trigger if exists competitions_fill_year on public.competitions;
create trigger competitions_fill_year
  before insert or update of week_date on public.competitions
  for each row execute function public.competition_fill_year();

revoke all on function public.competition_mark_check() from public, anon, authenticated;
revoke all on function public.competition_max_check() from public, anon, authenticated;
revoke all on function public.competition_fill_year() from public, anon, authenticated;
revoke all on function public.competition_year_for(date) from public, anon, authenticated;

-- ================================================================ rows already there
update public.competitions
   set year_id = public.competition_year_for(week_date)
 where year_id is null;

update public.competition_marks m
   set class_name = c.name
  from public.children ch
  join public.classes c on c.id = ch.class_id
 where ch.id = m.child_id and m.class_name is null;
