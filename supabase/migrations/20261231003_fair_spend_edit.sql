-- معارض الطايو: a recorded use can be changed while the معرض is open, by whoever
-- recorded it or a manager (the same people and the same day as «إلغاء»). The
-- balances are computed from the uses, so every «معاه» follows by itself. The
-- row remembers who changed it last and when, shown as «اتعدّل · name».

-- No foreign key to profiles: a second one would make the app's
-- `recorder:profiles(...)` ambiguous for phones not updated yet. The name comes
-- through the `editor` relationship below instead.
alter table public.tayio_spends add column if not exists edited_by uuid;
alter table public.tayio_spends add column if not exists edited_at timestamptz;

comment on column public.tayio_spends.edited_by is
  'Who last changed the amount; null when it was never changed.';

-- `editor(full_name)` in a select: the profile of whoever changed it.
create or replace function public.editor(public.tayio_spends)
returns setof public.profiles
rows 1
language sql
stable
set search_path = public, pg_temp
as $$
  select p.* from public.profiles p where p.id = $1.edited_by;
$$;

revoke all on function public.editor(public.tayio_spends) from public, anon;
grant execute on function public.editor(public.tayio_spends) to authenticated;

-- A new amount for a use. Lowering it always fits; raising it can't pass what
-- the child would have without this use. A retry with the same amount does
-- nothing.
create or replace function public.update_fair_spend(p_spend uuid, p_amount integer)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_spend public.tayio_spends;
  v_year  uuid;
  v_avail integer;
begin
  select * into v_spend from public.tayio_spends where id = p_spend;
  if not found then
    raise exception 'الاستخدام ده اتلغى';
  end if;
  if not (public.can_manage_fairs()
          or (v_spend.recorded_by = auth.uid() and public.auth_role() is not null)) then
    raise exception 'مالكش صلاحية تعمل ده' using errcode = '42501';
  end if;
  if not public.fair_is_open(v_spend.fair_id) then
    raise exception 'المعرض مش مفتوح';
  end if;
  if p_amount is null or p_amount <= 0 then
    raise exception 'اكتب رقم أكبر من صفر';
  end if;

  -- Locking the child queues this behind a recording for them at the same time.
  perform 1 from public.children where id = v_spend.child_id for update;
  select * into v_spend from public.tayio_spends where id = p_spend for update;
  if not found then
    raise exception 'الاستخدام ده اتلغى';
  end if;
  if p_amount = v_spend.amount then
    return;
  end if;

  if p_amount > v_spend.amount then
    -- What they'd have without this use: the row is taken out to count it and
    -- put back below; an error undoes both.
    delete from public.tayio_spends where id = p_spend;
    select year_id into v_year from public.tayio_fairs where id = v_spend.fair_id;
    select b.available into v_avail
      from public.fair_balances(v_year, null, v_spend.child_id) b
     where b.fair_id = v_spend.fair_id;
    v_avail := coalesce(v_avail, 0);
    if p_amount > v_avail then
      raise exception 'معاه % بس', v_avail;
    end if;
    insert into public.tayio_spends
      (id, fair_id, child_id, class_id, amount, recorded_by, created_at,
       edited_by, edited_at)
    values
      (v_spend.id, v_spend.fair_id, v_spend.child_id, v_spend.class_id, p_amount,
       v_spend.recorded_by, v_spend.created_at, auth.uid(), now());
  else
    update public.tayio_spends
       set amount = p_amount, edited_by = auth.uid(), edited_at = now()
     where id = p_spend;
  end if;
end;
$$;

revoke all on function public.update_fair_spend(uuid, integer) from public, anon;
grant execute on function public.update_fair_spend(uuid, integer) to authenticated;

notify pgrst, 'reload schema';
