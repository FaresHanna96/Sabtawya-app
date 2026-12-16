-- Takes the grades sheet's marks in: the year's setup, deleting the old tests
-- and the marks, all together or nothing.
--  * [p_marks] is [{stage, paper, childId, mark}], the stage and the paper
--    counted from 0 in the order of the setup.
--  * [p_setup] null: the year is set up already.
--  * [p_delete]: papers outside the stages only.
--  * A mark already in the app is never changed, so importing again only adds
--    what is missing.
create or replace function public.import_competition_marks(
  p_year uuid, p_version text, p_setup jsonb, p_delete uuid[], p_marks jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_setup jsonb;
  v_rows  jsonb;
  v_sent  int;
  v_added int;
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'الاستيراد لأمين الخدمة بس' using errcode = '42501';
  end if;
  perform 1 from public.attendance_years where id = p_year for no key update;
  if not found then
    raise exception 'السنة مش موجودة' using errcode = 'P0002';
  end if;
  perform 1 from public.competitions where year_id = p_year for update;
  v_setup := public.competition_setup(p_year);
  if p_version is distinct from (v_setup ->> 'version') then
    raise exception 'حد تاني عدّل المسابقات. افتح الصفحة تاني' using errcode = 'PT409';
  end if;

  if exists (
    select 1 from unnest(p_delete) d
     where not exists (select 1 from public.competitions c
                        where c.id = d and c.year_id = p_year and c.stage_id is null)
  ) then
    raise exception 'الحذف للمسابقات اللي من غير مرحلة بس' using errcode = '23514';
  end if;
  delete from public.competitions where id = any (p_delete);

  if p_setup is not null then
    v_setup := public.save_competition_setup(
      p_year, public.competition_setup(p_year) ->> 'version', p_setup);
  end if;

  -- Each mark with its paper's id.
  select coalesce(jsonb_agg(jsonb_build_object(
           'paper', v_setup #>> array['stages', m ->> 'stage', 'papers', m ->> 'paper', 'id'],
           'child', m ->> 'childId',
           'mark', m -> 'mark')), '[]'::jsonb), count(*)
    into v_rows, v_sent
    from jsonb_array_elements(coalesce(p_marks, '[]'::jsonb)) m;
  if exists (select 1 from jsonb_array_elements(v_rows) r where r ->> 'paper' is null) then
    raise exception 'المسابقة أو المرحلة مش موجودة' using errcode = '23514';
  end if;
  if v_sent <> (select count(distinct (r ->> 'paper', r ->> 'child'))
                  from jsonb_array_elements(v_rows) r) then
    raise exception 'فيه مخدوم متكرر في الشيت' using errcode = '23514';
  end if;

  insert into public.competition_marks (competition_id, child_id, mark, marked_by)
  select (r ->> 'paper')::uuid, (r ->> 'child')::uuid, (r ->> 'mark')::smallint, auth.uid()
    from jsonb_array_elements(v_rows) r
  on conflict (competition_id, child_id) do nothing;
  get diagnostics v_added = row_count;

  return jsonb_build_object('added', v_added, 'kept', v_sent - v_added);
end;
$$;

revoke all on function public.import_competition_marks(uuid, text, jsonb, uuid[], jsonb)
  from public, anon;
grant execute on function public.import_competition_marks(uuid, text, jsonb, uuid[], jsonb)
  to authenticated;
