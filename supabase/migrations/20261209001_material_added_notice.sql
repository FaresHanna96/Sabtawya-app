-- When a servant adds a وسيلة إيضاح (a link, a picture or a PDF) to a lesson, the other
-- servants of that grade hear about it: the servants of that grade's classes and the
-- general servants, never the one who added it. A material for every grade (grade null)
-- goes to every servant. Tapping the notice opens that week in the lessons programme
-- (ref_id is a lesson of that slot, as for the other lesson notices). A failed notice
-- never blocks the insert.

create or replace function public.notify_material_added()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'lesson_changed',
         'فيه وسيلة إيضاح جديدة تساعدك في الدرس 💡',
         coalesce(new.author_name, 'واحد من الخدام') || ' ضاف «' || new.title || '» لدرس '
           || public.lesson_slot_label(new.coptic_month, new.week)
           || case when new.grade is not null then ' لصف ' || new.grade else '' end
           || ' — بصّ عليها وانت بتحضّر 😊',
         (select l.id from public.lessons l
           where l.coptic_month = new.coptic_month and l.week = new.week
             and (new.grade is null or l.grade = new.grade)
           order by l.grade limit 1)
  from public.profiles p
  where p.is_active and not p.is_hidden
    and p.id is distinct from new.created_by
    and (
      p.role = 'general_servant'
      or (p.role = 'servant' and (
            new.grade is null
            or exists (
              select 1
              from public.class_servants cs
              join public.classes c on c.id = cs.class_id and c.is_active
              where cs.servant_id = p.id
                and substring(c.name from '^\s*([3-6])') = new.grade::text)))
    );
  return new;
exception when others then
  return new;
end;
$$;

revoke all on function public.notify_material_added() from public, anon, authenticated;

drop trigger if exists lesson_materials_notify_added on public.lesson_materials;
create trigger lesson_materials_notify_added
  after insert on public.lesson_materials
  for each row execute function public.notify_material_added();
