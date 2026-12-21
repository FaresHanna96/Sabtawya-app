-- «المسابقات» can be read by the servants of a class: every مسابقة with its
-- stages and papers, and the marks and gifts of their own children. Only the
-- read rules change: who writes stays as it was (the gift of a closed stage was
-- already theirs to mark for their class).

drop policy if exists competition_groups_select on public.competition_groups;
create policy competition_groups_select on public.competition_groups
  for select to authenticated
  using ((select public.auth_role()) is not null);

drop policy if exists competition_stages_select on public.competition_stages;
create policy competition_stages_select on public.competition_stages
  for select to authenticated
  using ((select public.auth_role()) is not null);

drop policy if exists competitions_select on public.competitions;
create policy competitions_select on public.competitions
  for select to authenticated
  using ((select public.auth_role()) is not null);

-- By the child's class, not by who can read the child: a trip's leader reads
-- every child for a while, and has no business with their marks.
drop policy if exists competition_marks_select on public.competition_marks;
create policy competition_marks_select on public.competition_marks
  for select to authenticated
  using (
    (select public.is_admin())
    or (select public.has_permission('competitions'))
    or (select public.has_permission('view_all_classes'))
    or child_id in (select c.id from public.children c
                     where public.serves_class(c.class_id))
  );

drop policy if exists competition_stage_gifts_select on public.competition_stage_gifts;
create policy competition_stage_gifts_select on public.competition_stage_gifts
  for select to authenticated
  using (
    (select public.is_admin())
    or (select public.has_permission('competitions'))
    or (select public.has_permission('view_all_classes'))
    or child_id in (select c.id from public.children c
                     where public.serves_class(c.class_id))
  );
