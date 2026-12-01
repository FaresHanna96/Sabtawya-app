# إجازة reason Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans (Native, this session).

**Goal:** أمين الخدمة cannot save an إجازة or a نشاط ترفيهي without a reason, and servants see it.

**Architecture:** Two optional columns on `lesson_breaks`, tidied by a database trigger; the
notification functions word them. The app's one break sheet asks, and `LessonBreak.title`
is the one wording for every screen.

**Spec:** `docs/superpowers/specs/2026-12-01-holiday-reason-design.md`

## Global Constraints
- إجازة: `feast` (عيد), `other` (حاجة تانية). نشاط ترفيهي: `party` (حفلة), `trip` (رحلة), `fun_day` (يوم ترفيهي), `other`. Detail at most 40 characters.
- Title: «<kind>: <feast or text>», «<kind>: رحلة», or the plain kind; same for both kinds.
- Older apps keep saving and reading. Dev database only. **No commits** without the user's OK.

## Review Focus
- Older app re-saves a holiday: its reason stays. (SQL test)
- Older app changes the kind: a reason the new kind lacks is emptied. (SQL test)
- Only the reason changes: one «changed» notice. (SQL test)
- A saved feast no longer in the list: sheet opens, asks again. (widget test)
- A long «حاجة تانية» text on a narrow phone: lessons tab does not overflow. (widget test on the no-lesson card)

### Task 1: Database
**Files:** Create `supabase/migrations/20261206001_holiday_reason.sql`, `supabase/tests/holiday_reason.sql`.
**Produces:** columns `reason text`, `reason_detail text`; `lesson_break_title(p_kind, p_reason, p_detail) returns text`.
- [ ] Write the SQL test (rolled back, ends «ALL CHECKS PASSED»).
- [ ] Write the migration: columns and checks; `lesson_breaks_tidy_reason` before insert/update; title function; `notify_lesson_break`, `notify_lesson_break_changed`, `notify_lesson_prep` based on `20261126006`; change trigger also on the two columns.

### Task 2: Model and repository
**Files:** `lib/data/models/lesson.dart`, `lib/core/config/coptic_feasts.dart`, `lib/data/repositories/lesson_repository.dart`, test `test/holiday_reason_test.dart`.
**Produces:** `enum LessonBreakReason(wire, label)`, `fromWire(Object?) → LessonBreakReason?`; `LessonBreak(reason, reasonDetail)`, `LessonBreak.title`; `LessonProgramme.breakInfoOn(DateTime) → LessonBreak?`; `kCopticFeasts: List<String>`; `setBreak(..., reason, reasonDetail)`.
- [ ] Failing tests for titles, wire parsing, programme; run; implement; run.

### Task 3: Sheet
**Files:** `lib/features/attendance/break_sheet.dart`, `app_strings.dart`, `test/no_lesson_day_test.dart`, `test/holiday_reason_test.dart`.
**Produces:** `BreakChoice.reason`, `.reasonDetail`.
- [ ] Failing widget tests: save disabled until complete for each reason; both kinds ask; existing reason preselected. Implement; run.

### Task 4: Screens
**Files:** `attendance_screen.dart`, `lesson_schedule_screen.dart`, `lesson_widgets.dart`.
- [ ] Pass the reason when saving; show `title` in banner and summary.
- [ ] `flutter analyze`, `flutter test`.

### Task 5: Dev database (after the user approves)
- [x] Isolated copy linked to `atusdmohomycgqmhoovh`; pushed; SQL test passed; `test_dev` group: 2 pass, 1 fails on inactive dev data.
