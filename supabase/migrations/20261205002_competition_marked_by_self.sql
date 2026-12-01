-- A competition mark is always saved under the name of whoever gives it (the
-- admin excepted): the insert checked only the right to give marks.
alter policy competition_marks_upsert on public.competition_marks
  with check (
    public.is_admin()
    or (public.has_permission('competitions') and marked_by = auth.uid())
  );
