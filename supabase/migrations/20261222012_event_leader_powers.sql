-- The activity's leader runs it like أمين الخدمة: jobs, preps, editing it,
-- money of every class, and «مين جاي؟» for everyone. Deleting the activity and
-- choosing its leader stay the admin's. The leader also gets the admin's pushes
-- for it, and each side hears what the other changed.
-- Functions below are copied from their latest version; only who may call
-- them, and the push to the other side, changed.

-- ================================================================ helpers

-- An admin, or the activity's (active) leader.
create or replace function public.can_manage_event(p_event uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(public.is_admin(), false)
      or coalesce(public.is_event_leader(p_event), false);
$$;
revoke all on function public.can_manage_event(uuid) from public, anon;
grant execute on function public.can_manage_event(uuid) to authenticated;

-- The caller leads an activity that is coming or ended less than a week ago:
-- they then see every class's children, to book and collect for all of them.
create or replace function public.leads_open_event()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.events e
    join public.profiles p on p.id = e.leader_id and p.is_active
    where e.leader_id = auth.uid()
      and coalesce(e.return_date, e.event_date)
          >= (now() at time zone 'Africa/Cairo')::date - 7);
$$;
revoke all on function public.leads_open_event() from public, anon;
grant execute on function public.leads_open_event() to authenticated;

-- What one manager did, told to the other side: the leader when an admin acted,
-- the admins when the leader did. Never the person acting; the same line at
-- most once an hour.
create or replace function public._hub_tell_managers(
  p_kind text, p_title text, p_body text, p_event uuid
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if exists (
    select 1 from public.notifications n
    where n.kind = p_kind and n.ref_id = p_event and n.body = p_body
      and n.created_at > now() - interval '1 hour') then
    return;
  end if;
  if coalesce(public.is_admin(), false) then
    perform public._hub_notify(
      array(select e.leader_id from public.events e
             where e.id = p_event and e.leader_id is not null),
      p_kind, p_title, p_body, p_event);
  elsif public.is_event_leader(p_event) then
    perform public.notify_admins(p_kind, p_title, p_body, p_event);
  end if;
end;
$$;
revoke all on function public._hub_tell_managers(text, text, text, uuid)
  from public, anon, authenticated;

-- ================================================================ the activity

drop policy if exists "events_update" on public.events;
create policy "events_update" on public.events
  for update using (public.can_manage_event(id))
  with check (public.can_manage_event(id));

-- The leader edits the activity but not who leads it, who made it or its year.
create or replace function public.events_guard_leader_edit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null and not coalesce(public.is_admin(), false)
     and (new.leader_id is distinct from old.leader_id
          or new.created_by is distinct from old.created_by
          or new.year_id is distinct from old.year_id) then
    raise exception 'أمين الخدمة بس اللي يغيّر قائد النشاط.' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists events_guard_leader_edit on public.events;
create trigger events_guard_leader_edit
  before update on public.events
  for each row execute function public.events_guard_leader_edit();

-- An edit of the activity's facts is told to the other side.
create or replace function public.events_notify_edit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if auth.uid() is not null
     and (new.title, new.event_date, new.return_date, new.place, new.map_url,
          new.meet_time, new.return_time, new.capacity, new.cost,
          new.payment_deadline, new.kind, new.description)
         is distinct from
         (old.title, old.event_date, old.return_date, old.place, old.map_url,
          old.meet_time, old.return_time, old.capacity, old.cost,
          old.payment_deadline, old.kind, old.description) then
    perform public._hub_tell_managers('event_leader', 'اتعدّلت بيانات النشاط ✏️',
      public._hub_actor_name() || ' عدّل بيانات «' || new.title || '»', new.id);
  end if;
  return new;
exception when others then
  return new;
end;
$$;

drop trigger if exists events_notify_edit on public.events;
create trigger events_notify_edit
  after update on public.events
  for each row execute function public.events_notify_edit();

-- ================================================================ money

alter policy ep_select on public.event_payments
  using (public.is_admin() or public.has_permission('events_all')
    or public.is_event_leader(event_id) or exists (
    select 1 from public.children ch
    where ch.id = event_payments.child_id
      and public.serves_class(ch.class_id)
  ));

alter policy ep_insert on public.event_payments
  with check (public.is_admin() or public.has_permission('events_all')
    or public.is_event_leader(event_id) or exists (
    select 1 from public.children ch
    where ch.id = event_payments.child_id
      and public.serves_class(ch.class_id)
  ));

drop policy if exists ep_delete on public.event_payments;
create policy ep_delete on public.event_payments
  for delete to authenticated
  using (
    public.is_admin()
    or public.is_event_leader(event_id)
    or (paid_by = auth.uid() and public.auth_role() is not null)
  );

alter policy er_select on public.event_reservations
  using (public.is_admin() or public.has_permission('events_all')
    or public.is_event_leader(event_id) or exists (
    select 1 from public.children ch
    where ch.id = event_reservations.child_id
      and public.serves_class(ch.class_id)
  ));

alter policy er_insert on public.event_reservations
  with check (public.is_admin() or public.has_permission('events_all')
    or public.is_event_leader(event_id) or exists (
    select 1 from public.children ch
    where ch.id = event_reservations.child_id
      and public.serves_class(ch.class_id)
  ));

drop policy if exists er_delete on public.event_reservations;
create policy er_delete on public.event_reservations
  for delete to authenticated
  using (
    public.is_admin()
    or public.is_event_leader(event_id)
    or (reserved_by = auth.uid() and public.auth_role() is not null)
  );

-- The leader sees every class's children while their activity is on.
alter policy children_select on public.children
  using (public.is_admin() or public.serves_class(class_id)
    or public.has_permission('view_all_classes') or public.leads_open_event());

-- ================================================================ jobs


-- Admin, the activity's leader, or one of the servants the job is on.
create or replace function public.is_job_member(p_job uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.auth_role() is not null
     and (coalesce(public.is_admin(), false)
          or coalesce(public.is_event_leader(
               (select r.event_id from public.event_responsibilities r
                 where r.id = p_job)), false))
      or exists (
        select 1 from public.event_responsibility_assignees a
        where a.responsibility_id = p_job and a.servant_id = auth.uid());
$$;

create or replace function public.assign_responsibility(
  p_event    uuid,
  p_title    text,
  p_note     text,
  p_due      date,
  p_servants uuid[]
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event public.events;
  v_id    uuid;
  v_ids   uuid[];
begin
  if not public.can_manage_event(p_event) then
    raise exception 'only the admin or the leader assigns' using errcode = '42501';
  end if;
  select * into v_event from public.events where id = p_event;
  if v_event.id is null then
    raise exception 'النشاط مش موجود.' using errcode = 'P0001';
  end if;
  if p_title is null or btrim(p_title) = '' then
    raise exception 'اكتب اسم المسؤولية.' using errcode = 'P0001';
  end if;

  insert into public.event_responsibilities
    (event_id, title, note, due_date, created_by)
  values (p_event, btrim(p_title), nullif(btrim(coalesce(p_note, '')), ''),
          p_due, auth.uid())
  returning id into v_id;

  select coalesce(array_agg(p.id), '{}') into v_ids
  from public.profiles p
  where p.id = any (coalesce(p_servants, '{}'))
    and p.is_active and not p.is_hidden
    and p.role::text in ('servant', 'general_servant');

  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  select v_id, unnest(v_ids);

  perform public._hub_notify(v_ids, 'resp_assigned', 'مسؤولية جديدة 📋',
    btrim(p_title) || ' — ' || v_event.title
      || coalesce(' (قبل ' || to_char(p_due, 'YYYY-MM-DD') || ')', ''),
    p_event);
  perform public._hub_tell_managers('resp_changed', 'مسؤولية جديدة في النشاط',
    public._hub_actor_name() || ' وزّع «' || btrim(p_title) || '» ('
      || v_event.title || ')', p_event);
  return v_id;
end;
$$;

create or replace function public.set_responsibility_assignees(
  p_id       uuid,
  p_servants uuid[]
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job     public.event_responsibilities;
  v_title   text;
  v_want    uuid[] := coalesce(p_servants, '{}');
  v_had     uuid[];
  v_added   uuid[];
  v_removed uuid[];
begin
  if not public.can_manage_event((select event_id from public.event_responsibilities where id = p_id)) then
    raise exception 'only the admin changes who is on a job' using errcode = '42501';
  end if;
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    raise exception 'المسؤولية مش موجودة.' using errcode = 'P0001';
  end if;
  select coalesce(array_agg(distinct s), '{}') into v_want from unnest(v_want) s;
  if exists (
       select 1 from unnest(v_want) s
       where not exists (
         select 1 from public.profiles p
         where p.id = s and p.is_active and not p.is_hidden
           and p.role::text in ('servant', 'general_servant'))) then
    raise exception 'خادم من اللي اخترتهم مش متاح.' using errcode = 'P0001';
  end if;

  select coalesce(array_agg(servant_id), '{}') into v_had
    from public.event_responsibility_assignees where responsibility_id = p_id;
  select coalesce(array_agg(s), '{}') into v_added
    from unnest(v_want) s where not (s = any (v_had));
  select coalesce(array_agg(s), '{}') into v_removed
    from unnest(v_had) s where not (s = any (v_want));

  delete from public.event_responsibility_assignees
   where responsibility_id = p_id and servant_id = any (v_removed);
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  select p_id, s from unnest(v_added) s;

  select title into v_title from public.events where id = v_job.event_id;
  perform public._hub_notify(v_added, 'resp_handover', 'اتسلّمت مسؤولية 📋',
    '«' || v_job.title || '» — ' || v_title || ' (من ' || public._hub_actor_name() || ')',
    v_job.event_id);
  perform public._hub_notify(v_removed, 'resp_changed', 'اتشالت منك مسؤولية',
    '«' || v_job.title || '» — ' || v_title || ' بقت مع خادم تاني',
    v_job.event_id);
  perform public._hub_tell_managers('resp_changed', 'اتغيّر مين على مسؤولية',
    public._hub_actor_name() || ' غيّر مين على «' || v_job.title || '» ('
      || v_title || ')', v_job.event_id);
end;
$$;

create or replace function public.hand_over_responsibility(
  p_id   uuid,
  p_to   uuid,
  p_mode text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job   public.event_responsibilities;
  v_title text;
  v_admin boolean := public.can_manage_event((select event_id from public.event_responsibilities where id = p_id));
begin
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    raise exception 'المسؤولية مش موجودة.' using errcode = 'P0001';
  end if;
  if not public.is_job_member(p_id) then
    raise exception 'not your job' using errcode = '42501';
  end if;
  if p_mode not in ('transfer', 'helper') then
    raise exception 'bad mode' using errcode = 'P0001';
  end if;
  if p_to = auth.uid() then
    raise exception 'مينفعش تسلّمها لنفسك.' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.event_responsibility_assignees
              where responsibility_id = p_id and servant_id = p_to) then
    raise exception 'الخادم ده عليه المسؤولية دي أصلاً.' using errcode = 'P0001';
  end if;
  if not exists (
       select 1 from public.profiles p
       where p.id = p_to and p.is_active and not p.is_hidden
         and p.role::text in ('servant', 'general_servant')) then
    raise exception 'الخادم ده مش متاح.' using errcode = 'P0001';
  end if;

  if p_mode = 'transfer' then
    if v_admin then
      delete from public.event_responsibility_assignees where responsibility_id = p_id;
    else
      delete from public.event_responsibility_assignees
       where responsibility_id = p_id and servant_id = auth.uid();
    end if;
  end if;
  insert into public.event_responsibility_assignees (responsibility_id, servant_id)
  values (p_id, p_to);

  select title into v_title from public.events where id = v_job.event_id;
  perform public._hub_notify(array[p_to], 'resp_handover',
    case p_mode when 'helper' then 'اتضفت مساعد 🤝' else 'اتسلّمت مسؤولية 📋' end,
    '«' || v_job.title || '» — ' || v_title || ' (من ' || public._hub_actor_name() || ')',
    v_job.event_id);
  perform public._hub_notify_admins_once('resp_handover', 'مسؤولية اتسلّمت',
    public._hub_actor_name() || case p_mode when 'helper'
      then ' ضاف مساعد في «' else ' سلّم «' end || v_job.title || '» ('
      || v_title || ')', v_job.event_id);
end;
$$;

create or replace function public.remove_responsibility(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_job public.event_responsibilities;
  v_ids uuid[];
begin
  if not public.can_manage_event((select event_id from public.event_responsibilities where id = p_id)) then
    raise exception 'only the admin or the leader removes' using errcode = '42501';
  end if;
  select * into v_job from public.event_responsibilities where id = p_id;
  if v_job.id is null then
    return;
  end if;
  select coalesce(array_agg(servant_id), '{}') into v_ids
    from public.event_responsibility_assignees where responsibility_id = p_id;
  delete from public.event_responsibilities where id = p_id;
  perform public._hub_notify(v_ids, 'resp_changed', 'اتشالت مسؤولية',
    '«' || v_job.title || '» اتشالت من النشاط', v_job.event_id);
  perform public._hub_tell_managers('resp_changed', 'اتشالت مسؤولية',
    public._hub_actor_name() || ' شال «' || v_job.title || '» ('
      || (select title from public.events where id = v_job.event_id) || ')',
    v_job.event_id);
end;
$$;


-- ================================================================ preps


create or replace function public.assign_event_prep(
  p_event uuid, p_servants uuid[], p_title text, p_brief text, p_due date
) returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event    public.events;
  v_id       uuid;
  v_title    text := btrim(coalesce(p_title, ''));
  v_servants uuid[];
begin
  if not public.can_manage_event(p_event) then
    raise exception 'only the admin assigns a prep' using errcode = '42501';
  end if;
  select * into v_event from public.events where id = p_event;
  if v_event.id is null then
    raise exception 'النشاط مش موجود.' using errcode = 'P0001';
  end if;
  if v_title = '' then
    raise exception 'اكتب موضوع التحضير.' using errcode = 'P0001';
  end if;
  v_servants := public._valid_prep_servants(p_servants);
  if exists (
       select 1 from public.event_preps x
       join public.event_prep_servants s on s.prep_id = x.id
       where x.event_id = p_event and s.servant_id = any (v_servants)
         and lower(x.title) = lower(v_title) and x.status <> 'accepted') then
    raise exception 'التحضير ده مطلوب من خادم من دول بالفعل.' using errcode = 'P0001';
  end if;

  insert into public.event_preps (event_id, assigned_by, title, brief, due_date)
  values (p_event, auth.uid(), v_title,
          nullif(btrim(coalesce(p_brief, '')), ''), p_due)
  returning id into v_id;
  insert into public.event_prep_servants (prep_id, servant_id)
  select v_id, s from unnest(v_servants) s;

  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (v_id, 'assigned', nullif(btrim(coalesce(p_brief, '')), ''),
          auth.uid(), public._hub_actor_name());

  perform public._hub_notify(v_servants, 'prep_assigned',
    'تحضير مطلوب منك: ' || v_title,
    'طُلب منك «' || v_title || '» لـ «' || v_event.title || '»'
      || case when cardinality(v_servants) > 1
              then ' (مع ' || (cardinality(v_servants) - 1) || ' كمان)' else '' end
      || case when p_due is null then '' else ' قبل ' || p_due::text end,
    p_event);
  perform public._hub_tell_managers('resp_changed', 'تحضير جديد في النشاط',
    public._hub_actor_name() || ' طلب تحضير «' || v_title || '» ('
      || v_event.title || ')', p_event);
  return v_id;
end;
$$;

create or replace function public.set_event_prep_servants(
  p_id uuid, p_servants uuid[]
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep    public.event_preps;
  v_event   public.events;
  v_want    uuid[];
  v_had     uuid[];
  v_added   uuid[];
  v_removed uuid[];
  v_from    text;
  v_to      text;
begin
  if not public.can_manage_event((select event_id from public.event_preps where id = p_id)) then
    raise exception 'only the admin moves a prep' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null then
    raise exception 'التحضير مش موجود.' using errcode = 'P0001';
  end if;
  if v_prep.status not in ('assigned', 'commented') then
    raise exception 'التحضير ده اتبعت أو اتقبل، مينفعش يتغيّر.' using errcode = 'P0001';
  end if;
  v_want := public._valid_prep_servants(p_servants);
  v_had := public._prep_servants(p_id);
  select coalesce(array_agg(s), '{}') into v_added
    from unnest(v_want) s where not (s = any (v_had));
  select coalesce(array_agg(s), '{}') into v_removed
    from unnest(v_had) s where not (s = any (v_want));
  if cardinality(v_added) = 0 and cardinality(v_removed) = 0 then
    return;
  end if;
  if exists (
       select 1 from public.event_preps x
       join public.event_prep_servants s on s.prep_id = x.id
       where x.event_id = v_prep.event_id and x.id <> p_id
         and s.servant_id = any (v_added)
         and lower(x.title) = lower(v_prep.title) and x.status <> 'accepted') then
    raise exception 'التحضير ده مطلوب من خادم من دول بالفعل.' using errcode = 'P0001';
  end if;

  select string_agg(full_name, '، ' order by full_name) into v_from
    from public.profiles where id = any (v_had);
  select string_agg(full_name, '، ' order by full_name) into v_to
    from public.profiles where id = any (v_want);

  delete from public.event_prep_servants
   where prep_id = p_id and servant_id = any (v_removed);
  insert into public.event_prep_servants (prep_id, servant_id)
  select p_id, s from unnest(v_added) s;
  -- All new hands: it starts again as asked (a helper added does not).
  if not (v_had && v_want) then
    update public.event_preps
       set status = 'assigned', admin_comment = null, submitted_at = null
     where id = p_id;
  end if;

  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (p_id, 'reassigned', coalesce(v_from, '') || ' ← ' || coalesce(v_to, ''),
          auth.uid(), public._hub_actor_name());

  select * into v_event from public.events where id = v_prep.event_id;
  perform public._hub_notify(v_added, 'prep_assigned',
    'تحضير مطلوب منك: ' || v_prep.title,
    'طُلب منك «' || v_prep.title || '» لـ «' || v_event.title || '»'
      || case when v_prep.due_date is null then ''
              else ' قبل ' || v_prep.due_date::text end,
    v_prep.event_id);
  perform public._hub_notify(v_removed, 'resp_changed', 'اتشال منك تحضير',
    '«' || v_prep.title || '» لـ «' || v_event.title || '» بقى مع خادم تاني',
    v_prep.event_id);
  perform public._hub_tell_managers('resp_changed', 'تحضير اتنقل',
    public._hub_actor_name() || ' نقل «' || v_prep.title || '» ('
      || v_event.title || ')', v_prep.event_id);
end;
$$;

create or replace function public.cancel_event_prep(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep public.event_preps;
begin
  if not public.can_manage_event((select event_id from public.event_preps where id = p_id)) then
    raise exception 'only the admin cancels a prep' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null then
    return;
  end if;
  if v_prep.status <> 'assigned' then
    raise exception 'الخادم بدأ في التحضير ده، مينفعش يتلغي.' using errcode = 'P0001';
  end if;
  delete from public.event_preps where id = p_id;
  perform public._hub_tell_managers('resp_changed', 'اتلغى تحضير',
    public._hub_actor_name() || ' لغى «' || v_prep.title || '» ('
      || (select title from public.events where id = v_prep.event_id) || ')',
    v_prep.event_id);
end;
$$;

create or replace function public.nudge_event_prep(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep     public.event_preps;
  v_event    public.events;
  v_body     text;
  v_servants uuid[];
begin
  if not public.can_manage_event((select event_id from public.event_preps where id = p_id)) then
    raise exception 'only the admin nudges' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or v_prep.status <> 'assigned' then
    raise exception 'الخادم بدأ في التحضير ده بالفعل.' using errcode = 'P0001';
  end if;
  select * into v_event from public.events where id = v_prep.event_id;
  v_servants := public._prep_servants(p_id);
  v_body := case when coalesce(public.is_admin(), false) then 'أمين الخدمة'
                   else public._hub_actor_name() end
            || ' بيفكّرك بتحضير «' || v_prep.title || '» لـ «'
            || v_event.title || '»';
  if exists (
       select 1 from public.notifications n
       where n.kind = 'event_prep_nudge' and n.user_id = any (v_servants)
         and n.ref_id = v_prep.event_id and n.body = v_body
         and n.created_at > now() - interval '6 hours') then
    raise exception 'اتبعتله تذكير من شوية، استنى شوية.' using errcode = 'P0001';
  end if;
  perform public._hub_notify(v_servants, 'event_prep_nudge',
    'تذكير بتحضير', v_body, v_prep.event_id);
end;
$$;

create or replace function public.review_event_prep(
  p_id uuid, p_status text, p_comment text
) returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep    public.event_preps;
  v_event   public.events;
  v_comment text := nullif(btrim(coalesce(p_comment, '')), '');
begin
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or not public.can_review_event(v_prep.event_id) then
    raise exception 'only a reviewer reviews a prep' using errcode = '42501';
  end if;
  -- Nobody accepts a prep they are on (a leader may also be asked for one).
  if public.is_prep_servant(p_id) then
    raise exception 'you cannot review your own prep' using errcode = '42501';
  end if;
  if p_status not in ('commented', 'accepted') then
    raise exception 'invalid status' using errcode = 'P0001';
  end if;
  if v_prep.status <> 'pending' then
    raise exception 'التحضير ده اتراجع أو اتبعت تاني، حدّث الصفحة' using errcode = 'P0001';
  end if;
  if p_status = 'commented' and v_comment is null then
    raise exception 'اكتب التعليق قبل الإرجاع.' using errcode = 'P0001';
  end if;

  update public.event_preps
     set status = p_status, admin_comment = v_comment,
         reviewed_by = auth.uid(), reviewed_at = now()
   where id = p_id;
  insert into public.event_prep_events (prep_id, kind, body, author_id, author_name)
  values (p_id, case when p_status = 'accepted' then 'accepted' else 'comment' end,
          v_comment, auth.uid(), public._hub_actor_name());

  select * into v_event from public.events where id = v_prep.event_id;
  perform public._hub_notify(public._prep_servants(p_id), 'event_prep_reviewed',
    case when p_status = 'accepted' then 'اتقبل تحضيرك ✅' else 'تعليق على تحضيرك' end,
    '«' || v_prep.title || '» لـ «' || v_event.title || '»'
      || case when v_comment is null then '' else ': ' || v_comment end,
    v_prep.event_id);
  -- The other reviewer (the leader, or the admins) hears it too.
  perform public._hub_tell_managers('event_prep_reviewed',
    case when p_status = 'accepted' then 'اتقبل تحضير ✅' else 'اترجع تحضير بتعليق' end,
    public._hub_actor_name()
      || case when p_status = 'accepted' then ' قبل «' else ' رجّع «' end
      || v_prep.title || '» (' || v_event.title || ')',
    v_prep.event_id);
end;
$$;


-- ================================================================ «مين جاي؟»


create or replace function public.event_rsvp_list(p_event uuid)
returns table (
  full_name text,
  choice    smallint
)
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select p.full_name, r.choice
  from public.profiles p
  left join public.event_rsvps r on r.event_id = p_event and r.user_id = p.id
  where (public.can_run_event_rsvp() or public.is_event_leader(p_event))
    and p.is_active and not p.is_hidden
    and (r.user_id is not null
         or p.role::text in ('servant', 'general_servant'))
  order by p.full_name;
$$;

create or replace function public.ask_event_rsvp(p_event uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_e    public.events;
  v_all  boolean := public.asks_all_servants(auth.uid())
                  or public.is_event_leader(p_event);
  v_sent integer;
begin
  if public.auth_role() is null then
    raise exception 'not allowed to ask' using errcode = '42501';
  end if;
  select * into v_e from public.events where id = p_event;
  if v_e.id is null
     or v_e.event_date < (now() at time zone 'Africa/Cairo')::date then
    raise exception 'النشاط ده عدّى، الردود اتقفلت.' using errcode = 'P0001';
  end if;

  insert into public.event_rsvp_askers (event_id, user_id)
  values (p_event, auth.uid())
  on conflict (event_id, user_id) do update set asked_at = now();

  insert into public.notifications (user_id, kind, title, body, ref_id)
  select p.id, 'event_rsvp', 'جاي معانا؟ 🎉',
         v_e.title || ' — ' || to_char(v_e.event_date, 'YYYY-MM-DD'),
         p_event
  from public.profiles p
  where p.is_active and not p.is_hidden and p.id <> auth.uid()
    and p.role::text in ('servant', 'general_servant')
    and (v_all or public.share_a_class(auth.uid(), p.id))
    and not exists (
      select 1 from public.event_rsvps r
      where r.event_id = p_event and r.user_id = p.id)
    and not exists (
      select 1 from public.notifications n
      where n.kind in ('event_rsvp', 'event_added') and n.ref_id = p_event
        and n.user_id = p.id
        and n.created_at > now() - interval '1 day');
  get diagnostics v_sent = row_count;

  return v_sent;
end;
$$;

create or replace function public.notify_rsvp_answer()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_e      public.events;
  v_name   text;
  v_choice text := case new.choice
                     when 0 then 'جاي'
                     when 1 then 'مش جاي'
                     else 'لسه مش عارف'
                   end;
  v_asker  uuid;
  v_all    boolean;
  v_notice uuid;
  v_since  timestamptz;
  v_count  int;
  v_title  text;
  v_body   text;
begin
  if tg_op = 'UPDATE' and new.choice is not distinct from old.choice then
    return new;
  end if;

  select * into v_e from public.events where id = new.event_id;
  if v_e.id is null then
    return new;
  end if;
  select full_name into v_name from public.profiles where id = new.user_id;

  for v_asker in
    select k.user_id from public.event_rsvp_askers k
    join public.profiles p on p.id = k.user_id and p.is_active
    where k.event_id = new.event_id and k.user_id <> new.user_id
    union
    select p.id from public.profiles p
    where p.id = v_e.leader_id and p.is_active and p.id <> new.user_id
  loop
    v_all := public.asks_all_servants(v_asker) or v_asker = v_e.leader_id;
    if not v_all and not public.share_a_class(v_asker, new.user_id) then
      continue;
    end if;

    v_notice := null;
    v_since  := null;
    v_count  := null;
    select o.notice_id, o.since into v_notice, v_since
    from public.open_answer_notice(v_asker, 'rsvp_answer', v_e.id) o;

    if v_notice is not null then
      select count(*) into v_count
      from public.event_rsvps r
      where r.event_id = v_e.id
        and r.user_id <> v_asker
        and r.answered_at >= v_since
        and (v_all or public.share_a_class(v_asker, r.user_id));
    end if;

    if coalesce(v_count, 1) <= 1 then
      v_title := 'ردّ على «مين جاي؟» 🎉';
      v_body  := coalesce(v_name, 'خادم')
                 || case when tg_op = 'UPDATE' then ' غيّر ردّه: ' else ': ' end
                 || v_choice || ' — ' || v_e.title;
    else
      v_title := 'ردود على «مين جاي؟» 🎉';
      v_body  := v_e.title || ': ' || public.answers_phrase(v_count)
                 || ' لحد دلوقتي، آخرهم ' || coalesce(v_name, 'خادم')
                 || ': ' || v_choice;
    end if;

    perform public.put_answer_notice(
      v_asker, 'rsvp_answer', v_e.id, v_notice, v_title, v_body);
  end loop;
  return new;
exception when others then
  return new;
end;
$$;


-- ================================================================ reminders


create or replace function public.notify_event_due(
  p_force boolean default false,
  p_today date default null
)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now      timestamp := now() at time zone 'Africa/Cairo';
  v_today    date := coalesce(p_today, v_now::date);
  v_tomorrow date;
  v_sent     integer := 0;
  v_n        integer;
  r          record;
begin
  if not p_force and extract(hour from v_now) <> 17 then
    return 0;
  end if;
  v_tomorrow := v_today + 1;

  for r in
    select a.servant_id, e.id as event_id,
           'مسؤولية «' || j.title || '» لـ «' || e.title || '» ميعادها بكرة' as body
    from public.event_responsibilities j
    join public.events e on e.id = j.event_id and coalesce(e.return_date, e.event_date) >= v_today
    join public.event_responsibility_assignees a on a.responsibility_id = j.id
    join public.profiles p on p.id = a.servant_id and p.is_active and not p.is_hidden
    where j.state <> 'done' and j.due_date = v_tomorrow
  loop
    if not exists (
         select 1 from public.notifications n
         where n.kind = 'event_due' and n.user_id = r.servant_id
           and n.ref_id = r.event_id and n.body = r.body
           and n.created_at > now() - interval '20 hours') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (r.servant_id, 'event_due', 'ميعاد بكرة ⏰', r.body, r.event_id);
      v_sent := v_sent + 1;
    end if;
  end loop;

  for r in
    select ps.servant_id, e.id as event_id,
           'تحضير «' || x.title || '» لـ «' || e.title || '» ميعاده بكرة' as body
    from public.event_preps x
    join public.events e on e.id = x.event_id and coalesce(e.return_date, e.event_date) >= v_today
    join public.event_prep_servants ps on ps.prep_id = x.id
    join public.profiles p on p.id = ps.servant_id and p.is_active and not p.is_hidden
    where x.status in ('assigned', 'commented') and x.due_date = v_tomorrow
  loop
    if not exists (
         select 1 from public.notifications n
         where n.kind = 'event_due' and n.user_id = r.servant_id
           and n.ref_id = r.event_id and n.body = r.body
           and n.created_at > now() - interval '20 hours') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (r.servant_id, 'event_due', 'ميعاد بكرة ⏰', r.body, r.event_id);
      v_sent := v_sent + 1;
    end if;
  end loop;

  for r in
    select e.id as event_id, e.title,
           (select count(*) from public.v_child_event_balances b
             where b.event_id = e.id and b.remaining > 0
               and (b.reserved or b.total_paid > 0)) as owing
    from public.events e
    where e.payment_deadline = v_tomorrow and coalesce(e.return_date, e.event_date) >= v_today
  loop
    continue when r.owing = 0;
    insert into public.notifications (user_id, kind, title, body, ref_id)
    select p.id, 'event_due', 'آخر ميعاد للدفع بكرة',
           '«' || r.title || '»: ' || r.owing || ' لسه ما دفعوش',
           r.event_id
    from public.profiles p
    where (p.role::text = 'admin'
           or p.id = (select e.leader_id from public.events e where e.id = r.event_id))
      and p.is_active and not p.is_hidden
      and not exists (
        select 1 from public.notifications n
        where n.kind = 'event_due' and n.user_id = p.id and n.ref_id = r.event_id
          and n.title = 'آخر ميعاد للدفع بكرة'
          and n.created_at > now() - interval '20 hours');
    get diagnostics v_n = row_count;
    v_sent := v_sent + v_n;
  end loop;

  -- The activity is tomorrow: its leader and the servants going hear it once,
  -- with where and when to meet when those were set.
  for r in
    select u.user_id, e.id as event_id,
           case e.kind when 'trip' then 'الرحلة بكرة 🚌'
                       when 'conference' then 'المؤتمر بكرة ⛺'
                       when 'spiritual' then 'اليوم الروحي بكرة 🙏'
                       else 'النشاط بكرة 📅' end as title,
           '«' || e.title || '» بكرة'
             || coalesce(' • التجمع ' || to_char(e.meet_time, 'HH12:MI')
                  || case when e.meet_time < '12:00' then ' ص' else ' م' end, '')
             || coalesce(' • ' || nullif(trim(e.place), ''), '') as body
    from public.events e
    cross join lateral (
      select e.leader_id as user_id where e.leader_id is not null
      union
      select v.user_id from public.event_rsvps v
       where v.event_id = e.id and v.choice = 0
    ) u
    join public.profiles p on p.id = u.user_id and p.is_active and not p.is_hidden
    where e.event_date = v_tomorrow
  loop
    if not exists (
         select 1 from public.notifications n
         where n.kind = 'event_tomorrow' and n.user_id = r.user_id
           and n.ref_id = r.event_id
           and n.created_at > now() - interval '20 hours') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (r.user_id, 'event_tomorrow', r.title, r.body, r.event_id);
      v_sent := v_sent + 1;
    end if;
  end loop;

  return v_sent;
end;
$$;

revoke all on function public.notify_event_due(boolean, date)
  from public, anon, authenticated;

create or replace function public.event_hub_summaries()
returns jsonb
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(jsonb_object_agg(e.id, jsonb_build_object(
    'jobs_total', (select count(*) from public.event_responsibilities r
                    where r.event_id = e.id),
    'jobs_done', (select count(*) from public.event_responsibilities r
                   where r.event_id = e.id and r.state = 'done'),
    'preps_total', (select count(*) from public.event_preps x
                     where x.event_id = e.id),
    'preps_accepted', (select count(*) from public.event_preps x
                        where x.event_id = e.id and x.status = 'accepted'),
    'my_open_jobs', (select count(*) from public.event_responsibilities r
                      where r.event_id = e.id and r.state <> 'done'
                        and exists (select 1
                              from public.event_responsibility_assignees a
                              where a.responsibility_id = r.id
                                and a.servant_id = auth.uid())),
    'my_preps_todo', (select count(*) from public.event_preps x
                       where x.event_id = e.id and public.is_prep_servant(x.id)
                         and x.status = 'assigned'),
    'my_preps_returned', (select count(*) from public.event_preps x
                           where x.event_id = e.id and public.is_prep_servant(x.id)
                             and x.status = 'commented'),
    'i_lead', public.is_event_leader(e.id),
    'my_rsvp', (select v.choice from public.event_rsvps v
                 where v.event_id = e.id and v.user_id = auth.uid()),
    'leader_id', e.leader_id,
    'booked', public.event_booked_count(e.id),
    'checked_in', (select count(*) from public.event_checkins k
                    where k.event_id = e.id))), '{}'::jsonb)
  from public.events e
  where public.auth_role() is not null
    and e.event_date >= current_date - 30;
$$;


do $$
declare
  f text;
begin
  foreach f in array array[
    'assign_responsibility(uuid, text, text, date, uuid[])',
    'set_responsibility_assignees(uuid, uuid[])',
    'hand_over_responsibility(uuid, uuid, text)',
    'remove_responsibility(uuid)',
    'assign_event_prep(uuid, uuid[], text, text, date)',
    'set_event_prep_servants(uuid, uuid[])',
    'cancel_event_prep(uuid)',
    'nudge_event_prep(uuid)',
    'review_event_prep(uuid, text, text)',
    'event_rsvp_list(uuid)',
    'ask_event_rsvp(uuid)',
    'is_job_member(uuid)',
    'event_hub_summaries()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
