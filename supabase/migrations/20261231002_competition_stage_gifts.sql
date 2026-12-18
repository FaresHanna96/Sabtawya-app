-- Gifts of each مرحلة of a مسابقة:
--  * «قفل المرحلة»: whoever runs the competitions closes a stage once it is
--    over, and may open it again. Only a closed stage's gifts are marked.
--  * One row per child and stage that received the gift. No row = not yet.
--    Deleting the stage takes its marks; opening it again keeps them.

alter table public.competition_stages
  add column if not exists closed_at timestamptz,
  add column if not exists closed_by uuid references public.profiles (id) on delete set null;

-- Stages are written only by functions: this one closes or opens one.
create or replace function public.set_competition_stage_closed(
  p_stage uuid, p_closed boolean)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not (public.is_admin() or public.has_permission('competitions')) then
    raise exception 'مش مسموح لك تقفل المرحلة' using errcode = '42501';
  end if;
  update public.competition_stages
     set closed_at = case when p_closed then coalesce(closed_at, now()) end,
         closed_by = case when p_closed then coalesce(closed_by, auth.uid()) end
   where id = p_stage;
  if not found then
    raise exception 'المرحلة دي اتحذفت' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.set_competition_stage_closed(uuid, boolean)
  from public, anon;
grant execute on function public.set_competition_stage_closed(uuid, boolean)
  to authenticated;

create table if not exists public.competition_stage_gifts (
  child_id uuid not null references public.children (id) on delete cascade,
  stage_id uuid not null references public.competition_stages (id) on delete cascade,
  given_by uuid default auth.uid() references public.profiles (id) on delete set null,
  given_at timestamptz not null default now(),
  primary key (child_id, stage_id)
);
create index if not exists competition_stage_gifts_stage_idx
  on public.competition_stage_gifts (stage_id);

alter table public.competition_stage_gifts enable row level security;

revoke all on public.competition_stage_gifts from anon, authenticated;
grant select, insert, delete on public.competition_stage_gifts to authenticated;

-- Whoever sees the child sees the mark (the children's own row security).
drop policy if exists competition_stage_gifts_select on public.competition_stage_gifts;
create policy competition_stage_gifts_select on public.competition_stage_gifts
  for select to authenticated
  using (exists (select 1 from public.children c where c.id = child_id));

-- Whoever runs the competitions marks it, and so does the child's class
-- servant; either may take a mark back.
drop policy if exists competition_stage_gifts_insert on public.competition_stage_gifts;
create policy competition_stage_gifts_insert on public.competition_stage_gifts
  for insert to authenticated
  with check (
    given_by = (select auth.uid())
    and exists (select 1 from public.competition_stages s
                where s.id = stage_id and s.closed_at is not null)
    and exists (select 1 from public.children c
                where c.id = child_id
                  and (public.is_admin()
                       or public.has_permission('competitions')
                       or public.can_access_class(c.class_id)))
  );

drop policy if exists competition_stage_gifts_delete on public.competition_stage_gifts;
create policy competition_stage_gifts_delete on public.competition_stage_gifts
  for delete to authenticated
  using (exists (select 1 from public.children c
                 where c.id = child_id
                   and (public.is_admin()
                        or public.has_permission('competitions')
                        or public.can_access_class(c.class_id))));
