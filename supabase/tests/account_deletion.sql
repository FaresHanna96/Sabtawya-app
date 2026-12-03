-- Checks 20261216001_account_deletion on a database with at least one active
-- admin. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin   uuid;
  v_servant uuid := gen_random_uuid();
  v_first   timestamptz;
  v_admins  int;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  select count(*) into v_admins from public.profiles
   where role::text = 'admin' and is_active;

  insert into auth.users (id, email, raw_user_meta_data)
  values (v_servant, v_servant || '@sabtawya.test', '{"full_name": "اختبار الحذف"}');
  update public.profiles set is_active = true, role = 'servant' where id = v_servant;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_servant, 'role', 'authenticated')::text, true);

  v_first := public.set_account_deletion_request(true);
  assert v_first is not null, 'ask: no time returned';
  assert (select deletion_requested_at from public.profiles where id = v_servant)
         = v_first, 'ask: not stored';
  assert (select count(*) from public.notifications
           where kind = 'account_deletion' and body like 'اختبار الحذف%')
         = v_admins, 'ask: every admin is told once';

  perform public.set_account_deletion_request(true);
  assert (select count(*) from public.notifications
           where kind = 'account_deletion' and body like 'اختبار الحذف%')
         = v_admins, 'asking twice must not notify again';

  assert public.set_account_deletion_request(false) is null, 'cancel';
  assert (select deletion_requested_at from public.profiles where id = v_servant)
         is null, 'cancel: not cleared';

  -- Approval is the existing admin delete.
  perform public.set_account_deletion_request(true);
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  perform public.admin_delete_servant(v_servant);
  assert not exists (select 1 from public.profiles where id = v_servant),
    'approve: profile still there';
  assert not exists (select 1 from auth.users where id = v_servant),
    'approve: login still there';

  raise exception 'ALL CHECKS PASSED';
end $$;
