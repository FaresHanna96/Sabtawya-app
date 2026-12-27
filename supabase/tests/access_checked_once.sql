-- Checks 20261231011 (the access checks run once per query) on DEV: needs an
-- admin, a servant with a class, and attendance in more than one class. Each
-- reader must see exactly the rows the rules in words allow. It always ends
-- with an error, so everything it did is rolled back: «ALL CHECKS PASSED»
-- means it passed.
do $$
declare
  v_admin   uuid;
  v_servant uuid;
  v_year    uuid;
  v_case    text;
  v_user    uuid;
  v_all     boolean;
  v_kids    boolean;
  v_want    text[];
  v_got     text[];
  v_mine    int;
  v_total   int;
begin
  select id into v_admin from public.profiles
   where role = 'admin' and is_active limit 1;
  select p.id into v_servant from public.profiles p
   where p.role = 'servant' and p.is_active
     and exists (select 1 from public.class_servants cs
                   join public.attendance_sessions s on s.class_id = cs.class_id
                   join public.attendance_records r on r.session_id = s.id
                  where cs.servant_id = p.id) limit 1;
  select id into v_year from public.attendance_years where is_current;
  assert v_admin is not null and v_servant is not null and v_year is not null,
    'the database is missing what this needs';
  update public.events set leader_id = null where leader_id = v_servant;

  foreach v_case in array array['admin', 'class', 'no_class', 'leader',
      'all_classes', 'other_permission', 'general', 'inactive'] loop
    reset role;
    perform set_config('request.jwt.claims', '', true);
    v_user := case when v_case = 'admin' then v_admin else v_servant end;
    if v_case <> 'admin' then
      update public.profiles
         set is_active = v_case <> 'inactive',
             role = (case when v_case = 'general' then 'general_servant'
                          else 'servant' end)::public.app_role,
             permissions = case v_case
               when 'all_classes' then array['view_all_classes']
               when 'other_permission' then array['events_create']
               else '{}'::text[] end
       where id = v_servant;
    end if;
    delete from public.events where title = 'رحلة اختبار';
    if v_case = 'leader' then
      insert into public.events (title, event_date, cost, year_id, created_by, leader_id)
      values ('رحلة اختبار', (now() at time zone 'Africa/Cairo')::date, 0,
              v_year, v_admin, v_servant);
    end if;
    begin
      if v_case = 'no_class' then
        delete from public.class_servants where servant_id = v_servant;
      end if;

      -- What the rules in words allow, worked out without row level security.
      v_all := v_case in ('admin', 'all_classes', 'general');
      v_kids := v_all or v_case = 'leader';
      select array_agg(x order by x) into v_want from (
        select 'class ' || c.id as x from public.classes c
         where v_all or (v_case <> 'inactive' and exists (
           select 1 from public.class_servants cs
            where cs.class_id = c.id and cs.servant_id = v_user))
        union all
        select 'child ' || c.id from public.children c
         where v_kids or (v_case <> 'inactive' and exists (
           select 1 from public.class_servants cs
            where cs.class_id = c.class_id and cs.servant_id = v_user))
        union all
        select 'session ' || s.id from public.attendance_sessions s
         where v_all or (v_case <> 'inactive' and exists (
           select 1 from public.class_servants cs
            where cs.class_id = s.class_id and cs.servant_id = v_user))
        union all
        select 'record ' || r.id from public.attendance_records r
          join public.attendance_sessions s on s.id = r.session_id
         where v_all or (v_case <> 'inactive' and exists (
           select 1 from public.class_servants cs
            where cs.class_id = s.class_id and cs.servant_id = v_user))
      ) w;

      perform set_config('request.jwt.claims',
        json_build_object('sub', v_user, 'role', 'authenticated')::text, true);
      set local role authenticated;
      select array_agg(x order by x) into v_got from (
        select 'class ' || id as x from public.classes
        union all select 'child ' || id from public.children
        union all select 'session ' || id from public.attendance_sessions
        union all select 'record ' || id from public.attendance_records
      ) g;
      reset role;
      assert v_got is not distinct from v_want, format(
        '%s: reads %s rows, should be %s', v_case,
        coalesce(cardinality(v_got), 0), coalesce(cardinality(v_want), 0));

      select count(*) into v_total from public.attendance_records;
      select count(*) into v_mine from unnest(v_got) x where x like 'record %';
      assert case when v_all then v_mine = v_total
                  when v_case in ('no_class', 'inactive') then v_mine = 0
                  else v_mine between 1 and v_total - 1 end,
        format('%s: is not set up, %s of %s records', v_case, v_mine, v_total);
      -- Undoes this case's class changes.
      raise exception using errcode = 'ZZ001';
    exception when sqlstate 'ZZ001' then null;
    end;
  end loop;

  -- Nobody without an account reads anything.
  reset role;
  perform set_config('request.jwt.claims', '{"role":"anon"}', true);
  set local role anon;
  begin
    select count(*) into v_mine from public.attendance_records;
    assert v_mine = 0, 'anon reads attendance';
  exception when insufficient_privilege then null;
  end;
  reset role;

  raise exception 'ALL CHECKS PASSED';
end;
$$;
