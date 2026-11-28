-- Every comment on a lesson prep is kept, not only the last one. A timeline per prep:
-- أمين الخدمة's comments, the servant sending it again, and the acceptance. Written by a
-- trigger, so installed apps that only update servant_lesson_preps are recorded too.

create table public.lesson_prep_events (
  id          uuid        primary key default gen_random_uuid(),
  prep_id     uuid        not null references public.servant_lesson_preps(id) on delete cascade,
  kind        text        not null check (kind in ('comment', 'accepted', 'resent')),
  body        text,
  author_id   uuid        references public.profiles(id) on delete set null,
  -- Copied, so a servant needs no access to other people's profiles.
  author_name text,
  created_at  timestamptz not null default clock_timestamp()
);

create index lesson_prep_events_prep_idx
  on public.lesson_prep_events (prep_id, created_at);

alter table public.lesson_prep_events enable row level security;

revoke all on public.lesson_prep_events from anon, authenticated;
grant select on public.lesson_prep_events to authenticated;

create policy lpe_select on public.lesson_prep_events
for select to authenticated
using (
  public.is_admin()
  or exists (
    select 1 from public.servant_lesson_preps p
    where p.id = prep_id and p.servant_id = auth.uid()
  )
);

create or replace function public.record_prep_event()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_kind   text;
  v_body   text;
  v_author uuid;
begin
  if new.reviewed_at is not null and new.reviewed_at is distinct from old.reviewed_at
     and new.status in ('commented', 'accepted') then
    v_author := new.reviewed_by;
    if new.status = 'commented' then
      v_kind := 'comment';
      v_body := new.admin_comment;
    else
      v_kind := 'accepted';
      -- Only a comment written with this acceptance, not the one already there.
      if new.admin_comment is distinct from old.admin_comment then
        v_body := new.admin_comment;
      end if;
    end if;
  elsif old.status = 'commented' and new.status = 'pending' then
    v_kind := 'resent';
    v_author := new.servant_id;
  else
    return new;
  end if;

  insert into public.lesson_prep_events (prep_id, kind, body, author_id, author_name)
  values (new.id, v_kind, nullif(trim(v_body), ''), v_author,
          (select full_name from public.profiles where id = v_author));
  return new;
end;
$$;

revoke all on function public.record_prep_event() from public, anon, authenticated;

create trigger preps_record_event
  after update on public.servant_lesson_preps
  for each row execute function public.record_prep_event();

-- The one comment or acceptance each prep still has. Overwritten comments are gone.
insert into public.lesson_prep_events (prep_id, kind, body, author_id, author_name, created_at)
select lp.id,
       case when lp.status = 'accepted' then 'accepted' else 'comment' end,
       nullif(trim(lp.admin_comment), ''),
       lp.reviewed_by,
       p.full_name,
       coalesce(lp.reviewed_at, lp.created_at)
from public.servant_lesson_preps lp
left join public.profiles p on p.id = lp.reviewed_by
where lp.status in ('accepted', 'commented')
   or nullif(trim(lp.admin_comment), '') is not null;

-- The servant is told about every new comment, also a second one on a commented prep or one
-- written while accepting; the notice carries that comment. Otherwise as in 20261126006.
create or replace function public.notify_prep_reviewed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  insert into public.notifications (user_id, kind, title, body, ref_id)
  values (
    new.servant_id,
    'prep_reviewed',
    case new.status when 'accepted' then 'تحضيرك اتقبل 👏' else 'فيه تعليق على تحضيرك' end,
    case when new.admin_comment is not null
              and (new.status = 'commented'
                   or new.admin_comment is distinct from old.admin_comment)
         then new.admin_comment
         when new.status = 'accepted' then 'تسلم إيدك، الأمين راجع تحضيرك'
         else 'بص على تعليق الأمين على تحضيرك' end,
    new.id);
  return new;
exception when others then
  return new;
end;
$$;

drop trigger if exists preps_notify_reviewed on public.servant_lesson_preps;
create trigger preps_notify_reviewed
  after update of status on public.servant_lesson_preps
  for each row
  when (new.status in ('accepted', 'commented')
        and (old.status is distinct from new.status
             or (new.reviewed_at is distinct from old.reviewed_at
                 and (new.status = 'commented'
                      or (new.admin_comment is not null
                          and new.admin_comment is distinct from old.admin_comment)))))
  execute function public.notify_prep_reviewed();
