-- Checks 20261231009 (a class move is all or nothing).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_servant uuid := gen_random_uuid();
  v_a       uuid;
  v_b       uuid;
  v_failed  boolean := false;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';

  insert into auth.users (id, email, raw_user_meta_data)
  values (v_servant, v_servant || '@sabtawya.test', '{"full_name": "اختبار"}');
  update public.profiles set is_active = true, role = 'servant' where id = v_servant;
  insert into public.classes (name) values ('فصل اختبار ١') returning id into v_a;
  insert into public.classes (name) values ('فصل اختبار ٢') returning id into v_b;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  -- As the app calls it, so the policies of class_servants count too.
  perform set_config('role', 'authenticated', true);
  perform public.assign_servant(v_a, v_servant);
  perform public.assign_servant(v_b, v_servant);
  assert (select array_agg(class_id) from public.class_servants
           where servant_id = v_servant) = array[v_b], 'not only in the new class';

  -- A class that is gone: refused, and the old class stays.
  begin
    perform public.assign_servant(gen_random_uuid(), v_servant);
  exception when foreign_key_violation then v_failed := true;
  end;
  assert v_failed, 'a missing class was accepted';
  assert (select array_agg(class_id) from public.class_servants
           where servant_id = v_servant) = array[v_b], 'the old class was lost';

  -- A servant may not.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);
  v_failed := false;
  begin
    perform public.assign_servant(v_a, v_servant);
  exception when insufficient_privilege then v_failed := true;
  end;
  assert v_failed, 'a servant moved themself';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
