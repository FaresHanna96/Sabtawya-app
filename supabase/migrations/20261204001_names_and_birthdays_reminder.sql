-- Names are to be ثلاثي and every servant is to have a birth date and a
-- mobile number. The app asks for them on new entries; the database refuses nothing, it only reminds
-- whoever's data is still incomplete, every Saturday at 5 PM (Cairo):
--
--   a servant whose own name is short, or birth date or mobile is missing, is
--   told to fill it in (kind 'profile_incomplete', which opens بياناتي in every app
--   version that knows it);
--   children with a short name join the existing بيانات ناقصة reminder, for
--   their class's servant and, service-wide, the admin and general servant.

-- How many names p_name holds, a compound name counting as one. The same rule
-- as PersonName.partCount in lib/core/utils/person_name.dart: change both
-- together. A girl whose first name is ماري keeps it as a name of its own.
create or replace function public.person_name_parts(
  p_name text,
  p_gender public.person_gender default null
)
returns integer
language plpgsql
immutable
set search_path = public, pg_temp
as $$
declare
  w       text[];
  n       integer;
  i       integer := 1;
  v_parts integer := 0;
begin
  select coalesce(array_agg(t.word order by t.pos), '{}') into w
  from regexp_split_to_table(
         translate(public.person_name_key(p_name), 'چپڤکی', 'جبفكي'), '\s+')
       with ordinality as t(word, pos)
  where t.word ~ '[ء-يٱ-ۓa-z]';
  n := cardinality(w);

  while i <= n loop
    if w[i] in ('عبد', 'ابو', 'ابي', 'ام') then
      -- With nothing after it, it is not a name.
      exit when i = n;
      i := i + 1;
    elsif w[i] in ('ماري', 'مار') and i < n
          and w[i + 1] in ('جرجس', 'مينا', 'يوحنا', 'مرقس', 'بقطر', 'يعقوب', 'افرام')
          and not (i = 1 and p_gender is not distinct from 'girl') then
      i := i + 1;
    end if;
    v_parts := v_parts + 1;
    i := i + 1;
  end loop;
  return v_parts;
end;
$$;

revoke all on function public.person_name_parts(text, public.person_gender)
  from public, anon, authenticated;

-- A servant's own gaps. One reminder per person per day; p_force is for trying
-- it by hand.
create or replace function public.notify_incomplete_profiles(p_force boolean default false)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_sent  integer := 0;
begin
  if not p_force and (extract(isodow from v_now) <> 6 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  insert into public.notifications (user_id, kind, title, body)
  select g.id,
         'profile_incomplete',
         'كمّل بياناتك 🪪',
         concat_ws(' و',
           case when g.short_name then 'اكتب اسمك ثلاثي' end,
           case when g.no_birth then 'ضيف تاريخ ميلادك' end,
           case when g.no_mobile then 'ضيف رقم موبايلك' end
         ) || ' من «بياناتي».'
  from (
    select p.id,
           public.person_name_parts(p.full_name, p.gender) < 3 as short_name,
           p.birth_date is null as no_birth,
           coalesce(btrim(p.mobile), '') = '' as no_mobile
    from public.profiles p
    where p.is_active and not p.is_hidden
  ) g
  where (g.short_name or g.no_birth or g.no_mobile)
    and not exists (
      select 1 from public.notifications n
      where n.user_id = g.id and n.kind = 'profile_incomplete'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;

revoke all on function public.notify_incomplete_profiles(boolean) from public, anon, authenticated;

select cron.unschedule('saturday-incomplete-profiles')
where exists (select 1 from cron.job where jobname = 'saturday-incomplete-profiles');

select cron.schedule('saturday-incomplete-profiles', '0 14,15 * * 6',
                     'select public.notify_incomplete_profiles()');

-- The children's reminder, now counting a short name as a gap.
CREATE OR REPLACE FUNCTION public.notify_missing_child_info(p_force boolean DEFAULT false)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare
  v_now   timestamp := now() at time zone 'Africa/Cairo';
  v_today date := v_now::date;
  v_sent  integer := 0;
  v_part  integer;
begin
  if not p_force and (extract(isodow from v_now) <> 6 or extract(hour from v_now) <> 17) then
    return 0;
  end if;

  create temporary table if not exists _gaps (
    class_id uuid, no_birth bigint, short_name bigint, any_gap bigint
  ) on commit drop;
  truncate _gaps;

  insert into _gaps
  select class_id,
         count(*) filter (where no_birth),
         count(*) filter (where short_name),
         count(*) filter (where any_gap)
  from (
    select c.class_id,
           c.birth_date is null as no_birth,
           public.person_name_parts(c.full_name, c.gender) < 3 as short_name,
           (c.birth_date is null
            or public.person_name_parts(c.full_name, c.gender) < 3
            or (coalesce(btrim(c.mobile), '') = ''
                and coalesce(btrim(c.mother_mobile), '') = ''
                and coalesce(btrim(c.father_mobile), '') = '')
            or coalesce(btrim(c.mother_name), '') = ''
            or coalesce(btrim(c.father_name), '') = ''
            or coalesce(btrim(c.confession_father), '') = ''
            or coalesce(btrim(c.school), '') = ''
            or coalesce(btrim(c.address), '') = '') as any_gap
    from public.children c
    where c.is_active
  ) g
  group by class_id;

  -- A servant: their own class.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select cs.servant_id,
         'missing_info',
         'فيه بيانات ناقصة 📝',
         'فصل ' || cl.name || ': ' ||
           case when g.no_birth > 0
             then g.no_birth || ' مخدوم ناقص تاريخ الميلاد' ||
                  case when g.any_gap > g.no_birth
                       then ' و' || (g.any_gap - g.no_birth) || ' ناقص بيانات تانية'
                       else '' end
             else g.any_gap || ' مخدوم ناقص بيانات'
           end ||
           case when g.short_name > 0
             then ' (منهم ' || g.short_name || ' محتاج الاسم ثلاثي)'
             else '' end || '. يلا نكمّلها النهارده.',
         cl.id
  from public.class_servants cs
  join public.classes cl on cl.id = cs.class_id and cl.is_active
  join _gaps g on g.class_id = cl.id and g.any_gap > 0
  join public.profiles p
    on p.id = cs.servant_id and p.is_active and not p.is_hidden
       and p.role = 'servant'
  where not exists (
    select 1 from public.notifications n
    where n.user_id = cs.servant_id and n.kind = 'missing_info'
      and (n.created_at at time zone 'Africa/Cairo')::date = v_today
  );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  -- An admin or the general servant: the whole service.
  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id,
         'missing_info',
         'فيه بيانات ناقصة 📝',
         'في الخدمة ' ||
           case when t.no_birth > 0
             then t.no_birth || ' مخدوم ناقص تاريخ الميلاد' ||
                  case when t.any_gap > t.no_birth
                       then ' و' || (t.any_gap - t.no_birth) || ' ناقص بيانات تانية'
                       else '' end
             else t.any_gap || ' مخدوم ناقص بيانات'
           end ||
           case when t.short_name > 0
             then ' (منهم ' || t.short_name || ' محتاج الاسم ثلاثي)'
             else '' end || '. يلا نكمّلها النهارده.',
         null
  from public.profiles p
  cross join (
    select coalesce(sum(no_birth), 0) as no_birth,
           coalesce(sum(short_name), 0) as short_name,
           coalesce(sum(any_gap), 0) as any_gap
    from _gaps
  ) t
  where p.is_active and not p.is_hidden
    and p.role in ('admin', 'general_servant')
    and t.any_gap > 0
    and not exists (
      select 1 from public.notifications n
      where n.user_id = p.id and n.kind = 'missing_info'
        and (n.created_at at time zone 'Africa/Cairo')::date = v_today
    );
  get diagnostics v_part = row_count;
  v_sent := v_sent + v_part;

  return v_sent;
end;
$function$;
