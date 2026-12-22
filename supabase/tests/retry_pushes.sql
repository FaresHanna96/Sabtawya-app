-- Checks 20261231010 (a push nobody received is offered again).
-- Run on DEV only. It always ends with an error, so everything it did is rolled back
-- (the queued requests too, so nothing is sent):
-- «ALL CHECKS PASSED» means it passed, any other message is the failed check.
do $$
declare
  v_user  uuid;
  v_wait  uuid := gen_random_uuid();
  v_new   uuid := gen_random_uuid();
  v_old   uuid := gen_random_uuid();
  v_done  uuid := gen_random_uuid();
  v_from  bigint;
  v_n     integer;
  v_ids   text[];
begin
  select id into v_user from public.profiles where is_active limit 1;
  assert v_user is not null, 'needs a user';

  insert into public.notifications (id, user_id, kind, title, body, created_at, pushed_at)
  values (v_wait, v_user, 'announcement', 'اختبار', 'ينتظر', now() - interval '10 minutes', null),
         (v_new,  v_user, 'announcement', 'اختبار', 'جديد',  now(), null),
         (v_old,  v_user, 'announcement', 'اختبار', 'قديم',  now() - interval '2 hours', null),
         (v_done, v_user, 'announcement', 'اختبار', 'اتبعت', now() - interval '10 minutes', now());

  select coalesce(max(id), 0) into v_from from net.http_request_queue;
  v_n := public.retry_pushes();
  select array_agg(convert_from(body, 'UTF8')::jsonb ->> 'notification_id') into v_ids
    from net.http_request_queue where id > v_from;

  assert v_wait::text = any (v_ids), 'the waiting one was not offered again';
  assert not v_new::text = any (v_ids), 'a new one was sent while its first try may run';
  assert not v_old::text = any (v_ids), 'an old one was sent';
  assert not v_done::text = any (v_ids), 'a pushed one was sent again';
  assert v_n = cardinality(v_ids), 'the count is wrong';

  assert (select count(*) from cron.job
           where jobname = 'retry-pushes' and active) = 1, 'the job is not scheduled';
  assert not has_function_privilege('authenticated', 'public.retry_pushes()', 'execute'),
    'any user may run it';

  raise exception 'ALL CHECKS PASSED';
end;
$$;
