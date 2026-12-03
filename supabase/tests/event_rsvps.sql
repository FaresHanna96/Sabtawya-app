-- Checks 20261213001 and 20261213002 (event RSVPs) on a database with at least one active admin.
-- Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  -- same class as a
  v_c      uuid := gen_random_uuid();  -- another class
  v_u      uuid;
  v_class  uuid;
  v_other  uuid;
  v_event  uuid;
  v_view   jsonb;
  v_count  int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_c] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b, v_c);

  insert into public.classes (name) values ('تجربة رحلة') returning id into v_class;
  insert into public.classes (name) values ('تجربة رحلة ٢') returning id into v_other;
  insert into public.class_servants (class_id, servant_id)
  values (v_class, v_a), (v_class, v_b), (v_other, v_c);
  insert into public.events (title, event_date, cost, created_by)
  values ('رحلة', current_date + 7, 10, v_admin) returning id into v_event;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  perform public.set_event_rsvp(v_event, 0::smallint);
  v_view := public.set_event_rsvp(v_event, 1::smallint);
  assert (v_view ->> 'mine')::int = 1, 'answer not changed';
  assert v_view -> 'counts' = '[0, 1, 0]'::jsonb, 'wrong counts';
  assert jsonb_array_length(v_view -> 'class') = 1, 'only my class';

  v_denied := false;
  begin
    perform public.set_event_rsvp(v_event, 3::smallint);
  exception when check_violation then v_denied := true;
  end;
  assert v_denied, 'a choice that does not exist';

  select count(*) into v_count from public.event_rsvp_list(v_event);
  assert v_count = 0, 'servant sees everyone';
  v_denied := false;
  begin
    perform public.ask_event_rsvp(v_event);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'servant asked';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  select count(*) into v_count from public.event_rsvp_list(v_event);
  assert v_count = 3, 'admin list';
  assert public.ask_event_rsvp(v_event) = 2, 'asks those who have not';
  assert public.ask_event_rsvp(v_event) = 0, 'once a day';

  -- A خادم عام and a خادم with an events switch may ask and see everyone.
  delete from public.notifications where ref_id = v_event;
  update public.profiles set role = 'general_servant' where id = v_c;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_c, 'role', 'authenticated')::text, true);
  select count(*) into v_count from public.event_rsvp_list(v_event);
  assert v_count = 3, 'general servant list';
  assert public.ask_event_rsvp(v_event) = 1, 'general servant asks';
  delete from public.notifications where ref_id = v_event;
  -- Only an admin may grant it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  update public.profiles set permissions = array['events_create']
   where id = v_b;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  select count(*) into v_count from public.event_rsvp_list(v_event);
  assert v_count = 3, 'permitted servant list';
  assert public.ask_event_rsvp(v_event) = 1, 'permitted servant asks';

  -- After the day: no more answers.
  update public.events set event_date = current_date - 3 where id = v_event;
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_event_rsvp(v_event, 0::smallint);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'answered after the day';

  delete from public.events where id = v_event;
  assert not exists (select 1 from public.notifications
                      where ref_id = v_event and kind = 'event_rsvp'),
    'bell entries left';
  assert not has_table_privilege('authenticated', 'public.event_rsvps', 'insert'),
    'direct writes allowed';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
