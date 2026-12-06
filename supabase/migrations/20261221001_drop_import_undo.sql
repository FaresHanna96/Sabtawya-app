-- «التراجع عن الاستيراد» has no screen any more (removed in d01de00), yet every
-- Excel import still recorded a snapshot nobody could use. Stop recording it
-- and drop the snapshots with the functions that read them. Dropped without
-- cascade: if something did depend on one, this fails instead of taking it.

-- The same import as before (one transaction, all or nothing), minus the
-- snapshot. 'batch_id' leaves the result: the app only reads inserted/updated.
create or replace function public.import_children(
  p_inserts jsonb default '[]'::jsonb,
  p_updates jsonb default '[]'::jsonb
)
returns jsonb
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  v_inserted integer := 0;
  v_updated  integer := 0;
  v_expected integer := coalesce(jsonb_array_length(p_updates), 0);
begin
  with ins as (
    insert into public.children (
      class_id, full_name, gender, is_active, birth_date, mobile,
      mother_name, mother_mobile, father_name, father_mobile,
      confession_father, school, address, notes)
    select x.class_id, x.full_name, x.gender, true, x.birth_date, x.mobile,
           x.mother_name, x.mother_mobile, x.father_name, x.father_mobile,
           x.confession_father, x.school, x.address, x.notes
    from jsonb_to_recordset(coalesce(p_inserts, '[]'::jsonb)) as x(
      class_id uuid, full_name text, gender public.person_gender,
      birth_date date, mobile text, mother_name text, mother_mobile text,
      father_name text, father_mobile text, confession_father text,
      school text, address text, notes text)
    returning id)
  select count(*) into v_inserted from ins;

  -- Only the columns a sheet carries. is_active, the deacon flag, the visit
  -- dates and the photo are left as they are.
  update public.children c
     set class_id          = x.class_id,
         full_name         = x.full_name,
         gender            = x.gender,
         birth_date        = x.birth_date,
         mobile            = x.mobile,
         mother_name       = x.mother_name,
         mother_mobile     = x.mother_mobile,
         father_name       = x.father_name,
         father_mobile     = x.father_mobile,
         confession_father = x.confession_father,
         school            = x.school,
         address           = x.address,
         notes             = x.notes
  from jsonb_to_recordset(coalesce(p_updates, '[]'::jsonb)) as x(
    id uuid, class_id uuid, full_name text, gender public.person_gender,
    birth_date date, mobile text, mother_name text, mother_mobile text,
    father_name text, father_mobile text, confession_father text,
    school text, address text, notes text)
  where c.id = x.id;
  get diagnostics v_updated = row_count;

  -- A child the caller cannot see or change is skipped by row security
  -- without an error. Say so, and undo everything.
  if v_updated <> v_expected then
    raise exception 'تعذر تحديث % من % مخدوم، لم يُحفظ شيء',
      v_expected - v_updated, v_expected using errcode = '42501';
  end if;

  return jsonb_build_object('inserted', v_inserted, 'updated', v_updated);
end;
$$;

drop function if exists public.undo_import(uuid);
drop function if exists public.recent_import_batches();
drop function if exists public.record_import_batch(uuid[], jsonb);
drop table if exists public.import_batches;
