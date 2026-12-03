-- Checks 20261212001_announcement_polls on a database with at least one active
-- admin. Run on DEV only:
--   npx supabase db query --linked --file <this file>   (from the dev copy)
-- It always ends with an error, so everything it did is rolled back:
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_admin  uuid;
  v_a      uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();
  v_out    uuid := gen_random_uuid();  -- not sent the announcement
  v_u      uuid;
  v_id     uuid;
  v_poll   jsonb;
  v_count  int;
  v_denied boolean;
begin
  select id into v_admin from public.profiles
   where role::text = 'admin' and is_active limit 1;
  assert v_admin is not null, 'needs an admin';
  update public.profiles set is_active = false where id <> v_admin;

  foreach v_u in array array[v_a, v_b, v_out] loop
    insert into auth.users (id, email, raw_user_meta_data)
    values (v_u, v_u || '@sabtawya.test', '{"full_name": "اختبار"}');
  end loop;
  update public.profiles set is_active = true, role = 'servant'
   where id in (v_a, v_b, v_out);

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);

  -- An older app sends no question.
  v_id := (public.send_announcement(p_title => 't', p_body => 'b',
             p_audience => 'people', p_class_ids => '{}',
             p_servant_ids => array[v_a]) ->> 'id')::uuid;
  assert (select poll_options is null from public.announcements
           where id = v_id), 'old call has no question';
  assert public.announcement_poll(v_id) is null, 'no question to show';

  v_denied := false;
  begin
    perform public.send_announcement('t', 'b', 'all',
              p_poll_options => array['جاي', '  ']);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'one choice accepted';

  v_id := (public.send_announcement('t', 'b', 'people',
             p_servant_ids => array[v_a, v_b],
             p_poll_options => array['جاي', 'مش جاي', 'لسه مش عارف']
           ) ->> 'id')::uuid;

  -- Someone it was not sent to can neither answer nor look.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_out, 'role', 'authenticated')::text, true);
  assert public.announcement_poll(v_id) is null, 'outsider sees the question';
  v_denied := false;
  begin
    perform public.answer_announcement(v_id, array[0]::smallint[]);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'outsider answered';

  -- Answer, then change it.
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_a, 'role', 'authenticated')::text, true);
  perform public.answer_announcement(v_id, array[0]::smallint[]);
  v_poll := public.answer_announcement(v_id, array[1]::smallint[]);
  assert v_poll -> 'mine' = '[1]'::jsonb, 'answer not changed';
  assert v_poll -> 'counts' = '[0, 1, 0]'::jsonb, 'wrong counts';

  v_denied := false;
  begin
    perform public.answer_announcement(v_id, array[0, 1]::smallint[]);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'two answers to a one-answer question';
  v_denied := false;
  begin
    perform public.answer_announcement(v_id, array[3]::smallint[]);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'a choice that does not exist';

  -- A servant gets no names and cannot remind.
  select count(*) into v_count
    from public.announcement_answers_summary(v_id);
  assert v_count = 0, 'servant sees names';
  v_denied := false;
  begin
    perform public.remind_announcement(v_id);
  exception when insufficient_privilege then v_denied := true;
  end;
  assert v_denied, 'servant reminded';

  perform set_config('request.jwt.claims',
    json_build_object('sub', v_admin, 'role', 'authenticated')::text, true);
  select count(*) into v_count
    from public.announcement_answers_summary(v_id);
  assert v_count = 2, 'summary: both recipients';
  select count(*) into v_count
    from public.announcement_answers_summary(v_id) where choices is null;
  assert v_count = 1, 'summary: one not answered';
  assert (select answered_count from public.announcements_summary()
           where id = v_id) = 1, 'list: answered count';

  assert public.remind_announcement(v_id) = 1, 'reminds the one who has not';
  assert public.remind_announcement(v_id) = 0, 'once a day';

  -- Closed: no more answers or reminders.
  update public.announcements set poll_closes_at = now() - interval '1 minute'
   where id = v_id;
  v_denied := false;
  begin
    perform public.remind_announcement(v_id);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'reminder after closing';
  perform set_config('request.jwt.claims',
    json_build_object('sub', v_b, 'role', 'authenticated')::text, true);
  v_denied := false;
  begin
    perform public.answer_announcement(v_id, array[0]::smallint[]);
  exception when raise_exception then v_denied := true;
  end;
  assert v_denied, 'answered after closing';

  -- Taking it back clears the answers and the reminders.
  delete from public.announcements where id = v_id;
  assert not exists (select 1 from public.announcement_answers
                      where announcement_id = v_id), 'answers left';
  assert not exists (select 1 from public.notifications
                      where ref_id = v_id), 'bell entries left';

  assert not has_table_privilege('authenticated',
    'public.announcement_answers', 'insert'), 'direct writes allowed';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
