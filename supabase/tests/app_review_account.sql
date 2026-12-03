-- Checks 20261216002_app_review_account. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_user   uuid := gen_random_uuid();
  v_class  uuid;
  v_failed boolean := false;
begin
  insert into auth.users (id, email, raw_user_meta_data)
  values (v_user, v_user || '@sabtawya.test', '{"full_name": "مراجع"}');
  update public.profiles set is_active = true, role = 'servant', is_hidden = true
   where id = v_user;
  insert into public.app_review_accounts values (v_user);
  insert into public.classes (name) values ('فصل اختبار المراجع') returning id into v_class;
  insert into public.children (class_id, full_name, gender) values (v_class, 'طفل', 'boy');
  insert into public.class_servants (class_id, servant_id) values (v_class, v_user);

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
  set local role authenticated;

  assert public.is_app_reviewer(), 'marked';
  assert (select count(*) from public.profiles) = 1, 'sees other profiles';
  assert (select count(*) from public.classes) = 1, 'sees other classes';
  assert (select count(*) from public.children) = 1, 'sees other children';
  assert (select count(*) from public.servant_directory()) = 0, 'directory';
  assert (select count(*) from public.v_servant_birthdays) = 0, 'birthdays';
  assert (select count(*) from public.duty_roles) = 0, 'duty';
  assert (select count(*) from public.events) = 0, 'events';
  assert (select count(*) from public.access_events) = 0, 'access events';

  perform set_config('request.path', '/rpc/duty_board', true);
  begin
    perform public.app_build_gate();
  exception when insufficient_privilege then v_failed := true;
  end;
  assert v_failed, 'other functions must be refused';
  perform set_config('request.path', '/rpc/set_account_deletion_request', true);
  perform public.app_build_gate();

  raise exception 'ALL CHECKS PASSED';
end $$;
