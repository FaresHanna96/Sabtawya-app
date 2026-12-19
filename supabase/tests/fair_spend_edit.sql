-- Checks 20261231003 (تعديل a recorded use) on DEV: needs an active admin, the
-- current year, and a child with at least 20 طايو this year. It always ends with
-- an error, so everything it did is rolled back: «ALL CHECKS PASSED» means it passed.
do $$
declare
  v_admin  uuid;
  v_mine   uuid := gen_random_uuid();  -- serves the child's class, records
  v_other  uuid := gen_random_uuid();  -- serves the same class, didn't record
  v_u      uuid;
  v_year   uuid;
  v_start  date;
  v_class  uuid;
  v_child  uuid;
  v_fair   uuid;
  v_spend  uuid;
  v_avail  int;
  v_before int;
  v_msg    text;
  v_row    public.tayio_spends;
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id, start_date into v_year, v_start
    from public.attendance_years where is_current;
  assert v_admin is not null and v_year is not null, 'needs an admin and a current year';

  assert has_function_privilege('authenticated',
    'public.update_fair_spend(uuid, integer)', 'execute'), 'app can''t call update_fair_spend';
  assert not has_function_privilege('anon',
    'public.update_fair_spend(uuid, integer)', 'execute'), 'anon can call update_fair_spend';

  select ch.id, ch.class_id into v_child, v_class
    from public.children ch
   where ch.is_active
     and (select l.game_points from public.class_leaderboard(v_year, ch.class_id) l
           where l.child_id = ch.id) >= 20
   limit 1;
  assert v_child is not null, 'needs a child with 20 طايو';

  foreach v_u in array array[v_mine, v_other] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
    insert into public.class_servants (class_id, servant_id) values (v_class, v_u);
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_mine, v_other);

  -- One معرض, open today (the Saturday rule is off for this).
  delete from public.tayio_fairs where year_id = v_year;
  alter table public.tayio_fairs disable trigger tayio_fairs_check_range;
  insert into public.tayio_fairs (year_id, name, starts_on, ends_on, open_days, created_by)
  values (v_year, 'معرض اختبار', v_start, v_today, array[v_today], v_admin)
  returning id into v_fair;
  assert public.fair_is_open(v_fair), 'the معرض is not open';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  select available into v_before from public.child_wallet(v_year, v_child);
  v_spend := public.record_fair_spend(v_fair, v_child, 10);

  -- Lowered: the difference comes back, and it says who changed it.
  perform public.update_fair_spend(v_spend, 4);
  select available into v_avail from public.child_wallet(v_year, v_child);
  assert v_avail = v_before - 4, format('lowered: %s, wanted %s', v_avail, v_before - 4);
  select * into v_row from public.tayio_spends where id = v_spend;
  assert v_row.amount = 4 and v_row.edited_by = v_mine and v_row.edited_at is not null,
    'not marked as changed';
  assert v_row.recorded_by = v_mine, 'recorder lost';

  -- Raised up to everything they have, never more.
  perform public.update_fair_spend(v_spend, v_before);
  select available into v_avail from public.child_wallet(v_year, v_child);
  assert v_avail = 0, format('raised to all: %s left', v_avail);
  v_msg := null;
  begin
    perform public.update_fair_spend(v_spend, v_before + 1);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = format('معاه %s بس', v_before), 'too much: ' || coalesce(v_msg, 'accepted');
  select * into v_row from public.tayio_spends where id = v_spend;
  assert v_row.amount = v_before, 'a refused raise changed it';
  assert (select count(*) from public.tayio_spends where fair_id = v_fair) = 1,
    'a raise left two rows';

  -- The same amount again: nothing changes.
  perform public.update_fair_spend(v_spend, v_before);

  v_msg := null;
  begin
    perform public.update_fair_spend(v_spend, 0);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'اكتب رقم أكبر من صفر', 'zero: ' || coalesce(v_msg, 'accepted');

  -- Another servant of the class can't change someone else's use; the admin can.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_other, 'role', 'authenticated')::text, true);
  v_msg := null;
  begin
    perform public.update_fair_spend(v_spend, 1);
  exception when insufficient_privilege then v_msg := 'denied';
  end;
  assert v_msg = 'denied', 'changed someone else''s use';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.update_fair_spend(v_spend, 2);
  select * into v_row from public.tayio_spends where id = v_spend;
  assert v_row.amount = 2 and v_row.edited_by = v_admin, 'admin could not change it';

  -- The editor relationship finds the admin's profile.
  assert (select e.id from public.editor(v_row) e) = v_admin, 'editor() missing';

  -- After the معرض's day: no change.
  update public.tayio_fairs set open_days = array[v_today - 7] where id = v_fair;
  v_msg := null;
  begin
    perform public.update_fair_spend(v_spend, 3);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'المعرض مش مفتوح', 'finished: ' || coalesce(v_msg, 'accepted');

  -- A use that was cancelled meanwhile.
  update public.tayio_fairs set open_days = array[v_today] where id = v_fair;
  perform public.cancel_fair_spend(v_spend);
  v_msg := null;
  begin
    perform public.update_fair_spend(v_spend, 3);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'الاستخدام ده اتلغى', 'cancelled: ' || coalesce(v_msg, 'accepted');

  alter table public.tayio_fairs enable trigger tayio_fairs_check_range;
  raise exception 'ALL CHECKS PASSED';
end;
$$;
