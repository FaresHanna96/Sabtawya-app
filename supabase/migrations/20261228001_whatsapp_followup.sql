-- «تسجيل افتقاد» by WhatsApp: a third follow-up type next to a call and a
-- home visit. On the child it counts as the last "phone" follow-up (the app
-- writes it there); only the history keeps that it was WhatsApp.

alter table public.child_visit_logs
  drop constraint if exists child_visit_logs_visit_type_check;
alter table public.child_visit_logs
  add constraint child_visit_logs_visit_type_check
  check (visit_type in ('phone', 'whatsapp', 'home'));

-- Co-servants' notice names the WhatsApp follow-up too.
CREATE OR REPLACE FUNCTION public.notify_coservants_visit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_name  text;
  v_class uuid;
begin
  if auth.uid() is null then return new; end if;
  select full_name, class_id into v_name, v_class
  from public.children where id = new.child_id;
  if v_class is null or not public.actor_serves_class(v_class) then
    return new;
  end if;
  perform public.notify_class_servants(
    v_class, auth.uid(), 'class_activity', 'جديد في فصلك 👀',
    public.actor_name() || ' سجّل افتقاد ' ||
      case new.visit_type
        when 'phone' then '(اتصال)'
        when 'whatsapp' then '(واتساب)'
        else '(زيارة)'
      end ||
      ' لـ ' || v_name,
    v_class, null, new.child_id);
  return new;
exception when others then
  return new;
end;
$function$;
