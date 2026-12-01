-- Security hardening: pin search_path on helper/trigger functions so a role
-- cannot shadow public objects by creating its own in an earlier schema.
-- Behaviour is unchanged (every object they touch is already public.*).
alter function public.touch_updated_at()                          set search_path = public, pg_temp;
alter function public.children_stamp()                            set search_path = public, pg_temp;
alter function public.attendance_years_apply_max_points()         set search_path = public, pg_temp;
alter function public.lesson_slot_label(integer, integer)         set search_path = public, pg_temp;
alter function public.lesson_break_title(text, text, text)        set search_path = public, pg_temp;
alter function public.lesson_break_summary(text, boolean, boolean) set search_path = public, pg_temp;
