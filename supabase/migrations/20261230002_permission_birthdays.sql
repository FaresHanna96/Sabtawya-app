-- «أعياد ميلاد كل الفصول»: a خادم the admin chooses marks the birthday gift of any
-- child. It comes with «كل الفصول», which is what shows them the other classes.
-- As with every switch, a خادم عام holds it already.
alter table public.profiles drop constraint if exists profiles_permissions_valid;
alter table public.profiles add constraint profiles_permissions_valid check (
  permissions <@ array['view_all_classes', 'attendance_all', 'competitions',
                       'events_all', 'events_create', 'tayio_fairs',
                       'birthdays_all']::text[]
  and (not (permissions && array['attendance_all', 'competitions',
                                 'events_all', 'tayio_fairs',
                                 'birthdays_all']::text[])
       or 'view_all_classes' = any (permissions))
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
    (5, 'events_create', 'بقيت تقدر تضيف رحلة أو نشاط جديد'),
    (6, 'tayio_fairs', 'بقيت تقدر تعمل معارض الطايو وتديرها'),
    (7, 'birthdays_all',
        'بقيت تقدر تتابع أعياد ميلاد كل المخدومين وتسجّل مين استلم هديته')
  ) as p(n, key, body)
  where p.key = any (new.permissions)
    and not (p.key = any (old.permissions))
  order by p.n;
  return new;
exception when others then
  return new;
end;
$$;

drop policy if exists child_birthday_gifts_insert on public.child_birthday_gifts;
create policy child_birthday_gifts_insert on public.child_birthday_gifts
  for insert to authenticated
  with check (
    given_by = (select auth.uid())
    and exists (select 1 from public.children c
                where c.id = child_id
                  and (public.can_access_class(c.class_id)
                       or public.has_permission('birthdays_all')))
  );

drop policy if exists child_birthday_gifts_delete on public.child_birthday_gifts;
create policy child_birthday_gifts_delete on public.child_birthday_gifts
  for delete to authenticated
  using (exists (select 1 from public.children c
                 where c.id = child_id
                   and (public.can_access_class(c.class_id)
                        or public.has_permission('birthdays_all'))));
