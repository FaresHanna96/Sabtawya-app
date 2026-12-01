-- A fifth switch: «إضافة نشاط ترفيهي» (a new entry under النشاطات). A خادم عام
-- holds it, like every switch. It needs no «كل الفصول». Editing and deleting
-- an event stay with the admin.
alter table public.profiles drop constraint if exists profiles_permissions_valid;
alter table public.profiles add constraint profiles_permissions_valid check (
  permissions <@ array['view_all_classes', 'attendance_all', 'competitions',
                       'events_all', 'events_create']::text[]
  and (not (permissions && array['attendance_all', 'competitions',
                                 'events_all']::text[])
       or 'view_all_classes' = any (permissions))
);

-- Someone other than the admin adds under their own name.
alter policy events_insert on public.events
  to authenticated
  with check (
    public.is_admin()
    or (public.has_permission('events_create') and created_by = auth.uid())
  );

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
    (4, 'events_all', 'بقيت تقدر تسجّل حجز ودفع أي مخدوم في الرحلات'),
    (5, 'events_create', 'بقيت تقدر تضيف نشاط ترفيهي جديد')
  ) as p(n, key, body)
  where p.key = any (new.permissions)
    and not (p.key = any (old.permissions))
  order by p.n;
  return new;
exception when others then
  return new;
end;
$$;
