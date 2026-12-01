-- Every update notice says what is new: the notice right after a release (the release
-- script writes its own), the notice for someone who becomes active later, and the weekly
-- Friday reminder. The summary is one line, set by send_update_push.ps1 from the release's
-- «what's new» titles (lib/core/config/whats_new.dart), next to the version it describes.
-- With no summary saved the wording is as before.
-- Everything else is as in 20261126006 / 20261128001; the cron job is unchanged.

insert into public.app_config (key, value)
values ('latest_app_summary', '')
on conflict (key) do nothing;

CREATE OR REPLACE FUNCTION public.notify_update_on_activation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_version text;
  v_build   integer;
  v_until   date;
  v_summary text;
  v_body    text;
begin
  if not new.is_active or new.is_hidden then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.is_active then
    return new;
  end if;

  select nullif(value, '') into v_version from public.app_config where key = 'latest_app_version';
  select nullif(value, '')::integer into v_build from public.app_config where key = 'latest_app_build';
  select nullif(value, '')::date into v_until from public.app_config where key = 'update_reminder_until';
  select nullif(value, '') into v_summary from public.app_config where key = 'latest_app_summary';
  if v_version is null or v_until is null or (now() at time zone 'Africa/Cairo')::date > v_until then
    return new;
  end if;
  if v_build is not null and exists (
       select 1 from public.user_app_builds b where b.user_id = new.id and b.build >= v_build) then
    return new;
  end if;

  -- The same words the release script sends, so nobody gets the notice twice.
  v_body := 'دوس هنا ونزّل النسخة ' || v_version || '.'
         || coalesce(' الجديد: ' || v_summary || '.', '')
         || ' لازم التحديث عشان التطبيق يفضل شغال.';
  if not exists (select 1 from public.notifications n
                 where n.user_id = new.id and n.kind = 'app_update' and n.body = v_body) then
    insert into public.notifications (user_id, kind, title, body)
    values (new.id, 'app_update', 'فيه تحديث جديد لسبتاوية ✨', v_body);
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.notify_update_reminder(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_now     timestamp := now() at time zone 'Africa/Cairo';
  v_version text;
  v_build   integer;
  v_until   date;
  v_summary text;
  v_new     text;
  v_sent    integer := 0;
begin
  if not p_force and (extract(isodow from v_now) <> 5 or extract(hour from v_now) <> 19) then
    return 0;
  end if;

  select nullif(value, '') into v_version from public.app_config where key = 'latest_app_version';
  select nullif(value, '')::date into v_until from public.app_config where key = 'update_reminder_until';
  select nullif(value, '')::integer into v_build from public.app_config where key = 'latest_app_build';
  select nullif(value, '') into v_summary from public.app_config where key = 'latest_app_summary';
  if v_version is null or v_until is null or v_now::date > v_until then
    return 0;
  end if;
  v_new := coalesce(' الجديد: ' || v_summary || '.', '');

  insert into public.notifications (user_id, kind, title, body)
  select p.id,
         'app_update_reminder',
         'فكّرناك: حدّث سبتاوية 🔔',
         case
           when d.android then
             'نزّل النسخة ' || v_version || ' عشان التطبيق يفضل شغال.' || v_new || ' دوس هنا وحدّثه.'
           when d.web then
             'افتح سبتاوية من أيقونتها على الشاشة الرئيسية وهتتحدّث لوحدها للنسخة ' || v_version || '.' || v_new || ' لو مش عندك، ضيفها من سفاري.'
           else
             'حدّث سبتاوية للنسخة ' || v_version || ': أندرويد من sabtawya.vercel.app/apk.html، وآيفون افتح الموقع وضيفه للشاشة الرئيسية.' || v_new
         end
  from public.profiles p
  left join lateral (
    select coalesce(bool_or(t.platform = 'android'), false) as android,
           coalesce(bool_or(t.platform <> 'android'), false) as web
    from public.device_tokens t
    where t.user_id = p.id
  ) d on true
  where p.is_active and not p.is_hidden
    and not exists (
      select 1 from public.user_app_builds b
      where b.user_id = p.id and v_build is not null and b.build >= v_build
    )
    and not exists (
      select 1 from public.notifications n
      where n.user_id = p.id
        and n.kind in ('app_update', 'app_update_reminder')
        and n.created_at > now() - interval '1 day'
    );
  get diagnostics v_sent = row_count;
  return v_sent;
end;
$function$;

revoke all on function public.notify_update_reminder(boolean) from public, anon, authenticated;
