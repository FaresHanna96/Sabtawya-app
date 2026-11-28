-- How each person got the version they run: 'inapp' (the app's own updater), 'link' (the
-- APK from the download page) or 'web' (the website, which updates itself). Reported by apps
-- from the next release; null for older ones.
alter table public.user_app_builds
  add column if not exists via text
    check (via is null or via in ('inapp', 'link', 'web'));

-- Installed apps call it with the first two parameters only.
drop function if exists public.record_app_build(integer, text);

create function public.record_app_build(
  p_build integer, p_platform text, p_via text default null)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_via text := case when p_via in ('inapp', 'link', 'web') then p_via end;
begin
  if auth.uid() is null or p_build is null or p_build <= 0 then
    return;
  end if;
  insert into public.user_app_builds (user_id, build, platform, via)
  values (auth.uid(), p_build, left(p_platform, 20), v_via)
  on conflict (user_id) do update
    set since     = case when public.user_app_builds.build = excluded.build
                         then public.user_app_builds.since else now() end,
        -- How they got this build is settled the first time it is known.
        via       = case when public.user_app_builds.build = excluded.build
                         then coalesce(public.user_app_builds.via, excluded.via)
                         else excluded.via end,
        build     = excluded.build,
        platform  = excluded.platform,
        last_seen = now();
end;
$$;

revoke all on function public.record_app_build(integer, text, text) from public, anon;
grant execute on function public.record_app_build(integer, text, text) to authenticated;

drop function if exists public.admin_update_status();

create function public.admin_update_status()
returns table (full_name text, role text, mobile text, build integer, platform text,
               since timestamptz, last_seen timestamptz, via text)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = '42501';
  end if;
  return query
    select p.full_name, p.role::text, p.mobile, b.build, b.platform, b.since, b.last_seen,
           b.via
    from public.profiles p
    left join public.user_app_builds b on b.user_id = p.id
    where p.is_active and not p.is_hidden
    order by b.build nulls first, p.full_name;
end;
$$;

revoke all on function public.admin_update_status() from public, anon;
grant execute on function public.admin_update_status() to authenticated;
