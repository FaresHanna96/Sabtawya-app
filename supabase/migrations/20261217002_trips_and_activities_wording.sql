-- «نشاطات ترفيهية» is now «الرحلات والأنشطة», and the Saturday kind «نشاط
-- ترفيهي» is «رحلة أو نشاط». A رحلة أو نشاط with a reason is called by the
-- reason alone («رحلة», «حفلة»), as the app does (LessonBreak.title). Each
-- function is as before apart from its wording. Notices already sent keep
-- their text.

create or replace function public.lesson_break_title(
  p_kind text, p_reason text, p_detail text
) returns text
language sql
immutable
set search_path = public, pg_temp
as $$
  select case
           when p_kind = 'activity' then
             coalesce(case p_reason
                        when 'trip' then 'رحلة'
                        when 'party' then 'حفلة'
                        when 'fun_day' then 'يوم ترفيهي'
                        else nullif(btrim(p_detail), '')
                      end,
                      'رحلة أو نشاط')
           else 'إجازة' || coalesce(': ' || case p_reason
                                              when 'trip' then 'رحلة'
                                              when 'party' then 'حفلة'
                                              when 'fun_day' then 'يوم ترفيهي'
                                              else p_detail
                                            end, '')
         end;
$$;

create or replace function public.attendance_records_no_break()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if exists (select 1 from public.attendance_sessions s
             where s.id = new.session_id and s.children_off) then
    raise exception 'السبت ده إجازة أو رحلة أو نشاط، مفيش حضور بيتسجّل فيه.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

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
    (5, 'events_create', 'بقيت تقدر تضيف رحلة أو نشاط جديد')
  ) as p(n, key, body)
  where p.key = any (new.permissions)
    and not (p.key = any (old.permissions))
  order by p.n;
  return new;
exception when others then
  return new;
end;
$$;
