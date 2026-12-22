-- Moving a servant to another class was two requests from the app: take them
-- out of the old class, then put them in the new one. When the second was
-- refused (the class had just been deleted) they were left with no class.
-- Here both happen or neither does. It runs as the caller, so the policies of
-- class_servants still decide who may do it (admins only), and the notices of
-- both changes are sent as before.
create or replace function public.assign_servant(p_class_id uuid, p_servant_id uuid)
returns void
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
begin
  if not public.is_admin() then
    raise exception 'Only an admin assigns servants to classes'
      using errcode = 'insufficient_privilege';
  end if;

  -- In that class already: nothing to change and nobody to tell.
  if exists (select 1 from public.class_servants
              where servant_id = p_servant_id and class_id = p_class_id) then
    return;
  end if;

  delete from public.class_servants where servant_id = p_servant_id;
  insert into public.class_servants (class_id, servant_id, assigned_by)
  values (p_class_id, p_servant_id, auth.uid());
end;
$$;

revoke all on function public.assign_servant(uuid, uuid) from public, anon;
grant execute on function public.assign_servant(uuid, uuid) to authenticated;
