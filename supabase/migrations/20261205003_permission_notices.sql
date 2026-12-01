-- A خادم is told about each extra permission added to them: one notice per
-- switch (pushed like every notice). Removing a switch says nothing.
create or replace function public.notify_permissions_added()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.notifications (user_id, kind, title, body)
  select new.id, 'permission_' || p.key, 'صلاحية جديدة 🔑',
         p.body || '. ربنا يبارك خدمتك'
  from (values
    (1, 'view_all_classes',
        'بقيت تقدر تشوف كل الفصول والمخدومين والحضور والتقارير'),
    (2, 'attendance_all', 'بقيت تقدر تسجّل حضور أي فصل'),
    (3, 'competitions', 'بقيت تقدر تضيف المسابقات وتسجّل درجاتها'),
    (4, 'events_all', 'بقيت تقدر تسجّل حجز ودفع أي مخدوم في الرحلات')
  ) as p(n, key, body)
  where p.key = any (new.permissions)
    and not (p.key = any (old.permissions))
  order by p.n;
  return new;
exception when others then
  return new;
end;
$$;

revoke all on function public.notify_permissions_added() from public, anon;

drop trigger if exists profiles_notify_permissions on public.profiles;
create trigger profiles_notify_permissions
  after update on public.profiles
  for each row
  when (new.is_active and new.permissions is distinct from old.permissions)
  execute function public.notify_permissions_added();
