-- A push that could not be sent (Google unreachable for a moment, the function
-- failing to start) was never tried again. push-admins now leaves pushed_at
-- empty when nothing went out; this job offers those notifications again every
-- five minutes, for one hour: an older one is no longer news.
create index if not exists notifications_unpushed_idx
  on public.notifications (created_at) where pushed_at is null;

create or replace function public.retry_pushes()
returns integer
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_url text;
  v_id  uuid;
  v_n   integer := 0;
begin
  select value into v_url from public.app_config where key = 'functions_url';
  if v_url is null then
    return 0; -- no push endpoint configured for this environment
  end if;

  -- Not the last two minutes: their first try may still be running.
  for v_id in
    select id from public.notifications
     where pushed_at is null
       and created_at between now() - interval '1 hour'
                          and now() - interval '2 minutes'
     order by created_at
     limit 100
  loop
    perform net.http_post(
      url := v_url || '/push-admins',
      headers := jsonb_build_object('Content-Type', 'application/json'),
      body := jsonb_build_object('kind', 'notification', 'notification_id', v_id)
    );
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;

revoke all on function public.retry_pushes() from public, anon, authenticated;

select cron.unschedule('retry-pushes')
where exists (select 1 from cron.job where jobname = 'retry-pushes');

select cron.schedule('retry-pushes', '*/5 * * * *',
                     'select public.retry_pushes()');
