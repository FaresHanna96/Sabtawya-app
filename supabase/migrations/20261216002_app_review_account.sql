-- The account Apple's App Review signs in with. It is an ordinary خادم of a
-- test class, further limited so no real servant or service data reaches it.
-- Mark one with supabase/create_app_reviewer.sql.

-- A table of its own with no policies: nobody can read or change it through
-- the API, so the account cannot lift its own limits.
create table if not exists public.app_review_accounts (
  user_id uuid primary key references auth.users (id) on delete cascade
);
alter table public.app_review_accounts enable row level security;
revoke all on public.app_review_accounts from anon, authenticated;

create or replace function public.is_app_reviewer()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (select 1 from public.app_review_accounts where user_id = auth.uid());
$$;
revoke all on function public.is_app_reviewer() from public;
grant execute on function public.is_app_reviewer() to anon, authenticated;

-- Tables every servant may read in full: nothing for the reviewer.
do $$
declare t text;
begin
  foreach t in array array['duty_roles', 'duty_role_members', 'duty_assignments',
                           'access_events', 'events', 'lesson_materials'] loop
    execute format('drop policy if exists no_app_reviewer on public.%I', t);
    execute format('create policy no_app_reviewer on public.%I as restrictive '
                   'for select to authenticated using (not public.is_app_reviewer())', t);
  end loop;
end $$;

-- Files: only the photos of the children it can already see.
drop policy if exists no_app_reviewer on storage.objects;
create policy no_app_reviewer on storage.objects as restrictive
  for select to authenticated
  using (bucket_id = 'child-photos' or not public.is_app_reviewer());

-- The two lists of all servants come back empty for it.
create or replace view public.v_servant_birthdays as
select p.id, p.full_name, p.role, p.gender, p.birth_date, p.mobile
from public.profiles p
where p.is_active
  and p.birth_date is not null
  and public.auth_role() is not null
  and not public.is_app_reviewer();

create or replace function public.servant_directory()
returns table (
  id uuid, full_name text, role text, gender text, mobile text, class_names text[]
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.id, p.full_name, p.role::text, p.gender::text, p.mobile,
         coalesce(array(
           select c.name
           from public.class_servants cs
           join public.classes c on c.id = cs.class_id
           where cs.servant_id = p.id
           order by c.sort_order, c.name), '{}'::text[])
  from public.profiles p
  where auth.uid() is not null
    and not public.is_app_reviewer()
    and p.is_active
    and not p.is_hidden
  order by p.full_name;
$$;

-- Database functions skip row security, so for the reviewer every one is
-- refused except these. The rest of the gate is 20261117005's, unchanged.
create or replace function public.app_build_gate()
returns void
language plpgsql
stable
set search_path = public, pg_temp
as $$
declare
  v_min     integer;
  v_headers json;
  v_build   integer;
  v_path    text;
begin
  if current_user <> 'authenticated' then
    return;
  end if;
  v_path := current_setting('request.path', true);

  if v_path like '/rpc/%'
     and v_path not in ('/rpc/servant_directory',
                        '/rpc/set_account_deletion_request',
                        '/rpc/register_device_token',
                        '/rpc/record_app_build')
     and public.is_app_reviewer() then
    raise exception 'مش متاح في حساب التجربة' using errcode = '42501';
  end if;

  v_min := public.app_min_build();
  if v_min <= 0 then
    return;
  end if;
  if current_setting('request.method', true) = 'GET'
     and v_path in ('/profiles', '/v_class_overview', '/attendance_years') then
    return;
  end if;

  v_headers := nullif(current_setting('request.headers', true), '')::json;
  v_build := coalesce(
    substring((v_headers ->> 'x-client-info') from 'sabtawya/([0-9]+)')::integer,
    0);
  if v_build < v_min then
    raise exception 'لازم تحدّث التطبيق: اضغط «تحديث الآن» في الشريط الأخضر أعلى الصفحة الرئيسية، أو افتح sabtawya.vercel.app/apk.html'
      using errcode = '23514';
  end if;
end;
$$;

notify pgrst, 'reload config';
