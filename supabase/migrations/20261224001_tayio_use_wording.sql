-- معارض الطايو: the messages say «استخدم» instead of «صرف», as the app does.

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
    raise exception 'فيه طايو متسجّل برا الفترة دي';
  end if;
  return new;
end;
$$;

create or replace function public.record_fair_spend(
  p_fair uuid, p_child uuid, p_amount integer, p_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_class uuid;
  v_year  uuid;
  v_avail integer;
  v_id    uuid := coalesce(p_id, gen_random_uuid());
  v_saved public.tayio_spends;
begin
  -- Locking the child queues two recordings for them at once.
  select class_id into v_class from public.children where id = p_child for update;
  if not found or not public.fair_records_for(v_class) then
    raise exception 'مالكش صلاحية تعمل ده' using errcode = '42501';
  end if;
  select * into v_saved from public.tayio_spends
   where id = v_id and recorded_by = auth.uid()
     and fair_id = p_fair and child_id = p_child;
  if found then
    if v_saved.amount <> p_amount then
      raise exception 'اتسجّل % طايو خلاص. راجع «سجل الاستخدام».', v_saved.amount;
    end if;
    return v_id;
  end if;
  if not public.fair_is_open(p_fair) then
    raise exception 'المعرض مش مفتوح';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'اكتب رقم أكبر من صفر';
  end if;
  select year_id into v_year from public.tayio_fairs where id = p_fair;
  select available into v_avail from public.child_wallet(v_year, p_child);
  v_avail := coalesce(v_avail, 0);
  if p_amount > v_avail then
    raise exception 'معاه % بس', v_avail;
  end if;

  insert into public.tayio_spends (id, fair_id, child_id, class_id, amount, recorded_by)
  values (v_id, p_fair, p_child, v_class, p_amount, auth.uid());
  return v_id;
end;
$$;
