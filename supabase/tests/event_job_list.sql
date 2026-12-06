-- Checks 20261218003 (event_job_list, hub_servants) on a database with at least one active admin.
-- Run on DEV only. Always ends with an error (rolled back): «ALL CHECKS PASSED» = passed.
do $$
declare
  v_admin uuid;
  v_a     uuid := gen_random_uuid();
  v_b     uuid := gen_random_uuid();
  v_d     uuid := gen_random_uuid();  -- deactivated
  v_u     uuid;
  v_event uuid;
  v_job   uuid;
  v_list  jsonb;
  v_n     int;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;
  foreach v_u in array array[v_a, v_b, v_d] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant', full_name = 'أ مريم'
   where id = v_a;
  update public.profiles set is_active = true, role = 'servant', full_name = 'ب مينا'
   where id = v_b;
  update public.profiles set is_active = false, role = 'servant' where id = v_d;
  insert into public.events (title, event_date, cost, created_by)
  values ('رحلة', current_date + 7, 10, v_admin) returning id into v_event;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  v_job := public.assign_responsibility(v_event, 'الأكل', null, current_date + 2,
    array[v_b, v_a]);
  insert into public.event_responsibility_items (responsibility_id, text, position, done)
  values (v_job, 'بند ٢', 1, false), (v_job, 'بند ١', 0, true);
  perform public.assign_responsibility(v_event, 'بلا أحد', null, null, array[]::uuid[]);

  -- A servant sees every job, assignees by name, items in order.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  v_list := public.event_job_list(v_event);
  assert jsonb_array_length(v_list) = 2, 'two jobs';
  assert v_list -> 0 ->> 'title' = 'الأكل', 'dated job first';
  assert v_list -> 0 -> 'assignees' -> 0 ->> 'name' = 'أ مريم', 'assignees by name';
  assert jsonb_array_length(v_list -> 0 -> 'assignees') = 2, 'both assignees';
  assert v_list -> 0 -> 'items' -> 0 ->> 'text' = 'بند ١', 'items in order';
  assert jsonb_array_length(v_list -> 1 -> 'assignees') = 0, 'unassigned job';

  -- The servant picker: active servants only, by name, to any active account.
  select count(*) into v_n from public.hub_servants() where id in (v_a, v_b, v_d);
  assert v_n = 2, 'inactive servant listed';
  assert exists (select 1 from public.hub_servants() where name = 'أ مريم'), 'names';

  -- Not an active account: nothing.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_d, 'role', 'authenticated')::text, true);
  assert public.event_job_list(v_event) = '[]'::jsonb, 'inactive account saw jobs';
  select count(*) into v_n from public.hub_servants();
  assert v_n = 0, 'inactive account saw servants';

  delete from public.events where id = v_event;
  raise exception 'ALL CHECKS PASSED';
end;
$$;
