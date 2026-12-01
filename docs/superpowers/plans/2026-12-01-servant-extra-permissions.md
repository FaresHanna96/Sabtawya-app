# Servant Extra Permissions Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** أمين الخدمة switches four extra permissions on for a خادم, who keeps their class.

**Architecture:** A `profiles.permissions` list, enforced by `has_permission()` in row security (it replaces `is_general_servant()` at every live use, so a خادم عام holds all four). In the app `session.myClasses` keeps meaning "the classes I serve" (all classes for admin and خادم عام); a new `session.visibleClasses` carries the browsable list, and screens ask the session by ability.

**Tech Stack:** Flutter (provider, flutter_test), Supabase Postgres (RLS, plpgsql).

**Spec:** `docs/superpowers/specs/2026-12-01-servant-extra-permissions-design.md`

One change from the spec's wording: instead of adding served class ids and moving ownership code to them, `myClasses` stays "served" and browsing screens move to `visibleClasses`. Same behaviour; a missed screen then shows too little instead of offering an edit that fails.

## Global Constraints

- Keys: `view_all_classes` «كل الفصول», `attendance_all` «حضور كل الفصول», `competitions` «المسابقة», `events_all` «رحلات كل الفصول». Card title «صلاحيات إضافية».
- Any of the last three implies `view_all_classes`; turning `view_all_classes` off turns all off.
- Only a `servant` holds permissions; any other role clears them. Only the admin changes them.
- `can_access_class()` is not changed.
- A خادم عام, an admin, and a servant without permissions behave exactly as today.
- DEV database only (`atusdmohomycgqmhoovh`; the repo stays linked to prod, so run SQL from the dev copy). Nothing on production, no deploy.
- **Never commit or push without the user's say-so.** "Checkpoint" steps mean: tests green, report, leave uncommitted unless the user already approved committing.
- Flutter is `D:\dev\flutter\bin\flutter.bat`.

## Review Focus

1. A servant with only «كل الفصول» opens a trip: other classes' children must not show as unpaid (their payments are hidden from this servant) — they are not listed at all. (Task 6)
2. A servant with permissions but no class: no crash, no "add child" with an empty class list. (Tasks 2, 4)
3. A permitted servant's home numbers, badges and today's birthdays stay about their own class. (Task 7)
4. «حضور كل الفصول» removed while offline marks for another class wait to sync: the refusal lands in the sync screen's failed list, other marks still save. (Task 8, manual)
5. A service-wide reminder tapped by a «كل الفصول» servant opens all classes, not just their own. (Task 7)

---

### Task 1: Database

**Files:**
- Create: `supabase/migrations/20261205001_servant_permissions.sql`
- Test: `supabase/tests/servant_permissions.sql`

**Interfaces — Produces:** column `profiles.permissions text[] not null default '{}'`; `public.has_permission(p_key text) returns boolean`; `public.profile_has_permission(p public.profiles, p_key text) returns boolean`.

- [ ] **Step 1: List the live definitions** on dev, and edit from these (newest migration text may be stale):

```sql
select proname, pg_get_functiondef(oid) from pg_proc
 where pronamespace = 'public'::regnamespace and prosrc ~ 'general_servant';
select tablename, policyname, cmd, qual, with_check from pg_policies
 where coalesce(qual,'') || coalesce(with_check,'') ~ 'general_servant';
select viewname from pg_views where schemaname='public' and definition ~ 'general_servant';
```

- [ ] **Step 2: Write the failing test**, same shape as `supabase/tests/servant_visit_activity.sql` (a `do` block that always ends in an error; success message `ALL CHECKS PASSED`). It picks an active servant with a class, an admin, the general servant and a child of another class, switches identity with `set local role authenticated` + `request.jwt.claims`, and asserts:

| Servant holds | Allowed | Refused |
|---|---|---|
| nothing | own class as before | select other child; insert other session; select competitions; insert other event payment |
| `view_all_classes` | select other class, child, session, record; `class_health` returns all | update other child; insert other attendance; select health note of other child; competitions |
| + `attendance_all` | insert/update other session and record; `check_absence_alerts` runs | update other child |
| + `competitions` | competition select/insert/update, mark any child | update another person's mark; delete competition |
| + `events_all` | payment and reservation insert for other child | delete another person's payment |
| all four, `is_active=false` | — | everything above |

Also: servant updating own `permissions` raises `42501`; `array['attendance_all']` alone violates the check; an unknown key violates it; admin changing role to `general_servant` leaves `permissions = '{}'`; the general servant passes every "Allowed" cell with an empty list; `notify_competition_added` and `notify_absence_followup(true)` reach a permitted servant, once per day, and not an unpermitted one.

- [ ] **Step 3: Run it, expect failure** (`column "permissions" does not exist`):
`npx supabase db query --linked --file <test file>` from the dev copy.

- [ ] **Step 4: Write the migration**
  - Column plus constraint `profiles_permissions_valid`: `permissions <@ array[<four keys>]` and (`cardinality(permissions) = 0` or `'view_all_classes' = any(permissions)`).
  - `profile_has_permission`: `p.is_active and (p.role = 'general_servant' or (p.role = 'servant' and p_key = any(p.permissions)))`. `has_permission`: the same for `auth.uid()`, `stable security definer set search_path = public, pg_temp`, false when no row; grant execute to authenticated only.
  - `profiles_guard()`: add the `permissions is distinct from` refusal, message «غير مصرح لك بتغيير الصلاحية», errcode `42501`.
  - Before insert/update trigger `profiles_permissions_clear`: `new.role <> 'servant'` → `new.permissions := '{}'`.
  - Replace `is_general_servant()` by key: classes / children / attendance selects and `class_health` → `view_all_classes`; attendance insert/update and `check_absence_alerts` → `attendance_all`; competitions and competition_marks → `competitions`; event_payments and event_reservations select/insert → `events_all`. Keep every other condition of each policy. Report any use from Step 1 that fits no key before choosing one.
  - Recipient filters: service-wide arm of `notify_absence_followup` and `notify_missing_child_info` → `p.role = 'admin' or profile_has_permission(p,'view_all_classes')`; `notify_lesson_edited` and sibling lesson notices, `notify_servant_birthdays` → `view_all_classes` where they test `general_servant`; `notify_competition_added` → `competitions`. Lists `role in ('servant','general_servant')` and announcement audiences stay.
- [ ] **Step 5: Apply to dev, run the test** → `ALL CHECKS PASSED`. Re-run the other files in `supabase/tests` → same.
- [ ] **Step 6: Checkpoint**

### Task 2: Model and session

**Files:** Modify `lib/data/models/profile.dart`, `lib/state/session_controller.dart`, `lib/data/repositories/class_repository.dart`; Test `test/servant_permissions_test.dart` (new).

**Interfaces — Produces:**

```dart
enum ServantPermission { viewAllClasses, attendanceAll, competitions, eventsAll } // .wire, .label
Set<ServantPermission> togglePermission(Set<ServantPermission> current, ServantPermission p, bool on);
Profile.permissions            // Set<ServantPermission>, default empty, unknown wire values ignored
ClassRepository.servedClassIds(String servantId)  // Future<Set<String>>, via classesOfServant
// SessionController
List<ClassOverview> get myClasses;        // served; all for admin / general servant
List<ClassOverview> get visibleClasses;   // hasExtraView ? every loaded class : myClasses
bool can(ServantPermission p);            // servant only
bool get hasExtraView;                    // can(viewAllClasses)
bool get canViewAllClasses;               // isAdmin || isGeneralServant || hasExtraView
bool serves(String classId);
bool canTakeAttendance(String classId);   // isAdmin || isGeneralServant || can(attendanceAll) || serves
bool canEditChildren(String classId);     // isAdmin || (!isGeneralServant && serves)
bool get canAddChildren;                  // isAdmin || (!isGeneralServant && (!hasExtraView || myClasses.isNotEmpty))
bool get canManageCompetitions;           // isAdmin || isGeneralServant || can(competitions)
bool canHandleEvents(String classId);     // isAdmin || isGeneralServant || can(eventsAll) || serves
Set<String> get defaultClassFilter;       // hasExtraView ? my class ids : {}
Set<String>? get homeClassScope;          // hasExtraView ? my class ids : null
```

Abilities are computed from the public getters, so test fakes that override `isAdmin` / `isGeneralServant` / `myClasses` keep working.

- [ ] **Step 1: Failing tests** — parsing (`['view_all_classes','x']` → `{viewAllClasses}`; missing → empty); `togglePermission({}, eventsAll, true)` = `{viewAllClasses, eventsAll}`; turning `viewAllClasses` off → empty; for a real controller with fake repositories (pattern in `test/session_cleanup_test.dart`): a permitted servant with classes `c1` served and `c2` visible has `myClasses` = [c1], `visibleClasses` = [c1, c2], `canEditChildren('c2')` false, `canTakeAttendance('c2')` true only with `attendanceAll`; no served class → `myClasses` empty, `canAddChildren` false; general servant and plain servant unchanged and `servedClassIds` never called; permission removed then `refreshAll()` → `visibleClasses` = `myClasses`.
- [ ] **Step 2: Run** `flutter test test/servant_permissions_test.dart` → FAIL.
- [ ] **Step 3: Implement.** One private loader splits the overview, used by `_load`, `refreshAll` and `refreshClasses`; it calls `servedClassIds` only when the profile `hasExtraView`. A role other than servant ignores the list.
- [ ] **Step 4: Run** that file and `flutter test` → PASS.
- [ ] **Step 5: Checkpoint**

### Task 3: Admin sets the switches

**Files:** Modify `lib/features/servants/servant_data_screen.dart`, `servants_screen.dart`, `lib/data/repositories/servant_repository.dart`, `lib/core/l10n/app_strings.dart`; Test `test/servant_permissions_ui_test.dart` (new).

**Interfaces — Consumes:** Task 2 enum and `togglePermission`. **Produces:** `saveDetails(..., Set<ServantPermission>? permissions)` — null leaves the column out of the update.

- [ ] **Step 1: Failing widget tests** — card «صلاحيات إضافية» with four `SwitchListTile`s for a servant; absent for general servant, admin, and once the «خادم عام» chip is selected; tapping «رحلات كل الفصول» also shows «كل الفصول» on; save passes the set; unchanged save passes null; the list card shows a «صلاحيات إضافية» pill only for a permitted servant.
- [ ] **Step 2: Run** → FAIL. **Step 3: Implement** (card under the class card; one Arabic helper line per switch; permissions are sent null when the role is changing, since the database clears them). **Step 4: Run** → PASS.
- [ ] **Step 5: Checkpoint**

### Task 4: Classes and children

**Files:** Modify under `lib/features/`: `classes/classes_screen.dart` (also holds `ClassCard`), `classes/class_detail_screen.dart`, `children/children_screen.dart`, `children/child_profile_screen.dart`, `children/child_form_screen.dart`, `children/missing_info_screen.dart`, `dashboard/admin_dashboard_screen.dart`, `home/home_shell.dart` (classes tab label, search classes); Test `test/permissions_classes_test.dart` (new).

**Interfaces — Consumes:** Task 2 session getters.

- [ ] **Step 1: Failing widget tests** with a fake session (permitted servant, serves `c1`, sees `c2`): classes tab is the grid titled «الفصول» with `c1` first, not the single-class page; `c2` card offers no «record attendance» without `attendanceAll`; class page of `c2` has no menu and no add / import, class page of `c1` unchanged; profile of a `c2` child has no edit or visit-log controls; the add-child class list holds only `c1`; children screen opens filtered to `c1` and offers `c2`; missing-info opens the profile (not the form) for a `c2` child. Permitted servant with no class: grid renders, no add-child control.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** Replace each `isGeneralServant` test with `canEditChildren(classId)` / `canAddChildren`; `everyClass` = `canViewAllClasses` (also `_canOpen` in the child form); `showBadges` stays admin / general servant or `hasExtraView`; browsing lists and class-name lookups use `visibleClasses`.
- [ ] **Step 4: Run** the file and `flutter test` → PASS. **Step 5: Checkpoint**

### Task 5: Attendance

**Files:** Modify `lib/features/attendance/attendance_screen.dart`, `attendance_history_screen.dart`; Test `test/permissions_attendance_test.dart` (new).

- [ ] **Step 1: Failing tests** — permitted servant without `attendanceAll`: opens on `c1`; `c2` appears in the picker; its marks, mark-all and save do nothing, in single and «كل الفصول» views, where `c1` stays editable and save writes only `c1`. With `attendanceAll`: `c2` editable, «+ طفل جديد» offers only `c1`. Locked sheet stays locked.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** `_classes` = `visibleClasses`; default selection = first of `myClasses` (else first visible); `_canEditSheet` also requires `canTakeAttendance(sheet.session.classId)`; `_sheetsForNewChild` filters by `canEditChildren`; the «كل الفصول» choice is offered to anyone with more than one visible class, as now. A sheet shown read-only for lack of permission says «للعرض بس» in its class header.
- [ ] **Step 4: Run** → PASS, plus the existing `attendance_*` and `quick_add_child` tests. **Step 5: Checkpoint**

### Task 6: Trips and competitions

**Files:** Modify `features/events/event_detail_screen.dart`, `features/competitions/competitions_screen.dart`, `competition_detail_screen.dart`, `features/children/child_profile_screen.dart`, `features/home/more_entries.dart`, `more_screen.dart`, `launch_actions.dart`, `quick_actions.dart`, `features/search/app_search.dart`, `features/dashboard/servant_dashboard_screen.dart`, `features/notifications/notification_router.dart`; Test `test/permissions_events_competitions_test.dart` (new).

**Interfaces — Produces:** `MoreCatalog.entriesFor/topFor/groupsFor(MoreRole role, {bool competitions = false})` — true includes the «المسابقة» entry for a servant. `NotificationViewer.canManageCompetitions` (bool) added beside `isGeneralServant`.

- [ ] **Step 1: Failing tests** — viewer with `viewAllClasses` only: trip lists and exports only `c1` children and chips; profile of a `c2` child shows no trip balances. With `eventsAll`: both classes. With `competitions`: المزيد (list and search), home quick action and the `competition_added` notification open competitions; child profile shows marks. Without it: none of these, and `MoreCatalog.entriesFor(MoreRole.servant)` is unchanged.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** Filter event balances by `canHandleEvents(b.classId)` before the view, totals and export; `canManage` / `canSeeCompetitions` = `canManageCompetitions`; competition names from `visibleClasses`.
- [ ] **Step 4: Run** → PASS, plus `more_*`, `notification_router`, `event_*`. **Step 5: Checkpoint**

### Task 7: Follow-up screens and home

**Files:** Modify `features/home/more_counts.dart`, `more_screen.dart`, `features/dashboard/needs_attention_strip.dart`, `today_birthdays_section.dart`, `servant_dashboard_screen.dart`, `features/children/absence_followup_screen.dart`, `birthday_screen.dart`, `missing_info_screen.dart`, `features/calendar/calendar_screen.dart`, `features/reports/reports_screen.dart`, `features/excel/export_screen.dart`, `features/notifications/notification_router.dart`, `data/repositories/report_repository.dart`; Test `test/permissions_scope_test.dart` (new).

**Interfaces — Produces:** `MoreCounts.load(..., Set<String>? classIds)`; `ReportRepository.weeklyAttendance(String yearId, {Set<String>? classIds})`; `AbsenceFollowUpScreen(allClasses: bool = false)` and the same on `MissingInfoScreen` — true skips the default filter.

- [ ] **Step 1: Failing tests** — with `homeClassScope = {c1}`: counts and today's child birthdays and the home chart ignore `c2` (servant birthdays unchanged); absence, birthdays, missing info and reports open filtered to `c1` with `c2` selectable; follow-up log action absent on a `c2` child; a notification with no class id passes `allClasses: true`, one with a class id keeps it. With `homeClassScope = null`, results as today.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** Filter in Dart by `homeClassScope`; initial filters from `defaultClassFilter` when no initial ids and not `allClasses`; chips and export names from `visibleClasses`; calendar shows `homeClassScope` children; `BadgeBonus` takes the visible ids.
- [ ] **Step 4: Run** the file and `flutter test` → PASS.
- [ ] **Step 5: Sweep** — `grep -rn "myClasses\|isGeneralServant\|children.all(" lib` and, for each hit, confirm it means "served" or is handled; list any new finding to the user.
- [ ] **Step 6: Checkpoint**

### Task 8: End to end on dev

**Files:** Modify `test_dev/dev_rules_test.dart` (group `extra permissions`), `lib/core/config/whats_new.dart` only at release (not now).

- [ ] **Step 1:** Add dev tests with the three accounts: admin grants `view_all_classes` to the test servant → servant reads another class's child, cannot patch it, cannot post attendance there; with `attendance_all` can; servant patching own `permissions` gets `42501`; teardown restores the empty list.
- [ ] **Step 2:** `flutter test test_dev` → PASS; `flutter test` → PASS; `flutter analyze` → no new issues.
- [ ] **Step 3:** `.\build_dev.ps1` web build, serve it, and walk through as admin then servant: grant, refresh, each switch on and off, Review Focus 4 (mark another class offline, revoke, reconnect).
- [ ] **Step 4: Checkpoint** — report results; deploy and release wait for the user (release must be forced, switches granted only after it).
