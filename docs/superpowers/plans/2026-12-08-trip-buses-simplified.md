# Trip Buses Simplified Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Buses become one «الأتوبيسات» screen (tabs «التوزيع | الركوب») with
one way in, edited by admin, trip leader and chosen helpers; the special bus
jobs and the seven bus migrations collapse into one.

**Architecture:** One rewritten migration (`20261222014_event_buses.sql`)
holds the final bus schema plus a helpers table and drops the bus-job
machinery. In the app a new `BusesScreen` hosts today's bus plan card and
today's boarding list as two tabs; the overview step and trip-day button open
it; bus code is removed from «المهام».

**Tech Stack:** Flutter (provider), Supabase Postgres (security-definer RPCs,
RLS), SQL check scripts in `supabase/tests`.

**Spec:** `docs/superpowers/specs/2026-12-08-trip-buses-simplified-design.md`

## Global Constraints

- Dev Supabase project only: `atusdmohomycgqmhoovh`. Never touch prod
  (`fxclufgfkvfrhdleyndf`); the repo's CLI link points at prod, so run SQL on
  dev through the Supabase MCP (`execute_sql` / `apply_migration` with
  project `atusdmohomycgqmhoovh`).
- Never commit or push: each «Commit» step means *stop, show the diff, and
  ask the user to commit*.
- User-facing text is Egyptian Arabic in `AppStrings`; reuse the spec's words
  exactly: «الأتوبيسات», «التوزيع», «الركوب», «بيساعد في التوزيع»,
  «حجز الأتوبيسات».
- Helper notifications reuse kind `'event_leader'` (router already opens the
  activity's overview: `notification_router.dart:170`).
- Permissions are enforced in SQL, never only in the UI.

## Review Focus

1. A helper is removed while they have the bus screen open → their next edit
   is refused by the server with the Arabic «مش مسموح» message, not a crash.
   (Task 1 SQL test: removed helper's `set_event_bus_count` raises 42501.)
2. «هيحتاج أتوبيسات» turned off after buses were set → no bus step, no gold
   button, no bus anything on the overview. (Task 4 widget test.)
3. A class servant whose class has no bus yet → the step does nothing, no
   empty screen. (`sees_buses` false; Task 1 SQL + Task 4 widget test.)
4. Admin picks themself or the leader as helper → accepted, no notification
   to self (`_hub_notify` already skips `auth.uid()`). (Task 1 SQL test.)
5. Trip of several days (conference) → opening tab is «الركوب» on every day
   of the window, «التوزيع» the day after the window. (Task 3 unit test.)

---

### Task 0: Start from a clean tree

- [ ] **Step 1:** Ask the user to commit the current uncommitted changes
  (`trip_day_screen.dart`, `event_prep_aids.dart`, `app_strings.dart`, their
  tests). Do not continue until `git status --short` is empty.

### Task 1: One bus migration with helpers (dev)

**Files:**
- Rewrite: `supabase/migrations/20261222014_event_buses.sql`
- Delete: `supabase/migrations/20261222015_bus_job.sql` … `20261222020_class_servant_sees_bus.sql` (6 files)
- Create: `supabase/tests/event_buses.sql`

**Interfaces:**
- Produces (SQL):
  - table `event_bus_helpers(event_id uuid → events on delete cascade, servant_id uuid → profiles on delete cascade, added_by uuid, created_at timestamptz default now(), primary key (event_id, servant_id))`, RLS on, select for `auth_role() is not null`, no direct writes.
  - `set_event_bus_helpers(p_event uuid, p_servants uuid[]) returns void` — only `can_manage_event(p_event)`, else `raise '…' errcode '42501'`; replaces the list; `_hub_notify(<newly added>, 'event_leader', 'بتساعد في توزيع الأتوبيسات 🚌', 'إنت بتساعد في توزيع أتوبيسات «<title>»', p_event)`.
  - `can_edit_buses(p_event) = can_manage_event(p_event) or exists helper row for auth.uid()`.
  - `event_bus_list(p_event)` = 020's version plus `'helpers': [{id, name}]` (visible to whoever sees the plan).
  - `event_bus_state(p_event)` = 018's keys plus `'sees_buses'`: `can_edit_buses or my_event_bus is not null or the caller's class has a bus in this event`.
  - `event_job_list` = 015's version without `kind` in its output.
  - Unchanged from 014–020's final versions: `event_buses`, `event_bus_classes`, `_child_bus`, `my_event_bus`, `_can_check_in_all`, `can_check_in`, `set_event_bus_count/leader/classes`, `event_checkin_list`, `set_event_checkin`, `events.needs_buses` + `events_needs_buses_default` trigger.
  - Gone: `event_responsibilities.kind` (+ its check, `event_responsibilities_one_bus_job`, `event_responsibilities_one_bus_booking`), `_ensure_bus_job`, `events_bus_job` (trigger and function), `_bus_job_required`, `event_responsibilities_keep_bus` (trigger and function), `set_responsibility_kind`.

- [ ] **Step 1: Write `supabase/tests/event_buses.sql`** in the style of
  `supabase/tests/servant_permissions.sql` (one `do $$` block, made-up users,
  `set_config('request.jwt.claims', …)` + `set local role authenticated` to
  act as a user, ends with `raise exception 'ALL CHECKS PASSED'`). Checks:
  - a servant who is not admin/leader/helper: `set_event_bus_count` raises 42501;
  - admin calls `set_event_bus_helpers(event, [s1])` → s1 gets one `event_leader` notification; s1 can `set_event_bus_count(event, 2)` and `set_event_checkin` for a child of any class;
  - s1 calling `set_event_bus_helpers` raises 42501;
  - admin calls `set_event_bus_helpers(event, [])` → s1's `set_event_bus_count` raises 42501 again;
  - admin adds themself as helper → no notification row for the admin;
  - a bus leader can tick a child on their bus and gets an error for a child on another bus;
  - a class servant whose class is on bus 1 gets `sees_buses = true` and only bus 1 in `event_bus_list`; a class servant whose class has no bus gets `sees_buses = false`;
  - turning `needs_buses` on creates no rows in `event_responsibilities`;
  - `select count(*) from information_schema.columns where table_name = 'event_responsibilities' and column_name = 'kind'` = 0.

- [ ] **Step 2: Run it on dev to see it fail**
  Run (MCP `execute_sql`, project `atusdmohomycgqmhoovh`) the file's text.
  Expected: an error about `set_event_bus_helpers` not existing.

- [ ] **Step 3: Write the merged migration.** Build it from the final
  versions in 014–020 (read each; later files win). Make every statement
  safe to rerun on dev (`create … if not exists`, `create or replace`,
  `drop … if exists`). Before dropping `kind`, add this dev-only move (a
  no-op on prod, where no such rows exist):
  ```sql
  insert into public.event_bus_helpers (event_id, servant_id, added_by)
  select r.event_id, a.servant_id, r.created_by
  from public.event_responsibilities r
  join public.event_responsibility_assignees a on a.responsibility_id = r.id
  where r.kind = 'bus'
  on conflict do nothing;
  ```
  Then delete the six later migration files.

- [ ] **Step 4: Apply to dev and tidy its history**
  MCP `execute_sql` on dev with the migration's text, then:
  ```sql
  delete from supabase_migrations.schema_migrations
   where version in ('20261222015','20261222016','20261222017',
                     '20261222018','20261222019','20261222020');
  ```
  Expected: success; `list_migrations` on dev ends at `20261222014 event_buses`.

- [ ] **Step 5: Run the SQL test again**
  Expected: `ALL CHECKS PASSED`.

- [ ] **Step 6: Commit checkpoint** — ask the user to commit
  (`feat: one bus migration with bus helpers`).

### Task 2: Data layer

**Files:**
- Modify: `lib/data/models/event_hub.dart` (`EventBusPlan`, `EventHubSummary`, `EventResponsibility`)
- Modify: `lib/data/repositories/event_hub_repository.dart`
- Test: `test/event_hub_models_test.dart`

**Interfaces:**
- Produces:
  - `EventBusPlan.helpers: List<HubServant>` (parsed from `helpers`, `[]` when missing).
  - `EventHubSummary.seesBuses: bool` (from `sees_buses`, default `false`).
  - `EventHubRepository.setBusHelpers(String eventId, List<String> servantIds) → Future<void>` calling `set_event_bus_helpers` with `p_event`, `p_servants`.
  - Removed: `EventResponsibility.isBusJob`, `.isBusBooking`, `.isBusKind`; `EventHubRepository.setJobKind`.

- [ ] **Step 1: Write failing tests** in `test/event_hub_models_test.dart`:
  `EventBusPlan.fromMap({'buses': [], 'classes': [], 'helpers': [{'id': 's1', 'name': 'مينا'}]}).helpers.single.name == 'مينا'`;
  `EventBusPlan.fromMap({}).helpers` is empty;
  `EventHubSummary.fromMap({...,'sees_buses': true}).seesBuses` is true and false when missing.
- [ ] **Step 2: Run** `flutter test test/event_hub_models_test.dart` — Expected: FAIL (no `helpers` / `seesBuses`).
- [ ] **Step 3: Implement** the fields and `setBusHelpers`; delete the bus-job members. Fix the compile errors this leaves only where they are pure deletions; the screens are rewritten in Tasks 3–4 (it is fine for the app not to build until Task 4).
- [ ] **Step 4: Run** the same test — Expected: PASS.

### Task 3: `BusesScreen` with «التوزيع | الركوب»

**Files:**
- Create: `lib/features/events/buses_screen.dart`
- Modify: `lib/features/events/trip_day_screen.dart` → becomes `BusBoardingView` (body only, no `Scaffold`/app bar/«manage buses» icon); keep the file name.
- Modify: `lib/features/events/event_buses_card.dart` → delete `BusJobScreen`, `BusSetupScreen`; `EventBusesCard` gains the helpers row.
- Modify: `lib/core/l10n/app_strings.dart`
- Test: `test/buses_screen_test.dart` (new), move cases from `test/trip_day_screen_test.dart` and `test/event_buses_card_test.dart` onto the new widgets.

**Interfaces:**
- Consumes: `EventBusPlan.helpers`, `EventHubRepository.setBusHelpers`, `pickServants(...)` (`responsibility_sheets.dart:777`), `isTripDayWindow` (`event_look.dart:46`).
- Produces:
  - `enum BusTab { plan, boarding }`
  - `List<BusTab> busTabs({required bool canTick})` → `[plan, boarding]` when `canTick`, else `[plan]`.
  - `BusTab openingBusTab(List<BusTab> tabs, Event event, {DateTime? today})` → `boarding` when it is in `tabs` and `isTripDayWindow(event.eventDate, until: event.endDate, today: today)`, else `plan`.
  - `BusesScreen({required Event event, required bool canEdit, required bool canTick, required bool canPickHelpers, BusTab? initialTab, EventHubRepository hubRepo, EventRepository repo, DateTime? today})`; title «الأتوبيسات», event title under it; tab bar only when two tabs.
  - `BusBoardingView({required Event event, EventRepository repo})`.
  - `EventBusesCard({..., bool canPickHelpers = false})` showing «بيساعد في التوزيع» with names and, when `canPickHelpers`, an «اختار» button → `pickServants(multiple: true, current: helper ids)` → `setBusHelpers`.

- [ ] **Step 1: Write failing tests** in `test/buses_screen_test.dart`:
  - `busTabs(canTick: false)` is `[BusTab.plan]`; `busTabs(canTick: true)` is `[plan, boarding]`.
  - `openingBusTab([plan, boarding], conference 2027-01-10..2027-01-12, today: 2027-01-11)` is `boarding`; with `today: 2027-01-14` is `plan`; `openingBusTab([plan], same, today: 2027-01-11)` is `plan`.
  - `BusesScreen(canTick: false, …)` shows no `TabBar`; with `canTick: true` shows texts «التوزيع» and «الركوب».
  - helpers row: with `canPickHelpers: true` finds «اختار»; with `false` finds the names but no «اختار».
- [ ] **Step 2: Run** `flutter test test/buses_screen_test.dart` — Expected: FAIL (file/classes missing).
- [ ] **Step 3: Implement** the screen, `BusBoardingView` and the helpers row; add strings `busesScreenTitle = 'الأتوبيسات'`, `busesTabPlan = 'التوزيع'`, `busesTabBoarding = 'الركوب'`, `busesHelpers = 'بيساعد في التوزيع'`, `busesHelpersPick = 'اختار'`, `busesHelpersNone = 'لسه محدش'`; remove `busesJobDetails`, `busesJobDetailsHint`, `jobTypeBusHint`.
- [ ] **Step 4: Run** `flutter test test/buses_screen_test.dart test/trip_day_screen_test.dart test/event_buses_card_test.dart` — Expected: PASS.

### Task 4: Overview and «المهام» use the one bus screen

**Files:**
- Modify: `lib/features/events/event_overview_tab.dart`
- Modify: `lib/features/events/event_responsibilities_tab.dart`
- Modify: `lib/features/events/responsibility_sheets.dart`
- Modify: `lib/core/l10n/app_strings.dart`
- Test: `test/event_hub_shell_test.dart` (overview), `test/event_responsibilities_tab_test.dart`, `test/event_responsibility_sheets_test.dart`

**Interfaces:**
- Consumes: `BusesScreen`, `BusTab`, `EventHubSummary.seesBuses`.
- Produces: `enum PrepStepKind { leader, jobs, preps, money, buses }` and a `kind` field on `PrepStep`; taps switch on `kind`, never on the label.

- [ ] **Step 1: Write failing tests:**
  - overview with `needsBuses: true`: a step labelled «الأتوبيسات» (no «تسجيل الركوب»); tapping it with `seesBuses: true` pushes `BusesScreen`; with `canEditBuses/canCheckIn/seesBuses` all false tapping does nothing.
  - inside the trip window with `checkedIn: 5, booked: 20`, the «الأتوبيسات» step's note contains `AppStrings.tripDayCount(5, 20)`; before the window it shows the buses summary as today; done exactly when `busesReady`.
  - overview with `needsBuses: false` and `busesTotal: 2`: no «الأتوبيسات» step and no `ValueKey('trip-day')` button.
  - inside the trip window with `canCheckIn: true`, `ValueKey('trip-day')` opens `BusesScreen` whose selected tab is «الركوب».
  - add-job sheet (admin): no «توزيع الأتوبيسات» chip; the quick templates include «حجز الأتوبيسات» and not «مواصلات».
  - a job titled «توزيع الأتوبيسات» opens the normal job sheet and the admin sees «حذف المهمة» on it.
- [ ] **Step 2: Run** `flutter test test/event_hub_shell_test.dart test/event_responsibilities_tab_test.dart test/event_responsibility_sheets_test.dart` — Expected: FAIL.
- [ ] **Step 3: Implement:** rename `eventStepDay` to `'الأتوبيسات'`; add `PrepStepKind`; one `_openBuses({BusTab? tab})` in `_LiveEventOverviewState` that pushes `BusesScreen(canEdit: s.canEditBuses || isAdmin, canTick: s.canCheckIn || isAdmin, canPickHelpers: isAdmin || s.iLead, initialTab: tab)`; the step is tappable when `canEditBuses || canCheckIn || seesBuses || isAdmin`; replace `onTripDay`/`onBuses` with it; in «المهام» drop `_hasBusJob`, the `BusJobScreen` branch in `_open`, `offerBus`, `canRemove`; in `AppStrings.jobTemplates` replace «مواصلات» with «حجز الأتوبيسات».
- [ ] **Step 4: Run** the same tests — Expected: PASS.
- [ ] **Step 5: Commit checkpoint** — ask the user to commit
  (`feat: one bus screen with plan and boarding tabs; buses out of jobs`).

### Task 5: Whole-app check on dev

- [ ] **Step 1:** `flutter analyze` — Expected: `No issues found!`
- [ ] **Step 2:** `flutter test` — Expected: all pass.
- [ ] **Step 3:** `grep -rn "isBusJob\|isBusBooking\|setJobKind\|BusJobScreen\|BusSetupScreen\|set_responsibility_kind\|_ensure_bus_job" lib test supabase/migrations` — Expected: no output.
- [ ] **Step 4:** Build the dev web app (`build_dev.ps1`), open it in the browser pane, and on a dev trip with «هيحتاج أتوبيسات» on: as admin pick a helper, set 2 buses, open «الركوب» and tick a child; screenshot each. Report anything that differs from the spec.
- [ ] **Step 5:** Add a `kWhatsNew` line only when the user asks (release work is separate).
