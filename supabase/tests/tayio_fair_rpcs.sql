-- Checks 20261223002 and 20261225001 (معارض الطايو RPCs) on DEV: needs an active admin, the current
-- year, and a child with at least 20 طايو this year. It always ends with an error,
-- so everything it did is rolled back: «ALL CHECKS PASSED» means it passed.
do $$
declare
  v_admin  uuid;
  v_mine   uuid := gen_random_uuid();  -- serves the child's class
  v_other  uuid := gen_random_uuid();  -- serves another class
  v_gen    uuid := gen_random_uuid();  -- general servant
  v_mgr    uuid := gen_random_uuid();  -- servant with «إدارة معارض الطايو»
  v_u      uuid;
  v_year   uuid;
  v_class  uuid;
  v_class2 uuid;
  v_child  uuid;
  v_fair   uuid;
  v_spend  uuid;
  v_spend2 uuid;
  v_avail  int;
  v_board  int;
  v_denied boolean;
  v_row    record;
  v_n      int;
  v_msg    text;
  v_today  date := (now() at time zone 'Africa/Cairo')::date;
  v_start  date;
  v_end    date;
  v_mid    date;
  v_sat    date;  -- the first Saturday after today
  v_fair2  uuid;
  v_first  int;
  v_second int;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  select id, start_date, end_date into v_year, v_start, v_end
    from public.attendance_years where is_current;
  v_sat := v_today + 1 + ((6 - extract(isodow from v_today + 1)::int + 7) % 7);
  assert v_admin is not null and v_year is not null, 'needs an admin and a current year';

  -- The helpers that answer for any class are not callable from the app.
  assert not has_function_privilege('authenticated',
    'public.tayio_earned(uuid, uuid, uuid, date, date)', 'execute'), 'tayio_earned is open';
  assert not has_function_privilege('authenticated',
    'public.fair_sees_class(uuid)', 'execute'), 'fair_sees_class is open';
  assert not has_function_privilege('authenticated',
    'public.fair_records_for(uuid)', 'execute'), 'fair_records_for is open';
  assert not has_function_privilege('authenticated',
    'public.fair_balances(uuid, uuid, uuid)', 'execute'), 'fair_balances is open';

  -- A child with طايو, in a class, and another class.
  select ch.id, ch.class_id into v_child, v_class
    from public.children ch
   where ch.is_active
     and (select l.game_points from public.class_leaderboard(v_year, ch.class_id) l
           where l.child_id = ch.id) >= 20
   limit 1;
  assert v_child is not null, 'needs a child with 20 طايو';
  select id into v_class2 from public.classes where id <> v_class limit 1;
  select l.game_points into v_board from public.class_leaderboard(v_year, v_class) l
   where l.child_id = v_child;

  foreach v_u in array array[v_mine, v_other, v_gen, v_mgr] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_mine, v_other, v_mgr);
  update public.profiles set permissions = array['view_all_classes', 'tayio_fairs']
   where id = v_mgr;
  update public.profiles set is_active = true, role = 'general_servant' where id = v_gen;
  insert into public.class_servants (class_id, servant_id) values (v_class, v_mine);
  insert into public.class_servants (class_id, servant_id) values (v_class2, v_other);

  -- With no معرض nothing counts: no wallet and no «معاه».
  delete from public.tayio_fairs where year_id = v_year;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  assert not exists (select 1 from public.child_wallet(v_year, v_child)), 'wallet with no معرض';
  assert not exists (select 1 from public.fair_wallets(v_year, v_class)), '«معاه» with no معرض';

  -- ---- the days: Saturdays of the year, from the period's start, one معرض each.
  insert into public.tayio_fairs (year_id, name, starts_on, ends_on, open_days, created_by)
  values (v_year, 'معرض اختبار', v_start, v_today, array[v_sat], v_admin)
  returning id into v_fair;
  assert not public.fair_is_open(v_fair), 'open before its Saturday';
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 1);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'المعرض مش مفتوح', 'before the Saturday: ' || coalesce(v_msg, 'accepted');

  v_msg := null;
  begin
    update public.tayio_fairs set open_days = open_days || (v_sat + 1) where id = v_fair;
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'المعرض بيتعمل يوم سبت بس', 'Sunday: ' || coalesce(v_msg, 'accepted');
  v_msg := null;
  begin
    update public.tayio_fairs
       set open_days = open_days || (v_sat + 7 * ((v_end - v_sat) / 7 + 1)) where id = v_fair;
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg like 'يوم المعرض لازم يكون جوه السنة%', 'after the year: ' || coalesce(v_msg, 'accepted');
  v_msg := null;
  begin
    insert into public.tayio_fairs (year_id, name, starts_on, ends_on, open_days, created_by)
    values (v_year, 'تاني', v_today + 1, v_today + 2, array[v_sat], v_admin);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'السبت ده فيه «معرض اختبار»', 'same Saturday: ' || coalesce(v_msg, 'accepted');
  v_msg := null;
  begin
    insert into public.tayio_fairs (year_id, name, starts_on, ends_on, open_days, created_by)
    values (v_year, 'تاني', v_sat + 8, v_sat + 9, array[v_sat + 7], v_admin);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'يوم المعرض لازم يكون بعد بداية فترة الطايو',
    'before the period: ' || coalesce(v_msg, 'accepted');

  -- Opened again on another Saturday: both are kept, in order.
  update public.tayio_fairs set open_days = array[v_sat + 7] || open_days where id = v_fair;
  assert (select open_days from public.tayio_fairs where id = v_fair)
    = array[v_sat, v_sat + 7], 'opened again';

  -- An older phone sends no day: the last Saturday of the range.
  insert into public.tayio_fairs (year_id, name, starts_on, ends_on, created_by)
  values (v_year, 'قديم', v_sat + 8, v_sat + 15, v_admin) returning id into v_fair2;
  assert (select open_days from public.tayio_fairs where id = v_fair2)
    = array[v_sat + 14], 'default day';
  delete from public.tayio_fairs where id = v_fair2;

  -- From here the معرض is today, whatever the weekday these checks run on.
  alter table public.tayio_fairs disable trigger tayio_fairs_check_range;
  update public.tayio_fairs set open_days = array[v_today, v_sat] where id = v_fair;
  assert public.fair_is_open(v_fair), 'not open on its day';

  -- The wallet equals the leaderboard's طايو with nothing spent.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  select * into v_row from public.child_wallet(v_year, v_child);
  assert v_row.earned = v_board, format('wallet %s vs board %s', v_row.earned, v_board);
  assert v_row.spent = 0 and v_row.available = v_board, 'fresh wallet';

  -- The other class's servant is refused.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_other, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.record_fair_spend(v_fair, v_child, 5);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'another class''s servant recorded a spend';

  -- Zero is refused.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 0);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'اكتب رقم أكبر من صفر', 'zero: ' || coalesce(v_msg, 'accepted');

  -- Two spends that together pass the balance: the second is refused.
  v_spend := public.record_fair_spend(v_fair, v_child, v_board - 5);
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 10);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'معاه 5 بس', 'overspend: ' || coalesce(v_msg, 'accepted');

  -- Exactly what's left works, then one more is refused.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_gen, 'role', 'authenticated')::text, true);
  v_spend2 := public.record_fair_spend(v_fair, v_child, 5);
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 1);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'معاه 0 بس', 'empty wallet: ' || coalesce(v_msg, 'accepted');

  -- The list's «معاه» is the wallet's, and only for classes the caller sees.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  assert (select w.available from public.fair_wallets(v_year, v_class) w
           where w.child_id = v_child) = 0, 'fair_wallets available';
  assert not exists (select 1 from public.fair_wallets(v_year, null) w
                       join public.children c on c.id = w.child_id
                      where c.class_id <> v_class), 'fair_wallets leaked a class';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_other, 'role', 'authenticated')::text, true);
  assert not exists (select 1 from public.fair_wallets(v_year, v_class)),
    'fair_wallets answered for another class';

  -- Cancel: only the recorder or a manager.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.cancel_fair_spend(v_spend2);  -- the general servant's
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'cancelled someone else''s spend';
  perform public.cancel_fair_spend(v_spend);       -- their own
  select available into v_avail from public.child_wallet(v_year, v_child);
  assert v_avail = v_board - 5, 'cancel did not return the طايو';

  -- A switch holder records for any class and cancels anyone's.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mgr, 'role', 'authenticated')::text, true);
  perform public.cancel_fair_spend(v_spend2);
  v_spend := public.record_fair_spend(v_fair, v_child, 3);

  -- The reply was lost and the app sent it again: one spend, the same id.
  v_spend2 := gen_random_uuid();
  assert public.record_fair_spend(v_fair, v_child, 1, v_spend2) = v_spend2, 'own id';
  assert public.record_fair_spend(v_fair, v_child, 1, v_spend2) = v_spend2, 'retry id';
  select count(*) into v_n from public.tayio_spends where fair_id = v_fair;
  assert v_n = 2, format('a retry charged twice: %s spends', v_n);
  -- Retried with another amount: told what was saved, nothing added.
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 2, v_spend2);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'اتسجّل 1 طايو خلاص. راجع «سجل الاستخدام».',
    'changed retry: ' || coalesce(v_msg, 'accepted');
  perform public.cancel_fair_spend(v_spend2);

  -- Came: true with a spend; false after cancelling it with no visit.
  select came, spent_here into v_row from public.fair_children(v_fair, v_class)
   where child_id = v_child;
  assert v_row.came and v_row.spent_here = 3, 'came with a spend';
  perform public.cancel_fair_spend(v_spend);
  select came into v_row from public.fair_children(v_fair, v_class) where child_id = v_child;
  assert not v_row.came, 'still came after the only spend was cancelled';

  -- «حضر بس» twice leaves one mark; undo works for the marker.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_mine, 'role', 'authenticated')::text, true);
  perform public.mark_fair_visit(v_fair, v_child);
  perform public.mark_fair_visit(v_fair, v_child);
  select count(*) into v_n from public.tayio_fair_visits where fair_id = v_fair;
  assert v_n = 1, 'two visit marks';
  select came, marked_by into v_row from public.fair_children(v_fair, v_class)
   where child_id = v_child;
  assert v_row.came and v_row.marked_by = v_mine, 'came with a visit, by its marker';
  perform public.unmark_fair_visit(v_fair, v_child);
  select count(*) into v_n from public.tayio_fair_visits where fair_id = v_fair;
  assert v_n = 0, 'visit not undone';

  -- ---- only the period's طايو. The year is split in two: half for this معرض,
  -- half for a later one. v_mid: a day with طايو on both sides when there is one.
  select max(d) into v_mid from (
    select g::date as d from generate_series(v_start, v_today - 1, interval '1 day') g) x
   where (select t.earned from public.tayio_earned(v_year, v_class, v_child, v_start, x.d) t) < v_board;
  assert v_mid is not null, 'needs طايو after the first day';
  update public.tayio_fairs set ends_on = v_mid where id = v_fair;
  insert into public.tayio_fairs (year_id, name, starts_on, ends_on, open_days, created_by)
  values (v_year, 'اللي بعده', v_mid + 1, v_today, array[v_sat + 7], v_admin)
  returning id into v_fair2;
  select range_earned, available into v_first, v_avail
    from public.fair_children(v_fair, v_class) where child_id = v_child;
  assert v_first < v_board and v_avail = v_first,
    format('period %s, can spend %s, year %s', v_first, v_avail, v_board);
  assert v_first = (select t.earned from public.tayio_earned(
    v_year, v_class, v_child, v_start, v_mid) t), 'the period''s طايو';
  -- The later period's طايو is refused here.
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, v_first + 1);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = format('معاه %s بس', v_first), 'later period: ' || coalesce(v_msg, 'accepted');
  -- The wallet and the ranking talk about the open معرض.
  select * into v_row from public.child_wallet(v_year, v_child);
  assert v_row.earned = v_first and v_row.available = v_first, 'wallet of the open معرض';
  assert (select w.available from public.fair_wallets(v_year, v_class) w
           where w.child_id = v_child) = v_first, '«معاه» of the open معرض';
  -- What's left carries to the later one, with its own period's.
  select range_earned, available into v_second, v_avail
    from public.fair_children(v_fair2, v_class) where child_id = v_child;
  assert v_second = v_board - v_first and v_avail = v_board, 'carried over';
  -- All but 1 spent at the later one: opened again, this one has 1 at most.
  insert into public.tayio_spends (fair_id, child_id, class_id, amount, recorded_by)
  values (v_fair2, v_child, v_class, v_board - 1, v_mine);
  select available into v_avail from public.fair_children(v_fair, v_class)
   where child_id = v_child;
  assert v_avail = least(v_first, 1), format('after the later one: %s', v_avail);
  delete from public.tayio_fairs where id = v_fair2;
  update public.tayio_fairs set ends_on = v_today where id = v_fair;

  -- A servant sees only their class through fair_children.
  select count(*) into v_n from public.fair_children(v_fair, null) where class_id <> v_class;
  assert v_n = 0, 'a servant saw another class';

  -- Closed: refused. Reopened: works.
  update public.tayio_fairs set closed_at = now() where id = v_fair;
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 1);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'المعرض مش مفتوح', 'closed: ' || coalesce(v_msg, 'accepted');
  -- Closed on an earlier day, it still opens on this one.
  update public.tayio_fairs set closed_at = now() - interval '2 days' where id = v_fair;
  assert public.fair_is_open(v_fair), 'an earlier close kept it shut';
  update public.tayio_fairs set closed_at = null where id = v_fair;
  v_spend := public.record_fair_spend(v_fair, v_child, 2);

  -- Earned drops below spent: available is 0, not negative; cancel still works.
  -- (simulated: a broken badge or an attendance fix leaves spent above earned)
  insert into public.tayio_spends (fair_id, child_id, class_id, amount, recorded_by)
  values (v_fair, v_child, v_class, 100000, v_mine) returning id into v_spend2;
  select * into v_row from public.child_wallet(v_year, v_child);
  assert v_row.available = 0, format('available %s after the drop', v_row.available);
  v_msg := null;
  begin
    perform public.record_fair_spend(v_fair, v_child, 1);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'معاه 0 بس', 'spent while below zero';
  perform public.cancel_fair_spend(v_spend);
  perform public.cancel_fair_spend(v_spend2);

  -- A child who moves class keeps their spend, under the class saved on it.
  v_spend := null;
  insert into public.tayio_spends (fair_id, child_id, class_id, amount, recorded_by)
  values (v_fair, v_child, v_class, 1, v_mine) returning id into v_spend;
  update public.children set class_id = v_class2 where id = v_child;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  select spent_here into v_n from public.fair_children(v_fair, v_class2)
   where child_id = v_child;
  assert v_n = 1, 'spend lost after moving class';
  assert (select class_id from public.tayio_spends where id = v_spend) = v_class,
    'the saved class changed';

  -- A finished fair refuses recording.
  delete from public.tayio_spends where fair_id = v_fair;
  update public.tayio_fairs set open_days = array[v_today - 1] where id = v_fair;
  v_msg := null;
  begin
    perform public.mark_fair_visit(v_fair, v_child);
  exception when raise_exception then v_msg := sqlerrm;
  end;
  assert v_msg = 'المعرض مش مفتوح', 'finished: ' || coalesce(v_msg, 'accepted');

  alter table public.tayio_fairs enable trigger tayio_fairs_check_range;
  raise exception 'ALL CHECKS PASSED';
end;
$$;
