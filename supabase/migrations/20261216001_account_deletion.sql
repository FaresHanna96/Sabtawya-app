-- «حذف حسابي» (App Store guideline 5.1.1(v)): a servant asks for their account
-- to be deleted; أمين الخدمة approves with the existing admin_delete_servant
-- (class records are kept), or refuses by clearing the request.

alter table public.profiles
  add column if not exists deletion_requested_at timestamptz;

-- p_wanted true asks (once: asking again changes nothing and notifies nobody),
-- false takes the request back. Always the caller's own account.
create or replace function public.set_account_deletion_request(p_wanted boolean)
returns timestamptz
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_me    uuid := auth.uid();
  v_name  text;
  v_since timestamptz;
begin
  select full_name, deletion_requested_at into v_name, v_since
    from public.profiles where id = v_me;
  if not found then
    raise exception 'not signed in';
  end if;

  if not p_wanted then
    update public.profiles set deletion_requested_at = null where id = v_me;
    return null;
  end if;
  if v_since is not null then
    return v_since;
  end if;

  v_since := now();
  update public.profiles set deletion_requested_at = v_since where id = v_me;
  insert into public.notifications (user_id, kind, title, body)
  select id, 'account_deletion', 'طلب حذف حساب',
         v_name || ' طلب حذف حسابه. راجع الطلب من شاشة الخدام.'
    from public.profiles
   where role = 'admin' and is_active and id <> v_me;
  return v_since;
end;
$$;

revoke all on function public.set_account_deletion_request(boolean) from public, anon;
grant execute on function public.set_account_deletion_request(boolean) to authenticated;
