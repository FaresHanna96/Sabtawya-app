-- «يلا نفتقدهم» (Sunday) as in 20261211001, with two fixes:
-- * a child already called or visited since Saturday (after last coming) is
--   left out, so the names match the page it opens (those sit under «تم»);
-- * the sentence reads plainly: «غاب امبارح 5 من مخدوميك في فصل «5 ولاد»: …»
--   instead of «فصل 5 ولاد: 5 من ولادك …».
create or replace function public.notify_absence_followup(p_force boolean default false)
returns integer
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_day   date := v_today - ((extract(isodow from v_today)::integer + 1) % 7);
  v_when  text;
  v_year  uuid;
  v_sent  integer := 0;
  v_part  integer;
begin
  if not p_force and (extract(isodow from v_now) <> 7 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  select id into v_year from public.attendance_years where is_current limit 1;
  if v_year is null then
    return 0;
  end if;

  v_when := case v_today - v_day
              when 0 then 'النهارده'
              when 1 then 'امبارح'
              else 'السبت اللي فات'
            end;

  create temporary table if not exists _absent_child (
    class_id uuid, child_name text, streak bigint, servant_id uuid
  ) on commit drop;
  truncate _absent_child;

  insert into _absent_child
  select s.class_id, s.child_name, s.absent_streak,
         -- Followed only by someone still serving this class.
         (select cs.servant_id
            from public.children c
            join public.class_servants cs
              on cs.class_id = c.class_id and cs.servant_id = c.follow_servant_id
            join public.profiles p
              on p.id = cs.servant_id and p.is_active and not p.is_hidden
                 and p.role = 'servant'
           where c.id = s.child_id)
  from public.v_child_attendance_streak s
  where s.year_id = v_year and s.absent_streak >= 1
    -- Already called or visited since Saturday: the page shows them as done.
    and not exists (
      select 1 from public.child_visit_logs v
      where v.child_id = s.child_id and v.visit_date >= v_day
        and (s.last_present_date is null or v.visit_date >= s.last_present_date)
    )
    and exists (
      select 1 from public.attendance_sessions ses
      where ses.class_id = s.class_id and ses.year_id = v_year
        and ses.session_date = v_day
        and exists (select 1 from public.attendance_records rec where rec.session_id = ses.id)
        and not exists (
          select 1 from public.lesson_breaks b
          where b.break_date = ses.session_date
            and not (b.kind = 'activity' and b.attendance_taken))
    );

  -- A servant: each class of theirs.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         -- «غاب امبارح 2 من مخدوميك في فصل «5 ولاد»: أ، ب. نطمن عليهم الأسبوع ده.»
         case
           when m.mine > 0 then
             case when m.mine = 1 then 'غاب ' || v_when || ' واحد من مخدوميك'
                  else 'غاب ' || v_when || ' ' || m.mine || ' من مخدوميك'
             end || ' في فصل «' || cl.name || '»: ' ||
             array_to_string(m.my_names, '، ') ||
             case when m.mine > 3 then ' وغيرهم' else '' end ||
             case when m.split and m.free > 0
                  then '. وكمان ' ||
                       case when m.free = 1 then 'واحد' else m.free::text end ||
                       ' ملهمش خادم متابع'
                  else '' end
           else
             'غاب ' || v_when || ' ' ||
             case when m.free = 1 then 'مخدوم واحد'
                  when m.free = 2 then 'مخدومين'
                  when m.free <= 10 then m.free || ' مخدومين'
                  else m.free || ' مخدوم'
             end ||
             case when m.split then ' ملهمش خادم متابع' else '' end ||
             ' في فصل «' || cl.name || '»: ' ||
             array_to_string(m.free_names, '، ') ||
             case when m.free > 3 then ' وغيرهم' else '' end
         end || '. نطمن عليهم الأسبوع ده.',
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  cross join lateral (
    select
      count(*) filter (where a.servant_id = cs.servant_id) as mine,
      (array_agg(a.child_name order by a.streak desc, a.child_name)
         filter (where a.servant_id = cs.servant_id))[1:3] as my_names,
      count(*) filter (where a.servant_id is null) as free,
      (array_agg(a.child_name order by a.streak desc, a.child_name)
         filter (where a.servant_id is null))[1:3] as free_names,
      exists (select 1 from public.children c
               where c.class_id = cl.id and c.is_active
                 and c.follow_servant_id is not null) as split
    from _absent_child a
    where a.class_id = cl.id
  ) m
  where (m.mine > 0 or m.free > 0)
    and not exists (
      select 1 from public.notifications n
      where n.user_id = cs.servant_id and n.kind = 'absence_followup'
        and n.ref_id = cl.id
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  -- An admin or the general servant: the whole service.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id,
         'absence_followup',
         'يلا نفتقدهم ❤️',
         'غاب ' || v_when || ' ' ||
           case when t.absent = 1 then 'مخدوم واحد'
                when t.absent = 2 then 'مخدومين'
                when t.absent <= 10 then t.absent || ' مخدومين'
                else t.absent || ' مخدوم'
           end || ' في الخدمة ولسه محدش افتقدهم. نطمن عليهم الأسبوع ده.',
         null
  from public.profiles p
  cross join (
    select count(*) as absent
    from _absent_child a
    join public.classes cl on cl.id = a.class_id
  ) t
  where p.is_active and not p.is_hidden
    and p.role in ('admin', 'general_servant')
    and t.absent > 0
    and not exists (
      select 1 from public.notifications n
      where n.user_id = p.id and n.kind = 'absence_followup'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  return v_sent;
end;
$function$;

revoke all on function public.notify_absence_followup(boolean) from public, anon, authenticated;
