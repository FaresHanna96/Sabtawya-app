-- Checks update_counts() and the device of record_app_build(). Always ends with
-- an error so nothing stays; «ALL CHECKS PASSED» is the pass.
do $$
declare
  v_users uuid[];
  v_build int;
  v       jsonb;
  ua_ios  constant text := '{"user-agent":"Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)"}';
begin
  select nullif(value, '')::int into v_build from public.app_config where key = 'latest_app_build';
  if v_build is null then
    v_build := 900;
    insert into public.app_config (key, value) values ('latest_app_build', '900')
      on conflict (key) do update set value = '900';
  end if;
  select array_agg(id) into v_users from (
    select id from public.profiles where is_active and not is_hidden order by id limit 3) p;
  assert array_length(v_users, 1) = 3, 'needs 3 active people';
  delete from public.user_app_builds;

  perform set_config('request.headers', ua_ios, true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_users[1])::text, true);
  perform public.record_app_build(v_build, 'web', 'web');
  perform set_config('request.headers', '{"user-agent":"Dart/3.13 (dart:io)"}', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_users[2])::text, true);
  perform public.record_app_build(v_build, 'android', 'link');
  perform set_config('request.jwt.claims', json_build_object('sub', v_users[3])::text, true);
  perform public.record_app_build(v_build - 1, 'android', 'inapp');

  v := public.update_counts();
  assert (v ->> 'updated')::int = 2, 'updated ' || v;
  assert v -> 'by' @> '[{"device":"ios","via":"web","n":1}]', 'iphone ' || v;
  assert v -> 'by' @> '[{"device":"android","via":"link","n":1}]', 'link ' || v;
  assert jsonb_array_length(v -> 'by') = 2, 'an old build counted ' || v;
  assert (v ->> 'total')::int = (select count(*) from public.profiles
                                  where is_active and not is_hidden), 'total ' || v;

  -- No browser name this time: the iPhone stays an iPhone.
  perform set_config('request.headers', '', true);
  perform set_config('request.jwt.claims', json_build_object('sub', v_users[1])::text, true);
  perform public.record_app_build(v_build, 'web', 'web');
  assert (select device from public.user_app_builds where user_id = v_users[1]) = 'ios', 'kept';

  assert has_function_privilege('anon', 'public.update_counts()', 'execute'), 'public';
  assert not has_table_privilege('anon', 'public.user_app_builds', 'select'), 'table closed';
  raise exception 'ALL CHECKS PASSED';
end $$;
