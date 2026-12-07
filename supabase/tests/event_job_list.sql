-- Checks 20261222003 (event_job_list, hub_servants) and 20261222010 (a checklist
-- line given to a servant) on a database with at least one active admin.
-- Run on DEV only. Always ends with an error (rolled back): «ALL CHECKS PASSED» = passed.
do $$
declare
  v_admin uuid;
  v_a     uuid := gen_random_uuid();
  v_b     uuid := gen_random_uuid();
  v_d     uuid := gen_random_uuid();  -- deactivated
  v_c     uuid := gen_random_uuid();  -- not on the job
  v_item  uuid;
  v_denied boolean;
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
  foreach v_u in array array[v_a, v_b, v_d, v_c] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant', full_name = 'أ مريم'
   where id = v_a;
  update public.profiles set is_active = true, role = 'servant', full_name = 'ب مينا'
   where id = v_b;
  update public.profiles set is_active = false, role = 'servant' where id = v_d;
  update public.profiles set is_active = true, role = 'servant', full_name = 'ج سارة'
   where id = v_c;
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

  -- A line given to a servant. Someone not on the job may not hand it out.
  select id into v_item from public.event_responsibility_items
   where responsibility_id = v_job and text = 'بند ٢';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_c, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.set_job_item_servant(v_item, v_c);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'an outsider gave out a line';

  -- A servant of the job gives it to c: c joins the job, is told, sees the name.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  perform public.set_job_item_servant(v_item, v_c);
  assert exists (select 1 from public.event_responsibility_assignees
                  where responsibility_id = v_job and servant_id = v_c),
    'c not added to the job';
  assert exists (select 1 from public.notifications
                  where user_id = v_c and title = 'بند ليك 📋'
                    and body like '%بند ٢%الأكل%'), 'c not told';
  v_list := public.event_job_list(v_event);
  assert v_list -> 0 -> 'items' -> 1 ->> 'servant_name' = 'ج سارة', 'line servant name';
  assert v_list -> 0 -> 'items' -> 0 ->> 'servant_id' is null, 'other line has a servant';

  -- c may tick it now.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_c, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.event_responsibility_items set done = true where id = v_item;
  execute 'reset role';
  assert (select done from public.event_responsibility_items where id = v_item),
    'c could not tick the line';

  -- Taking it yourself tells nobody; clearing it leaves c on the job.
  perform public.set_job_item_servant(v_item, null);
  perform public.set_job_item_servant(v_item, v_c);
  assert (select count(*) from public.notifications
           where user_id = v_c and title = 'بند ليك 📋') = 1, 'told about own pick';
  perform public.set_job_item_servant(v_item, null);
  assert (select servant_id from public.event_responsibility_items where id = v_item) is null,
    'line not cleared';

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
