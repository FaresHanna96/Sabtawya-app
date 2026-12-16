-- Whether a child received their birthday gift: one row per child and service
-- year, so the marks start over with the new year. No row = not received yet.
create table if not exists public.child_birthday_gifts (
  child_id uuid not null references public.children (id) on delete cascade,
  year_id  uuid not null references public.attendance_years (id) on delete cascade,
  given_by uuid default auth.uid() references public.profiles (id) on delete set null,
  given_at timestamptz not null default now(),
  primary key (child_id, year_id)
);
create index if not exists child_birthday_gifts_year_idx
  on public.child_birthday_gifts (year_id);

alter table public.child_birthday_gifts enable row level security;

revoke all on public.child_birthday_gifts from anon, authenticated;
grant select, insert, delete on public.child_birthday_gifts to authenticated;

-- Whoever sees the child sees the mark (the children's own row security).
drop policy if exists child_birthday_gifts_select on public.child_birthday_gifts;
create policy child_birthday_gifts_select on public.child_birthday_gifts
  for select to authenticated
  using (exists (select 1 from public.children c where c.id = child_id));

-- The child's class servants and the admin mark it, and take a mark back.
drop policy if exists child_birthday_gifts_insert on public.child_birthday_gifts;
create policy child_birthday_gifts_insert on public.child_birthday_gifts
  for insert to authenticated
  with check (
    given_by = (select auth.uid())
    and exists (select 1 from public.children c
                where c.id = child_id and public.can_access_class(c.class_id))
  );

drop policy if exists child_birthday_gifts_delete on public.child_birthday_gifts;
create policy child_birthday_gifts_delete on public.child_birthday_gifts
  for delete to authenticated
  using (exists (select 1 from public.children c
                 where c.id = child_id and public.can_access_class(c.class_id)));
