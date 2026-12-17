-- How many people really run the published version, for the top of stats.html:
-- by device and by how they got it. A download that started says nothing about
-- whether the update was installed.
--  * [device]: the website is one platform for every phone, so the browser
--    says which: 'ios', 'android' or 'computer'.

alter table public.user_app_builds add column if not exists device text;

create or replace function public.device_of(p_platform text, p_user_agent text)
returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select case
    when p_platform is distinct from 'web' then lower(p_platform)
    when p_user_agent ~ '(iPhone|iPad|iPod)' then 'ios'
    when p_user_agent ~ 'Android' then 'android'
    when p_user_agent ~ '(Windows|Macintosh|X11|CrOS)' then 'computer'
  end;
$$;
revoke all on function public.device_of(text, text) from public, anon, authenticated;

-- Those already there, from the browser they last signed in with.
update public.user_app_builds b
   set device = public.device_of(b.platform, (
         select s.user_agent from auth.sessions s
          where s.user_id = b.user_id and s.user_agent like 'Mozilla%'
          order by coalesce(s.refreshed_at at time zone 'utc', s.updated_at) desc nulls last
          limit 1))
 where b.device is null;

-- As in 20261129002, and the device.
create or replace function public.record_app_build(
  p_build integer, p_platform text, p_via text default null)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_via    text := case when p_via in ('inapp', 'link', 'web') then p_via end;
  v_device text := public.device_of(left(p_platform, 20),
    nullif(current_setting('request.headers', true), '')::json ->> 'user-agent');
begin
  if auth.uid() is null or p_build is null or p_build <= 0 then
    return;
  end if;
  insert into public.user_app_builds (user_id, build, platform, via, device)
  values (auth.uid(), p_build, left(p_platform, 20), v_via, v_device)
  on conflict (user_id) do update
    set since     = case when public.user_app_builds.build = excluded.build
                         then public.user_app_builds.since else now() end,
        -- How they got this build is settled the first time it is known.
        via       = case when public.user_app_builds.build = excluded.build
                         then coalesce(public.user_app_builds.via, excluded.via)
                         else excluded.via end,
        -- A browser that does not say keeps what is known of the same platform.
        device    = coalesce(excluded.device,
                      case when public.user_app_builds.platform = excluded.platform
                           then public.user_app_builds.device end),
        build     = excluded.build,
        platform  = excluded.platform,
        last_seen = now();
end;
$$;

-- Public like access_stats: counts only, no person. The people counted are
-- those of admin_update_status.
create or replace function public.update_counts()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  with latest as (
    select (select value from public.app_config where key = 'latest_app_version') as version,
           (select nullif(value, '')::int from public.app_config where key = 'latest_app_build') as build
  ), people as (
    select b.device, b.build >= (select build from latest) as updated,
           case when b.platform = 'web' then 'web' else b.via end as via
      from public.profiles p
      left join public.user_app_builds b on b.user_id = p.id
     where p.is_active and not p.is_hidden
  )
  select jsonb_build_object(
    'version', (select version from latest),
    'total', (select count(*) from people),
    'updated', (select count(*) from people where updated),
    'by', coalesce((select jsonb_agg(to_jsonb(g)) from (
            select device, via, count(*) as n from people where updated
             group by device, via) g), '[]'::jsonb));
$$;
revoke all on function public.update_counts() from public;
grant execute on function public.update_counts() to anon, authenticated;
