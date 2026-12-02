-- The admin hears about a new prep when its first file arrives, not when the empty
-- row is created.
--
-- Before: the notice «تحضير جديد مستنيك» was sent on insert of the prep row. The app
-- creates the row first and uploads the files afterwards, so the admin was told
-- before there was anything to open, and a file added later to a row that already
-- existed told nobody.
--
-- Now: the first file of a pending prep sends it. A prep with comments still goes
-- through resubmit_prep (its own notice), and adding files to an accepted or
-- commented prep stays silent. A failed notice never blocks the upload.

create or replace function public.notify_prep_first_file()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_prep public.servant_lesson_preps;
  v_name text;
begin
  select * into v_prep from public.servant_lesson_preps where id = new.prep_id;
  if v_prep.id is null or v_prep.status <> 'pending' then
    return new;
  end if;

  -- Only the first file: nothing of this prep is older, and among files saved
  -- together (one request) only the one with the smallest id speaks.
  if exists (select 1 from public.servant_lesson_prep_photos f
             where f.prep_id = new.prep_id and f.created_at < new.created_at)
     or exists (select 1 from public.servant_lesson_prep_photos f
                where f.prep_id = new.prep_id and f.created_at = new.created_at
                  and f.id < new.id) then
    return new;
  end if;

  select full_name into v_name from public.profiles where id = v_prep.servant_id;
  perform public.notify_admins(
    'prep_submitted', 'تحضير جديد مستنيك',
    coalesce(v_name, 'خادم') || ' بعت تحضير الدرس', v_prep.id);
  return new;
exception when others then
  return new;
end;
$$;

revoke all on function public.notify_prep_first_file() from public, anon, authenticated;

drop trigger if exists preps_notify_submitted on public.servant_lesson_preps;
drop trigger if exists prep_photos_notify_first on public.servant_lesson_prep_photos;
create trigger prep_photos_notify_first
  after insert on public.servant_lesson_prep_photos
  for each row execute function public.notify_prep_first_file();
