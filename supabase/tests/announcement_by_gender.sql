-- Checks 20261201001_announcement_by_gender on a database with at least one
-- active admin. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin    uuid;
  v_man      uuid := gen_random_uuid();
  v_woman    uuid := gen_random_uuid();
  v_unsaid   uuid := gen_random_uuid();  -- a servant with no gender saved
  v_general  uuid := gen_random_uuid();  -- general, no gender saved
  v_general_w uuid := gen_random_uuid(); -- general, saved as a woman
  v_inactive uuid := gen_random_uuid();
  v_hidden   uuid := gen_random_uuid();
  v_u        uuid;
  v_result   jsonb;
  v_got      uuid[];
  v_count    int;
  v_flag     boolean;

  -- Exactly who got an announcement.
  v_who constant text :=
    'select coalesce(array_agg(user_id order by user_id), ''{}'')
       from public.notifications
      where kind = ''announcement'' and ref_id = $1';
  v_sorted constant text := 'select array_agg(u order by u) from unnest($1) u';
  v_want     uuid[];
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';

  -- Only the made-up accounts below can receive anything.
  update public.profiles set is_active = false where id <> v_admin;
  update public.profiles set gender = 'boy' where id = v_admin;

  foreach v_u in array array[v_man, v_woman, v_unsaid, v_general,
                             v_general_w, v_inactive, v_hidden] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;

  update public.profiles
     set is_active = true, role = 'servant', gender = null
   where id in (v_man, v_woman, v_unsaid, v_inactive, v_hidden);
  update public.profiles set gender = 'boy' where id = v_man;
  update public.profiles set gender = 'girl'
   where id in (v_woman, v_inactive, v_hidden);
  update public.profiles set is_active = false where id = v_inactive;
  update public.profiles set is_hidden = true where id = v_hidden;
  update public.profiles
     set is_active = true, role = 'general_servant'
   where id in (v_general, v_general_w);
  update public.profiles set gender = 'girl' where id = v_general_w;

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  -- Boys: the men only; the sender (a man) is left out.
  v_result := public.send_announcement('t', 'b', 'boys');
  execute v_who into v_got using (v_result ->> 'id')::uuid;
  assert v_got = array[v_man], 'boys: the male servant only';
  assert (v_result ->> 'recipients')::int = 1, 'boys: count';

  -- Girls: the women only; no general servant, though one is saved as a woman.
  v_result := public.send_announcement('t', 'b', 'girls');
  execute v_who into v_got using (v_result ->> 'id')::uuid;
  assert v_got = array[v_woman], 'girls: the female servant only';

  -- With the switch: every general servant, whatever the saved gender.
  v_result := public.send_announcement('t', 'b', 'boys',
                p_include_general => true);
  execute v_who into v_got using (v_result ->> 'id')::uuid;
  execute v_sorted into v_want using array[v_man, v_general, v_general_w];
  assert v_got = v_want, 'boys + general';

  v_result := public.send_announcement('t', 'b', 'girls',
                p_include_general => true);
  execute v_who into v_got using (v_result ->> 'id')::uuid;
  execute v_sorted into v_want using array[v_woman, v_general, v_general_w];
  assert v_got = v_want, 'girls + general';

  -- The admin's list says so.
  select s.include_general into v_flag from public.announcements_summary() s
   where s.id = (v_result ->> 'id')::uuid;
  assert v_flag, 'summary returns the switch';

  -- The switch means nothing for the other audiences.
  v_result := public.send_announcement('t', 'b', 'servants',
                p_include_general => true);
  execute v_who into v_got using (v_result ->> 'id')::uuid;
  execute v_sorted into v_want using array[v_man, v_woman, v_unsaid];
  assert v_got = v_want, 'servants unchanged';
  assert not (select include_general from public.announcements
               where id = (v_result ->> 'id')::uuid), 'switch not stored';

  v_result := public.send_announcement('t', 'b', 'all');
  execute v_who into v_got using (v_result ->> 'id')::uuid;
  execute v_sorted into v_want
    using array[v_man, v_woman, v_unsaid, v_general, v_general_w];
  assert v_got = v_want, 'all unchanged';

  -- An older app's call, with four named arguments.
  v_result := public.send_announcement(p_title => 't', p_body => 'b',
                p_audience => 'general', p_class_ids => '{}');
  assert (v_result ->> 'recipients')::int = 2, 'old call still works';

  -- Nobody to reach: refused, and nothing is stored.
  update public.profiles set is_active = false where id = v_man;
  select count(*) into v_count from public.announcements;
  begin
    perform public.send_announcement('t', 'b', 'boys');
    assert false, 'an empty audience must be refused';
  exception
    when raise_exception then null;
  end;
  assert (select count(*) from public.announcements) = v_count,
    'nothing stored when refused';

  -- Only the admin.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_woman, 'role', 'authenticated')::text, true);
  begin
    perform public.send_announcement('t', 'b', 'girls');
    assert false, 'a servant must be refused';
  exception
    when insufficient_privilege then null;
  end;
  assert not has_function_privilege('anon',
    'public.send_announcement(text,text,text,uuid[],uuid[],boolean,text[],boolean,timestamptz)',
    'execute'), 'anon cannot send';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
