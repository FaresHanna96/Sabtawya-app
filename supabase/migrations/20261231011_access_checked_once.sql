-- The reports ran past the 8-second limit: who the reader is was asked again
-- for every attendance record. Who can read what does not change; it is now
-- asked once per query («select» around the check), and the classes a servant
-- serves are looked up once instead of once per row.

alter policy classes_select on public.classes
  using (
    (select public.is_admin())
    or (select public.has_permission('view_all_classes'))
    or public.serves_class(id)
  );

alter policy children_select on public.children
  using (
    (select public.is_admin())
    or (select public.has_permission('view_all_classes'))
    or (select public.leads_open_event())
    or class_id in (select c.id from public.classes c
                     where public.serves_class(c.id))
  );

alter policy attendance_sessions_select on public.attendance_sessions
  using (
    (select public.is_admin())
    or (select public.has_permission('view_all_classes'))
    or class_id in (select c.id from public.classes c
                     where public.serves_class(c.id))
  );

alter policy attendance_records_select on public.attendance_records
  using (
    (select public.is_admin())
    or (select public.has_permission('view_all_classes'))
    or session_id in (select s.id from public.attendance_sessions s
                       where s.class_id in (select c.id from public.classes c
                                             where public.serves_class(c.id)))
  );
