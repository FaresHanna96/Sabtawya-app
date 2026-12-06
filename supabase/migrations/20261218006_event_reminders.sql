-- Event hub, part 6: reminders. The day before a job or a prep is due, its
-- servant is told once; the day before the payment deadline the admins are told
-- how many booked children still owe. And أمين الخدمة can nudge a servant who
-- has not started a prep.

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
  -- Only in Cairo's 5 PM hour (the cron runs at 14 and 15 UTC for summer and
  -- winter time), unless forced for a test.
  if not p_force and extract(hour from v_now) <> 17 then
    return 0;
  end if;
  v_tomorrow := v_today + 1;

  -- Jobs not done, due tomorrow, on an activity still to come.
  for r in
    select a.servant_id, e.id as event_id,
           'مسؤولية «' || j.title || '» لـ «' || e.title || '» ميعادها بكرة' as body
    from public.event_responsibilities j
    join public.events e on e.id = j.event_id and e.event_date >= v_today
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

  -- Preps asked or sent back, due tomorrow.
  for r in
    select x.servant_id, e.id as event_id,
           'تحضير «' || x.title || '» لـ «' || e.title || '» ميعاده بكرة' as body
    from public.event_preps x
    join public.events e on e.id = x.event_id and e.event_date >= v_today
    join public.profiles p on p.id = x.servant_id and p.is_active and not p.is_hidden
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

  -- The payment deadline is tomorrow: the admins hear how many still owe.
  for r in
    select e.id as event_id, e.title,
           (select count(*) from public.v_child_event_balances b
             where b.event_id = e.id and b.remaining > 0
               and (b.reserved or b.total_paid > 0)) as owing
    from public.events e
    where e.payment_deadline = v_tomorrow and e.event_date >= v_today
  loop
    continue when r.owing = 0;
    insert into public.notifications (user_id, kind, title, body, ref_id)
    select p.id, 'event_due', 'آخر ميعاد للدفع بكرة',
           '«' || r.title || '»: ' || r.owing || ' لسه ما دفعوش',
           r.event_id
    from public.profiles p
    where p.role::text = 'admin' and p.is_active and not p.is_hidden
      and not exists (
        select 1 from public.notifications n
        where n.kind = 'event_due' and n.user_id = p.id and n.ref_id = r.event_id
          and n.title = 'آخر ميعاد للدفع بكرة'
          and n.created_at > now() - interval '20 hours');
    get diagnostics v_n = row_count;
    v_sent := v_sent + v_n;
  end loop;

  return v_sent;
end;
$$;
revoke all on function public.notify_event_due(boolean, date)
  from public, anon, authenticated;

select cron.unschedule('event-due-reminder')
where exists (select 1 from cron.job where jobname = 'event-due-reminder');
select cron.schedule('event-due-reminder', '0 14,15 * * *',
                     'select public.notify_event_due()');

-- A reminder from أمين الخدمة for a prep nobody has started; at most one every
-- 6 hours per prep.
create or replace function public.nudge_event_prep(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep  public.event_preps;
  v_event public.events;
  v_body  text;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'only the admin nudges' using errcode = '42501';
  end if;
  select * into v_prep from public.event_preps where id = p_id;
  if v_prep.id is null or v_prep.status <> 'assigned' then
    raise exception 'الخادم بدأ في التحضير ده بالفعل.' using errcode = 'P0001';
  end if;
  select * into v_event from public.events where id = v_prep.event_id;
  v_body := 'أمين الخدمة بيفكّرك بتحضير «' || v_prep.title || '» لـ «'
            || v_event.title || '»';
  if exists (
       select 1 from public.notifications n
       where n.kind = 'event_prep_nudge' and n.user_id = v_prep.servant_id
         and n.ref_id = v_prep.event_id and n.body = v_body
         and n.created_at > now() - interval '6 hours') then
    raise exception 'اتبعتله تذكير من شوية، استنى شوية.' using errcode = 'P0001';
  end if;
  perform public._hub_notify(array[v_prep.servant_id], 'event_prep_nudge',
    'تذكير بتحضير', v_body, v_prep.event_id);
end;
$$;
revoke all on function public.nudge_event_prep(uuid) from public, anon;
grant execute on function public.nudge_event_prep(uuid) to authenticated;
