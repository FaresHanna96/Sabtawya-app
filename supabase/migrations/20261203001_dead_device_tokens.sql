-- Tokens FCM said are gone (404 "not registered"), so a website can replace its
-- own. Safari cancels a site's push subscription on its own, but the Firebase
-- web library keeps handing out the cached, dead token: without this the app
-- saved it again on every opening and the phone never got another push.
--
-- The push function records each dead token here when it drops its row;
-- register_device_token then answers 'dead' instead of saving it, and the app
-- asks for a new token (lib/core/services/push_service.dart).

create table if not exists public.dead_device_tokens (
  token   text primary key,
  died_at timestamptz not null default now()
);

-- Only the security-definer function below and the service role use it.
alter table public.dead_device_tokens enable row level security;
revoke all on public.dead_device_tokens from public, anon, authenticated;

-- The return type changes (void -> text), so the old one must go first.
drop function if exists public.register_device_token(text, text, text);

create or replace function public.register_device_token(
  p_token text,
  p_platform text,
  p_replaces text default null
)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_result text := 'ok';
begin
  -- Old entries are of no use: a token that comes back after this long is a
  -- new subscription that happens to look alike, which never happens.
  delete from public.dead_device_tokens
  where died_at < now() - interval '90 days';

  if exists (select 1 from public.dead_device_tokens where token = p_token) then
    v_result := 'dead';
  else
    insert into public.device_tokens (token, user_id, platform, updated_at)
    values (p_token, auth.uid(), p_platform, now())
    on conflict (token) do update
      set user_id = excluded.user_id,
          platform = excluded.platform,
          updated_at = now();
  end if;

  if p_replaces is not null and p_replaces <> p_token then
    delete from public.device_tokens
    where token = p_replaces and user_id = auth.uid();
  end if;

  return v_result;
end;
$$;

revoke all on function public.register_device_token(text, text, text) from public, anon;
grant execute on function public.register_device_token(text, text, text) to authenticated;
