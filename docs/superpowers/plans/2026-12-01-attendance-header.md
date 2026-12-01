# Attendance Header (Layout A) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A calmer, animated attendance header: four rows and one floating «إجراءات» button.

**Architecture:** The new header pieces are presentational widgets in one new file; `attendance_screen.dart` keeps all state and logic and only wires them. The actions button lives in the `Scaffold` FAB slot, its scrim in the body stack.

**Tech Stack:** Flutter, built-in animations only; helpers from `core/widgets/motion.dart`.

**Spec:** `docs/superpowers/specs/2026-12-01-attendance-header-design.md`

## Global Constraints
- No new packages. All motion is instant when `reduceMotion(context)` is true.
- Unchanged: saving, offline drafts, swipe, permissions, break and booking lines, banners, pinned bar.
- Strings go in `lib/core/l10n/app_strings.dart`; new one: `sheetActions = 'إجراءات'`.
- Keys `markAll`, `quickAddChild`, `attendanceMenu` keep their names.
- Tap targets at least 44 px; text colours through `AppColors.readable`.
- **No commit, push or release** (user rule). Each task ends at green tests.

## Review Focus
- 320 px width at text scale 1.6 with 200 children: nothing overflows (Tasks 1, 2, 4).
- Segment count differs from «حضر N من M» (any activity vs مدارس الأحد): each segment's number equals the rows it lists (Task 2).
- Back with the menu open closes only the menu, also with unsaved marks (no discard dialog) (Task 3).
- Menu open, then tab switch, reload, or the sheet turning locked: it closes, never offers a disallowed action (Task 3).
- Last child must scroll clear of the stacked save + actions buttons (Task 3).

## Files
- Create `lib/features/attendance/attendance_header_widgets.dart`: `AttendanceSummary`, `AttendanceRing`, `AttendancePresence`, `AttendancePresenceBar`, `AttendanceActions`.
- Modify `lib/features/attendance/attendance_screen.dart`: wiring; remove `AttendanceProgressLine`, `AttendanceRing`, `_Presence`, `_finder`, `_presenceChips`; add `export 'attendance_header_widgets.dart';`.
- Tests: `attendance_header_test.dart`, `attendance_presence_filter_test.dart`, `permissions_attendance_test.dart`, `quick_add_child_test.dart`, `text_scale_test.dart`, new `attendance_actions_test.dart` (all in `test/`).

---

### Task 1: Summary row with ring

**Interfaces — Produces:**
- `AttendanceRing({required int present, required int total, double size = 28, Color color = AppColors.success, bool showPercent = false})`
- `AttendanceSummary({required int present, required int recorded, required int total, Widget? trailing})`, with `static (String, Color) status(int recorded, int total)` moved unchanged.

- [ ] **Step 1:** Rewrite `attendance_header_test.dart` for `AttendanceSummary` (status group unchanged). Assert: `find.text('2')`, `textContaining('80')`, `find.text(AppStrings.takenDone)`; `find.byType(LinearProgressIndicator)` finds nothing; the `CircularProgressIndicator` value is `closeTo(2/80, .001)`; `present: 2, total: 80` shows `'3%'`; 276 px wide with `trailing` raises no exception; empty class: value 0 and `notTakenYet`. Add: under `disableAnimations: true`, after one `pump()` following a change of `present`, the new count and ring value are already shown. Point `text_scale_test.dart`'s `'progress'` entry at `AttendanceSummary`.
- [ ] **Step 2:** `flutter test test/attendance_header_test.dart` → FAIL (undefined `AttendanceSummary`).
- [ ] **Step 3:** Create the new file with both widgets. Row: ring (size 52, percent inside, scale-down text), then a column of the rolling count «حضر N من M» (350 ms) over the status icon and words in the status colour, then `trailing`. Ring colour keeps today's thresholds: muted when nothing recorded or empty, success ≥ .75, gold ≥ .5, else coral. Use it from `_progress()`; export the file from the screen.
- [ ] **Step 4:** `flutter test test/attendance_header_test.dart test/text_scale_test.dart test/navigation_polish_test.dart` → PASS.

### Task 2: Segmented filter, class and date on one row

**Interfaces — Produces:**
- `enum AttendancePresence { all, attended, absent }` with `String label` (today's strings).
- `AttendancePresenceBar({required AttendancePresence value, required Map<AttendancePresence, int> counts, required ValueChanged<AttendancePresence> onChanged})`. Each segment has `ValueKey('presence-${p.name}')` and `Semantics(button: true, selected: …)`.
- Screen: `bool _matches(int i, AttendancePresence p)` replaces the switch over `_presence`; counts are built with it over every entry, ignoring the search.

- [ ] **Step 1:** In `attendance_presence_filter_test.dart`, replace the `chip` finder with `find.byKey(ValueKey('presence-…'))` and read selection from the bar's `value`. Add tests: fixture shows counts 3 / 1 / 2; typing a search leaves them; ticking an absent child makes «حضر» 2 while «ما حضرش» stays 2, and each equals the rows listed when chosen. The narrow-phone test (320, 1.6) stays. Add: at width 360 the class picker and date pill share a vertical centre (±6).
- [ ] **Step 2:** Run that file → FAIL.
- [ ] **Step 3:** Segmented pill with an `AnimatedAlign`/`AnimatedPositionedDirectional` highlight (220 ms, `easeOutCubic`; zero under reduced motion), minimum height 44, label and count scaled down to fit. Header order: class+date, summary, break, booking, search, bar. `_classAndDate` stacks only below 300 px of inner width (flex 4 : 6, arrows 32 px). Wrap each listed row in a 180 ms fade keyed on `_presence`, off under reduced motion; the `ListView` and its scroll position are not rebuilt from a new key.
- [ ] **Step 4:** Run the file → PASS (the `markAll` test still passes until Task 3).

### Task 3: «إجراءات» button

**Interfaces — Produces:**
- `class AttendanceAction { const AttendanceAction({required Key key, required IconData icon, required String label, required VoidCallback onTap}); }`
- `AttendanceActions({required bool open, required bool mini, required List<AttendanceAction> actions, required ValueChanged<bool> onOpenChanged})` — closed: extended FAB «إجراءات», or a small round one when `mini`; open: labelled items above it in list order, rising 40 ms apart, the + turning to ×. `heroTag: null` on every FAB. Key `ValueKey('attendanceActions')` on the toggle.
- Screen: `bool _actionsOpen`; `List<AttendanceAction> get _actions`:
  - `markAll` — `_canEdit && _entries.isNotEmpty` → `_pickMarkAll`
  - `quickAddChild` — `_sheetsForNewChild.isNotEmpty` → `_addChild`
  - `compactToggle` — `_entries.isNotEmpty` → `_toggleCompact`, label `fullView` / `compactView`

- [ ] **Step 1:** New `attendance_actions_test.dart` on the widget: closed shows no item; tap calls `onOpenChanged(true)`; open shows every label; tapping one calls `onOpenChanged(false)` then its `onTap`; `mini` hides the text «إجراءات» but keeps it as tooltip; reduced motion shows all items after one `pump()`.
- [ ] **Step 2:** Update screen tests: open the menu before tapping `markAll` / `quickAddChild` (an `openActions` helper). Permissions: own class lists `markAll`; view-only class lists only `compactToggle` and shows no `saveAttendance` (replaces the "no FAB at all" expectation); locked: no `markAll`. Add screen tests: tap outside closes; `handlePopRoute` closes the menu with unsaved marks and shows no discard dialog; after scrolling to the end with unsaved marks, the last card's bottom is above the actions button's top.
- [ ] **Step 3:** Run these three files and the new one → FAIL.
- [ ] **Step 4:** Implement. FAB slot: column of `AttendanceActions` (when `_actions` non-empty) over the save button (when `_canEdit && _hasChanges`, with `mini` true then). Scrim over the body while open. `PopScope.canPop: !_hasChanges && !_actionsOpen`; a pop with the menu open only closes it. Close in `_load`, and when `TickerMode.of(context)` turns false. List bottom padding 96, or 160 with both buttons. Remove `_finder`, the header «طفل جديد» button.
- [ ] **Step 5:** Run the same files → PASS.

### Task 4: Tick pop, full check, look at it

- [ ] **Step 1:** In `attendance_swipe_test.dart` or the actions test, assert `_MarkToggle` and `_RoundMark` contain a `PopOnIncrease` (value 1 when selected, 0 otherwise).
- [ ] **Step 2:** Wrap each mark's content in `PopOnIncrease`; run → PASS.
- [ ] **Step 3:** `flutter test` → all pass. `flutter analyze` → no new issues.
- [ ] **Step 4:** Build with `build_dev.ps1` (read it first; build only, no deploy), serve `build/web` through the Browser pane, check at 360 px: first child's position, filter slide, menu, tick pop, save. Screenshot for the user. A sign-in the browser needs is the user's to enter.
