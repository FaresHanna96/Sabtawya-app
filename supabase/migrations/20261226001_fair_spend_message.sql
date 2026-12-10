-- «سجل الاستخدام» was renamed in the app. The message points at the معرض's
-- page instead of a button, so it fits every version. Nothing else changes.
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
      raise exception 'اتسجّل % طايو خلاص. راجعه من صفحة المعرض.', v_saved.amount;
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
  select b.available into v_avail
    from public.fair_balances(v_year, null, p_child) b where b.fair_id = p_fair;
  v_avail := coalesce(v_avail, 0);
  if p_amount > v_avail then
    raise exception 'معاه % بس', v_avail;
  end if;

  insert into public.tayio_spends (id, fair_id, child_id, class_id, amount, recorded_by)
  values (v_id, p_fair, p_child, v_class, p_amount, auth.uid());
  return v_id;
end;
$$;
