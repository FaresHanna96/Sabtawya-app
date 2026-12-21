-- A servant of a class reads only their own children's marks, so a paper that
-- none of them handed in looked as if it was never held, and it was left out
-- of their totals: a better level than the admin sees. This says if a paper
-- has any mark, and nothing about whose or how much.
--
-- Read with the paper itself: select=*,has_marks
create or replace function public.has_marks(public.competitions)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.auth_role() is not null
     and exists (select 1 from public.competition_marks m
                  where m.competition_id = $1.id);
$$;

revoke all on function public.has_marks(public.competitions) from public, anon;
grant execute on function public.has_marks(public.competitions) to authenticated;

notify pgrst, 'reload schema';
