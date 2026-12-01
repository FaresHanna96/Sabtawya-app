# Three-part names Implementation Plan

> **For agentic workers:** executed natively in the writing session (superpowers:executing-plans).

**Goal:** Require three-part names and a servant birthday, and remind people whose data is incomplete.

**Architecture:** one validator in `lib/core/utils/person_name.dart`, used by every form and the Excel
import; one migration that reminds, never rejects.

**Spec:** `docs/superpowers/specs/2026-12-01-three-part-names-design.md`

## Global Constraints
- No commit, no push, no production migration without the user's review.
- Arabic error text; RTL forms unchanged otherwise.

## Review Focus
- Girl called ماري as first name; hamza/ى variants of prefixes; extra spaces; trailing «عبد».
- Editing other fields of a short-named person; Excel update keeping a short name.

### Task 1: Validator (`test/person_name_test.dart`)
`PersonName.partCount(String, {Gender? gender})`, `PersonName.isFull(...)`,
`validatePersonName(String? value, {required String requiredMessage, String? original, Gender? gender})`.

### Task 2: Apply it (`test/name_forms_test.dart`)
`signup_screen`, `servant_invite_screen`, `servant_data_screen`, `my_profile_screen`,
`child_form_screen`, `ChildImportService.resolve`.

### Task 3: Servant birthday required on sign-up and invite (`test/name_forms_test.dart`)

### Task 4: Missing-info list shows short names (`test/missing_info_test.dart`)
`MissingField.fullName`.

### Task 5: Migration `20261204001_names_and_birthdays_reminder.sql`
`person_name_parts(text, person_gender)`, `notify_incomplete_profiles(boolean)`,
updated `notify_missing_child_info(boolean)`; check in `supabase/tests/names_reminder.sql` (dev only).

### Task 6: `flutter analyze`, `flutter test`, browser check.
