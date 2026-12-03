-- Housekeeping: delete notifications and activity-log rows older than 14 days.
-- Runs on the 1st and 15th of each month (about every 2 weeks) at 04:00 UTC.
create or replace function public.purge_old_notifications()
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  n_notifications integer;
  n_activity integer;
begin
  delete from public.notifications
  where created_at < now() - interval '14 days';
  get diagnostics n_notifications = row_count;

  delete from public.activity_log
  where created_at < now() - interval '14 days';
  get diagnostics n_activity = row_count;

  return n_notifications + n_activity;
end;
$$;

revoke all on function public.purge_old_notifications() from public, anon, authenticated;

select cron.unschedule('purge-old-notifications')
where exists (select 1 from cron.job where jobname = 'purge-old-notifications');

select cron.schedule('purge-old-notifications', '0 4 1,15 * *',
                     'select public.purge_old_notifications()');
