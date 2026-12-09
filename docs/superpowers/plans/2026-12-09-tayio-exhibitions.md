# معارض الطايو + أبطال الفصل Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Children spend their طايو at معارض that managers open for a date range; servants record each child's spend or visit, and «ابطال الطايو» splits into «معارض الطايو» and «أبطال الفصل».

**Architecture:** The طايو stays calculated, never stored. Three new tables (`tayio_fairs`, `tayio_spends`, `tayio_fair_visits`) hold the fairs and what happened at them. SECURITY DEFINER RPCs do every write and enforce the rules: balance, open fair, class access. One read RPC returns a fair's children with their range طايو, balance and state. The Flutter side adds a repository, three screens and a record flow, and reworks the existing `ReportsScreen` into «أبطال الفصل».

**Tech Stack:** Flutter (Provider, `AsyncSection`), Supabase Postgres (RLS, plpgsql RPCs), `flutter test`, SQL checks in `supabase/tests/*.sql` run on DEV.

**Spec:** `docs/superpowers/specs/2026-12-09-tayio-exhibitions-design.md`
(the screens follow `docs/prototype/tayio-exhibition-prototype.html`)

## Global Constraints

- The طايو calculation does not change: attendance points + 10 per وسام on the day earned (`class_leaderboard`, `child_badges`, `BadgeBonus`).
- Spending never changes levels, «أبطال الفصل» ranks or any طايو shown in reports.
- معاه = earned this year up to today − spent this year, shown as 0 when negative. A spend is a whole number > 0 and ≤ معاه, checked by the server.
- A fair is open when today is between `starts_on` and `ends_on` and `closed_at` is null. Spends, «حضر بس», cancels and undos happen only while it's open.
- Fair ranges sit inside their `attendance_years` row and never overlap another fair of the same year.
- Managers = admin, general servant, or a servant holding the new permission `tayio_fairs` (label «إدارة معارض الطايو»; it needs `view_all_classes`).
- Recording: managers for any child; a plain servant for their own class. Cancel/undo: managers, or the person who recorded it.
- All copy is Egyptian Arabic in `lib/core/l10n/app_strings.dart`, worded as in the prototype.
- Migrations are named `2026122300N_*.sql`, after `20261222018_weekly_follow_split.sql`. They are tried on DEV first (`build_dev.ps1`, Supabase project `atusdmohomycgqmhoovh`), never prod.
- User rule: **never commit or push without the user's go.** Each task ends by staging and stopping for review, not by committing.
- User rule: run the tests after every task. Integration (SQL) checks are mandatory for each server feature.

## Review Focus

1. A spend queued offline and refused on replay (balance used up, or the fair was closed) shows in «المزامنة» as failed, and no screen keeps showing it. Test in Task 3.
2. Two servants recording for the same child at once can't spend more than معاه together. Test in Task 2.
3. A child whose earned طايو drops below what they spent (a broken ملتزم badge, an attendance fix) shows معاه 0, can't spend, and can still have a spend cancelled. Tests in Tasks 2 and 3.
4. Editing a fair so a recorded spend's date falls outside its range is refused. Test in Task 1.
5. A child who changed class mid-year still shows their earlier spend, under the class saved on it, and their balance is unchanged. Test in Task 2.

---

### Task 1: Fair tables, manager rule and the new permission (database)

**Files:**
- Create: `supabase/migrations/20261223001_tayio_fairs.sql`
- Create: `supabase/tests/tayio_fairs.sql`

**Interfaces:**
- Produces, used by Task 2 and the app:
  - Tables:
    - `tayio_fairs(id uuid pk, year_id uuid → attendance_years, name text not null, starts_on date, ends_on date, closed_at timestamptz null, created_by uuid → profiles, created_at timestamptz default now())`
    - `tayio_spends(id uuid pk, fair_id → tayio_fairs on delete cascade, child_id → children, class_id → classes, amount int check > 0, recorded_by uuid, created_at timestamptz default now())`
    - `tayio_fair_visits(fair_id, child_id, class_id, marked_by, created_at, primary key (fair_id, child_id))`
  - Functions:
    - `public.can_manage_fairs() returns boolean`: `is_admin() or is_general_servant() or has_permission('tayio_fairs')`.
    - `public.fair_is_open(p_fair uuid) returns boolean`: Cairo date between the range and `closed_at is null`.
  - Permission key `tayio_fairs` in `profiles_permissions_valid` (with the rule that it needs `view_all_classes`), plus a line in `notify_permissions_added`: (6, 'tayio_fairs', 'بقيت تقدر تعمل معارض الطايو وتديرها').

- [ ] **Step 1: Write the failing SQL check `supabase/tests/tayio_fairs.sql`**, in the style of `supabase/tests/event_leader.sql` (a `do $$` block that ends with `raise exception 'ALL CHECKS PASSED'`). It asserts:
  - A plain servant's insert into `tayio_fairs` raises `insufficient_privilege` / an RLS error. The same insert works for a general servant and for a servant holding `{view_all_classes,tayio_fairs}`.
  - `starts_on > ends_on` is refused, and so is a range outside the year.
  - A second fair overlapping the first (sharing even one day) is refused. Adjacent ranges (first ends on the 10th, second starts on the 11th) are accepted.
  - Moving a fair's `ends_on` before an existing spend's `created_at::date` is refused. Insert the spend directly as the superuser for this check.
  - Clearing `closed_at` works for a manager (this reopens the fair).
  - Every signed-in role can read `tayio_fairs`.
- [ ] **Step 2: Run it on DEV and see it fail.** Use the Supabase MCP `execute_sql` on `atusdmohomycgqmhoovh` with the file's text. Expected: an error that `tayio_fairs` does not exist.
- [ ] **Step 3: Write the migration.**
  - The tables and the two functions above.
  - The overlap check: a `btree_gist` exclusion `exclude using gist (year_id with =, daterange(starts_on, ends_on, '[]') with &&)`, or a trigger if the extension isn't available.
  - A trigger keeping the range inside the year and around existing spends and visits.
  - RLS:
    - fairs: select for `authenticated`; insert, update and delete with `can_manage_fairs()`.
    - spends and visits: select with the same condition as the `children` table's select policy, applied to the row's `class_id`; no insert/update/delete policies (writes go through Task 2's RPCs).
  - The permission constraint and the notification line.
- [ ] **Step 4: Apply it on DEV and run the check.** Expected: `ALL CHECKS PASSED`.
- [ ] **Step 5: Stage** both files with `git add` and stop for the user's review. Don't commit.

### Task 2: Fair RPCs: balance, record, visit, cancel, fair children (database)

**Files:**
- Create: `supabase/migrations/20261223002_tayio_fair_rpcs.sql`
- Create: `supabase/tests/tayio_fair_rpcs.sql`

**Interfaces:**
- Consumes: Task 1's tables, `can_manage_fairs()`, `fair_is_open()`, `class_leaderboard`, `child_badges`.
- Produces (all `security definer`, `set search_path = public, pg_temp`, granted to `authenticated`):
  - `child_tayio(p_year uuid, p_class uuid, p_from date default null, p_to date default null) returns table(child_id uuid, earned int)`: like `class_leaderboard.game_points`, with an upper bound `p_to` on both the sessions and `earned_on`, and capped at today.
  - `child_wallet(p_year uuid, p_child uuid) returns table(earned int, spent int, available int)`, where `available = greatest(0, earned - spent)`.
  - `fair_children(p_fair uuid, p_class uuid default null) returns table(child_id uuid, child_name text, class_id uuid, class_name text, range_earned int, available int, spent_here int, came boolean)`:
    - Fair's year is the current year: active children the caller may see, optionally one class.
    - Past year: only children with a spend or visit in it, grouped by the saved `class_id`, with `range_earned` null.
  - `record_fair_spend(p_fair uuid, p_child uuid, p_amount int) returns uuid` (the spend id).
  - `mark_fair_visit(p_fair uuid, p_child uuid) returns void`, idempotent.
  - `cancel_fair_spend(p_spend uuid) returns void`.
  - `unmark_fair_visit(p_fair uuid, p_child uuid) returns void`.
- Refusals raise with these Arabic messages, which the app shows as they are:

  | Condition | `errcode` | Message |
  |---|---|---|
  | Fair not open | `P0001` | 'المعرض مش مفتوح' |
  | No access | `42501` | 'مالكش صلاحية تعمل ده' |
  | Too much | `P0001` | 'معاه ' \|\| available \|\| ' بس' |
  | Amount ≤ 0 | `P0001` | 'اكتب رقم أكبر من صفر' |

- Write rule: a manager may write for any child, others only for `serves_class(child's class)`. Cancel/undo: a manager or `recorded_by` / `marked_by = auth.uid()`, while open.
- `record_fair_spend` locks the child (`select … from children where id = p_child for update`) before reading the balance, so two calls at once queue up.

- [ ] **Step 1: Write the failing SQL check `supabase/tests/tayio_fair_rpcs.sql`.** Set up one class, two children, a servant of that class, a servant of another class, attendance scores, and an open fair. Assert:
  - `child_wallet` equals `class_leaderboard.game_points` with no spends.
  - A spend of exactly `available` works, and one more طايو is refused with 'معاه 0 بس'.
  - Two spends that together exceed `available`, in one transaction one after the other, have the second refused (Review Focus 2).
  - The other class's servant is refused with `42501`. A general servant and a `tayio_fairs` holder can record.
  - Recording on a closed fair (`closed_at` set) and on a fair whose range is over are refused. After clearing `closed_at` on a running fair, recording works again.
  - Cancelling returns the amount to `available`. Only the recorder or a manager may cancel.
  - Removing the attendance that earned the طايو after a spend gives `available = 0`, not negative, and cancelling still works (Review Focus 3).
  - Child moved to another class after a spend: `fair_children` for the new class lists them with `spent_here` intact; the spend row keeps the old `class_id` (Review Focus 5).
  - `came` is true with a spend or a visit. After cancelling the only spend with no visit, `came` is false. `mark_fair_visit` twice leaves one row.
  - `range_earned` counts only scores and badges inside the fair's range.
- [ ] **Step 2: Run on DEV and see it fail.** Expected: `function record_fair_spend does not exist`.
- [ ] **Step 3: Write the migration** with the functions and messages above.
- [ ] **Step 4: Apply on DEV and run both SQL checks.** Expected: `ALL CHECKS PASSED` from each.
- [ ] **Step 5: Stage and stop for review.**

### Task 3: Models, repository, permission and session rules (Dart)

**Files:**
- Create: `lib/data/models/tayio_fair.dart`
- Create: `lib/data/repositories/tayio_fair_repository.dart`
- Modify:
  - `lib/data/supabase/db.dart` (add `tTayioFairs`, `tTayioSpends`)
  - `lib/data/models/profile.dart` (enum `ServantPermission`)
  - `lib/state/session_controller.dart`
  - `lib/core/l10n/app_strings.dart`
  - `lib/features/notifications/notifications_screen.dart`
  - `lib/features/notifications/notification_router.dart`
- Test: `test/tayio_fair_models_test.dart`, `test/tayio_fair_repository_test.dart`

**Interfaces:**
- Consumes: Task 2's RPC names, columns and messages.
- Produces:
  - `enum FairStatus { upcoming, open, finished }`
  - `class TayioFair { String id, yearId, name; DateTime startsOn, endsOn; DateTime? closedAt; FairStatus statusOn(DateTime today); int daysLeft(DateTime today); factory TayioFair.fromMap(Map) }`. A fair is finished when `closedAt != null` or today > endsOn. `daysLeft` is `endsOn − today` in whole days.
  - `List<TayioFair> sortFairs(List<TayioFair>, DateTime today)`: open, then upcoming, then finished, each newest `startsOn` first.
  - `class FairChild { String childId, childName, classId, className; int? rangeEarned; int available, spentHere; bool came; factory fromMap }`
  - `class FairSpend { String id, fairId, childId, classId, recordedBy; int amount; DateTime createdAt; factory fromMap }`
  - `class Wallet { int earned, spent, available }`
  - `class TayioFairRepository`, all methods throwing `AppFailure`:
    - `listFairs({required String yearId}) → Future<List<TayioFair>>`
    - `saveFair({String? id, required String yearId, required String name, required DateTime startsOn, required DateTime endsOn}) → Future<TayioFair>`
    - `closeFair(String id)`, `reopenFair(String id)` (clears `closed_at`)
    - `fairChildren(String fairId, {String? classId}) → Future<List<FairChild>>`
    - `spends(String fairId) → Future<List<FairSpend>>`, `childSpends(String childId, {required String yearId}) → Future<List<FairSpend>>`
    - `wallet({required String yearId, required String childId}) → Future<Wallet>`
    - `recordSpend(String fairId, String childId, int amount) → Future<String>`
    - `markVisit`, `cancelSpend(String spendId)`, `unmarkVisit`
  - `ServantPermission.tayioFairs('tayio_fairs', AppStrings.permissionTayioFairs, AppStrings.permissionTayioFairsHint)`, with `needsViewAll` true.
  - `SessionController` getters:
    - `bool get canManageFairs => isAdmin || isGeneralServant || can(ServantPermission.tayioFairs)`
    - `bool canRecordFair(String classId) => canManageFairs || serves(classId)`
    - `bool get seesAllForFairs => canManageFairs || hasExtraView`
  - Strings: `permissionTayioFairs = 'إدارة معارض الطايو'`, `permissionTayioFairsHint = 'يعمل معارض الطايو ويعدّلها ويقفلها'`, and the screen copy from the prototype.

- [ ] **Step 1: Write the failing tests.**
  - `test/tayio_fair_models_test.dart`:
    - `statusOn` gives upcoming / open / finished on the boundary days; `closedAt` set means finished.
    - `daysLeft` for 9 → 12 Dec is 3.
    - `sortFairs` gives open → upcoming → finished.
    - `FairChild.fromMap` keeps `rangeEarned` null for past years.
    - `canManageFairs` / `canRecordFair` for admin, general servant, a servant with and without `tayioFairs`, and a servant of another class.
  - `test/tayio_fair_repository_test.dart`: the repository maps each Task 2 refusal message to an `AppFailure` whose message is the Arabic text unchanged ('معاه 0 بس'), using the same fake-client approach as the existing repository tests. Review Focus 1: a refused replay also surfaces this message.
- [ ] **Step 2: Run them and see them fail.** Run `flutter test test/tayio_fair_models_test.dart test/tayio_fair_repository_test.dart`. Expected: compile errors for the missing types.
- [ ] **Step 3: Implement** the files above, plus the permission's icon in `notifications_screen.dart` and its route in `notification_router.dart`, like `permission_events_create`.
- [ ] **Step 4: Run the tests and `flutter analyze`.** Expected: all pass, no new analyzer issues.
- [ ] **Step 5: Check the queued-replay path.** Confirm `OfflineHttpClient` queues `POST /rest/v1/rpc/record_fair_spend`. If it doesn't, the record screen must say a connection is needed. Note which applies in the task report.
- [ ] **Step 6: Stage and stop for review.**

### Task 4: «معارض الطايو» list, the new/edit form, and المزيد

**Files:**
- Create: `lib/features/tayio_fairs/fairs_screen.dart`, `lib/features/tayio_fairs/fair_form_screen.dart`
- Modify: `lib/features/home/more_entries.dart` (the `ReportsScreen` entry at line ~149)
- Test: `test/fairs_screen_test.dart`, `test/fair_form_test.dart`

**Interfaces:**
- Consumes: Task 3's repository, `sortFairs`, `statusOn`, `canManageFairs`.
- Produces:
  - `FairsScreen({Future<List<TayioFair>> Function()? load})`
  - `FairFormScreen({TayioFair? fair})`, which returns the saved fair on pop.
  - Route to Task 5: tapping a row pushes `FairScreen(fairId: ...)`.

- [ ] **Step 1: Write the failing widget tests.**
  - A row per fair in `sortFairs` order. An open fair shows «باقي 3 أيام» and «● مفتوح».
  - «＋ معرض جديد» shows only when `canManageFairs`.
  - The form refuses an empty name and «من» after «لحد». The server's overlap message is shown as a snackbar.
  - المزيد shows:
    - «معارض الطايو» to every role, in group `reports`, where «ابطال الطايو» was.
    - «أبطال مدارس الأحد» to admin and general servant only (it opens `ReportsScreen()` on all classes).
    - Neither row as «ابطال الطايو».
  - The «المعرض مفتوح» pill shows while a fair is open.
- [ ] **Step 2: Run them and see them fail.** Run `flutter test test/fairs_screen_test.dart test/fair_form_test.dart`.
- [ ] **Step 3: Implement** the screens (layout from the prototype's «معارض الطايو» and «معرض جديد») and the المزيد entries.
- [ ] **Step 4: Run these tests plus `test/more_entries_test.dart`.** Expected: pass.
- [ ] **Step 5: Stage and stop for review.**

### Task 5: A fair's page, the record flow and «سجل الصرف»

**Files:**
- Create:
  - `lib/features/tayio_fairs/fair_screen.dart`
  - `lib/features/tayio_fairs/record_spend_screen.dart`
  - `lib/features/tayio_fairs/spends_sheet.dart`
- Test: `test/fair_screen_test.dart`, `test/record_spend_test.dart`

**Interfaces:**
- Consumes: Task 3's `fairChildren`, `spends`, `recordSpend`, `markVisit`, `cancelSpend`, `unmarkVisit`, `closeFair`, `reopenFair`, and the session rules.
- Produces:
  - `FairScreen({required String fairId, String? initialClassId})`
  - `RecordSpendScreen({required TayioFair fair, String? childId})`. A null `childId` starts at the pick step.
  - `showSpendsSheet(BuildContext, TayioFair)`

- [ ] **Step 1: Write the failing widget tests.**
  - Fair page:
    - Boxes الكل / ✓ جم / لسه ما جوش with the right counts. Tapping «لسه ما جوش» filters the list; tapping it again shows all.
    - The list is sorted by `rangeEarned`.
    - Row states «✓ صرف 30» / «✓ جه» / «سجّل» / «ما جاش».
    - No date filter on the page.
    - The «⋯» menu offers «افتح المعرض تاني» on a finished fair, for managers only.
  - Record flow:
    - The amount chips add up.
    - «كله» sets `available`.
    - An amount over `available` shows «معاه 60 بس» and disables confirm. So do 0 and an empty field.
    - Confirm calls `recordSpend(fair, child, 20)`.
    - «حضر بس — ما صرفش» calls `markVisit` and is hidden once `came`.
    - «مخدوم تاني» returns to the pick step.
  - «سجل الصرف»: «إلغاء» shows only on the user's own entries, or on every entry for a manager, and only while the fair is open.
  - Plain servant: class chips hidden, and only their class is requested (`fairChildren(..., classId: theirClass)`).
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement** the screens (layout from the prototype's «صفحة معرض», «اختار مخدوم», «الشرا» and the «اتسجّل» screen).
- [ ] **Step 4: Run them.** Expected: pass.
- [ ] **Step 5: Stage and stop for review.**

### Task 6: Home card and the child's «محفظة الطايو»

**Files:**
- Create:
  - `lib/features/tayio_fairs/open_fair_card.dart`
  - `lib/features/children/profile/tayio_wallet_card.dart`
- Modify:
  - `lib/features/dashboard/admin_dashboard_screen.dart`
  - `lib/features/dashboard/servant_dashboard_screen.dart`
  - `lib/features/children/child_profile_screen.dart` (the overview tab)
- Test: `test/open_fair_card_test.dart`, `test/tayio_wallet_card_test.dart`

**Interfaces:**
- Consumes: `listFairs`, `wallet`, `childSpends`, `FairScreen`, `RecordSpendScreen`.
- Produces: `OpenFairCard()`, which renders nothing when no fair is open; `TayioWalletCard({required String childId, required String classId})`.

- [ ] **Step 1: Write the failing tests.**
  - The card is hidden with no open fair. With one, it shows the name, «باقي 3 أيام» and «سجّل شرا ←», and tapping it pushes `FairScreen`.
  - The wallet shows كسبهم / صرفهم / «يقدر يصرف دلوقتي», with available 0 when spent > earned.
  - The spend list shows the fair name, date, recorder and «−30».
  - «سجّل شرا في «…»» shows only while a fair is open and `canRecordFair(classId)`.
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement**, and place the card on both dashboards and the wallet on the child's «نظرة عامة».
- [ ] **Step 4: Run these tests plus the existing `home_status_card_test.dart` and child-profile tests.** Expected: pass.
- [ ] **Step 5: Stage and stop for review.**

### Task 7: «أبطال الفصل» (rework of `ReportsScreen`) and its entry points

**Files:**
- Modify:
  - `lib/features/reports/reports_screen.dart`
  - `lib/core/l10n/app_strings.dart` (`reportsTitle`, `overallReport`)
  - `lib/features/classes/class_follow_up_strip.dart:251`
  - `lib/features/children/child_profile_screen.dart:202-210`
- Delete: `lib/features/badges/class_order_screen.dart`, and its test if any
- Test: `test/reports_screen_titles_test.dart`, plus updates to `test/reports_loader_test.dart` and `test/screen_loader_test.dart`

**Interfaces:**
- Consumes: Task 3's `wallet` data (or one batch read) for the «معاه» line, and the session's `canViewAllClasses`.
- Produces: `ReportsScreen({Set<String>? initialClassIds, String? highlightChildId})`.

- [ ] **Step 1: Write the failing tests.**
  - Title:
    - All classes: «أبطال مدارس الأحد».
    - One class: «أبطال فصل تانية أ».
  - Tabs read «الترتيب» / «تقرير الفصل» / «التقرير الشهري» / «الممارسات الروحية».
  - The class filter is hidden for a plain servant, even one with more than one class row, and shown for admin and general servant.
  - With `highlightChildId`, that child's card is marked and scrolled into view.
  - Each الترتيب card shows «🪙 معاه N», and the rank order is the same with and without spends.
  - The class page link reads «أبطال الفصل».
  - The child's rank reads «#N في الفصل ›» and opens `ReportsScreen(initialClassIds: {classId}, highlightChildId: childId)`.
- [ ] **Step 2: Run them and see them fail.**
- [ ] **Step 3: Implement.**
  - `reportsTitle` is no longer used for the page title. The title is computed from the classes on screen.
  - `overallReport` becomes 'الترتيب'.
  - The link label in `class_follow_up_strip.dart` becomes a new `AppStrings.classChampions = 'أبطال الفصل'`.
  - Remove `ClassOrderScreen` and point its caller at `ReportsScreen`.
  - Keep today's `PeriodRange` behaviour (the quick date chips are optional, per the spec).
- [ ] **Step 4: Run the whole suite with `flutter test`, then `flutter analyze`.** Expected: all pass, no new issues.
- [ ] **Step 5: Stage and stop for review.**

### Task 8: Whole-feature check on DEV

**Files:** none new.

- [ ] **Step 1:** Re-run both SQL checks on DEV. Expected: `ALL CHECKS PASSED` from each.
- [ ] **Step 2:** Build against DEV (`build_dev.ps1`) and serve the web build in the browser pane. As admin, then servant:
  - Create a fair.
  - Record a spend and a «حضر بس».
  - Cancel the spend.
  - Close the fair, then reopen it.
  - Check the home card, the child wallet, «أبطال الفصل» from the class page, and «أبطال مدارس الأحد» from المزيد.

  Take screenshots of each.
- [ ] **Step 3:** Report to the user with the screenshots. Shipping (APK, kWhatsNew, apk.html, prod migrations) happens only when the user says «ship», per the release rules.
