# المسابقات replaces the grades sheet: Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** «المسابقات» gets stages, levels, class ranking and a class summary, takes the sheet's marks in once, and replaces the sheet.

**Architecture:** Papers get a stage; two small tables hold stages and level limits. Anything that changes several papers at once (setup, moving a week, import) is one database function that does all or nothing. Marks keep going straight to the table so they still queue offline. Totals, levels and places are never stored: one pure Dart class, `CompetitionBoard`, works them out for every page.

**Tech Stack:** Flutter (Provider, `AsyncSection`), Supabase Postgres (RLS, plpgsql), `excel` 4.0.6, `flutter test`, SQL checks in `supabase/tests/*.sql` run on DEV.

**Spec:** `docs/superpowers/specs/2026-12-15-competitions-replace-sheet-design.md`. Screens: `docs/prototype/competitions/*.png`.

## Global Constraints

- A paper counts once it has its first mark. Percentage = the child's marks ÷ the full marks of the counted papers, for a stage and for the year alike.
- Levels: «مستوى اول» ≥ 85, «مستوى تانى» ≥ 50, «مستوى تالت» ≥ 1, else «بدون مستوى», limits included. Compare whole numbers (`total * 100 >= pct * max`), never doubles.
- Blank = not handed in. Zero = handed in. Marks are whole numbers from 0 to the paper's full mark.
- One paper each Saturday; every Saturday in `lesson_breaks` is skipped, holiday or activity. A paper with marks never moves.
- There is no «إعداد السنة» page (user, 2026-12-15): papers, stages, levels, the first Saturday and the import are all in «المسابقات». Ignore the settings icon in the other pictures.
- Who: admin, general servant, or the permission `competitions` (`session.canManageCompetitions`; SQL `is_admin() or has_permission('competitions')`). Admin only: import, deleting a paper that has marks.
- App versions already installed keep working: no column or policy they use is removed, and the database fills what they leave out.
- All copy is Egyptian Arabic in `lib/core/l10n/app_strings.dart`, worded as in the spec and the pictures.
- Migrations: `20261229001_…` and up, after `20261228001_whatsapp_followup.sql`. DEV only (project `atusdmohomycgqmhoovh`, through the dev copy and `build_dev.ps1`). The repo stays linked to production: never `supabase link` here.
- The real sheet and real children's names are never committed, printed in test output, or put on DEV.
- **Never commit or push without the user's go.** Each task ends by running `flutter test`, staging, and stopping for review.
- A SQL check is a `do $$ … $$` script that always ends with an error so everything rolls back; «ALL CHECKS PASSED» is the pass. Run from the dev copy: `npx supabase db query --linked --yes --file supabase/tests/<file>`.

## Review Focus

1. Two people have the same paper open and save one after the other: neither loses marks. Test in Task 2.
2. A mark is entered offline, and before it syncs the paper is deleted or its full mark lowered: it shows as failed in «المزامنة», and other waiting marks still go. Test in Task 2.
3. The sheet has two children with the same name in one class, or one app child is linked to two rows: nothing is saved until the person chooses. Test in Task 9.
4. Someone changes the setup while another has it open, or a paper gets its first mark meanwhile: the late save is refused whole, not half applied. Test in Task 5.
5. A child is moved to another class or made inactive mid-year: totals of the others, the class counts and «سلّموا … من …» stay consistent. Test in Task 6.

## Files

| File | Job |
|---|---|
| `supabase/migrations/20261229001_competition_marks_rules.sql` | who may correct a mark, mark limits, year, class name |
| `supabase/migrations/20261229002_competition_stages.sql` | stages, levels, setup and move functions |
| `supabase/migrations/20261229003_competition_import.sql` | import function |
| `lib/data/models/competition.dart` | adds `stageId`, `CompetitionStage`, `CompetitionLevels`, `CompetitionSetup` |
| `lib/data/services/competition_board.dart` | all totals, levels, places |
| `lib/data/services/competition_dates.dart` | all date rules |
| `lib/data/services/competition_sheet.dart` | reading the sheet and matching names |
| `lib/data/repositories/competition_repository.dart` | reads and writes |
| `lib/features/competitions/` | `competitions_screen.dart` becomes the shell; new `papers_tab.dart`, `ranking_tab.dart`, `class_summary_tab.dart`, `missing_children_screen.dart`, `competition_levels_sheet.dart`, `competition_import_screen.dart`, `competition_export_sheet.dart` |

---

# Part 1: fixes to today's pages

### Task 1: Rules for marks in the database

**Files:**
- Create: `supabase/migrations/20261229001_competition_marks_rules.sql`, `supabase/tests/competition_marks.sql`
- Modify: `supabase/tests/servant_permissions.sql` (the "changed another's mark" check, ~line 200)

**Interfaces:**
- Produces: column `competition_marks.class_name text`; `competitions.year_id` always filled.

- [ ] **Step 1: Write `supabase/tests/competition_marks.sql`** with made-up users, as `tayio_fair_rpcs.sql` does. Assert:
  - A servant with `competitions` updates and deletes a mark the admin gave; after the update `marked_by` is the servant. Saving under someone else's name is refused (42501). A servant without the permission changes 0 rows.
  - The upsert the app sends (`insert … on conflict (competition_id, child_id) do update`) works for that servant on the admin's mark.
  - Mark 11 of 10 → 23514 «الدرجة أكبر من درجة المسابقة (10)»; mark 10 is accepted. Lowering `max_mark` to 9 when a 10 exists → 23514 «فيه درجات أكبر من 9. عدّلها الأول».
  - Insert without `year_id` → the year containing `week_date`, or the current year when none does. Changing `week_date` into another year changes `year_id`.
  - A new mark's `class_name` is the child's class name. Moving the child and upserting the mark again leaves it as it was.
- [ ] **Step 2: Run it on DEV.** Expected: fails on the first assertion.
- [ ] **Step 3: Write the migration.**
  - `alter policy` for marks update and delete: `using (is_admin() or has_permission('competitions'))`; update also `with check (is_admin() or (has_permission('competitions') and marked_by = auth.uid()))`.
  - Trigger functions: `competition_mark_check()` before insert or update on marks (limit; `class_name` on insert only), `competition_max_check()` before update of `max_mark`, `competition_fill_year()` before insert or update of `week_date` (an explicit `year_id` on insert is kept).
  - Backfill `year_id` where null and `class_name` from the child's class today.
- [ ] **Step 4: Change the `servant_permissions.sql` assertion:** with the permission (the cases that may mark) the update changes 1 row when it also sets `marked_by = v_servant`; without it, 0 rows.
- [ ] **Step 5: Apply to DEV and run both files.** Expected: «ALL CHECKS PASSED» twice.
- [ ] **Step 6: `flutter test`, stage, stop for review.**

### Task 2: The marks page saves only changes

**Files:**
- Modify: `lib/data/repositories/competition_repository.dart`, `lib/features/competitions/competition_detail_screen.dart`, `lib/core/l10n/app_strings.dart`
- Test: `test/competition_marks_save_test.dart`

**Interfaces:**
- Produces: `Future<void> saveMarks(String competitionId, {required Map<String, int> changed, required Set<String> removed})`. One upsert carrying every change, then one delete with `child_id in (…)`; a call with nothing in it sends nothing. `upsertMark` and `deleteMark` are removed.

- [ ] **Step 1: Write the failing tests** (MockClient + `PermissionSession`, as in `permissions_events_competitions_test.dart`).

```dart
test('one request carries only the changed marks');
  // loaded a=5 b=6 c=7; typed a=8, cleared c
  // expect 1 POST with body child_ids ['a'] and 1 DELETE child_id=in.(c)
test('an untouched child is never sent'); // Review Focus 1
testWidgets('leaving with a change asks first');   // «عندك تغييرات ما اتحفظتش»
testWidgets('leaving after saving does not ask');
testWidgets('a refresh keeps what is typed');      // typed 8, server now 6 → field shows 8
testWidgets('a refused save keeps the typing');    // 400 → fields unchanged, message shown
testWidgets('the save button counts changes');     // «حفظ (2)»; disabled at 0
testWidgets('a mark above the full mark is refused before sending');
```

  In `test/core/services/offline_http_client_test.dart` add: offline `saveMarks` queues one POST and one DELETE in that order. In `sync_service_test.dart` add: a queued mark answered with 23503 or 23514 is listed as failed and the next one is still sent (Review Focus 2).
- [ ] **Step 2: Run them.** Expected: FAIL, `saveMarks` isn't defined.
- [ ] **Step 3: Implement.** `_MarksTab` keeps the loaded marks beside `_controllers`; a change is a field whose value differs from the loaded one. Wrap the page in `UnsavedChangesGuard(dirty: …)`.
- [ ] **Step 4: Run them, then `flutter test`.** Expected: PASS. Stage, stop for review.

### Task 3: Clear date message and shared places

**Files:**
- Modify: `lib/core/utils/app_failure.dart`, `lib/features/competitions/competitions_screen.dart`, `lib/core/l10n/app_strings.dart`
- Test: `test/competitions_fixes_test.dart`

- [ ] **Step 1: Write the failing tests:** a 23505 naming `competitions_week_date_key` gives «فيه مسابقة تانية في نفس اليوم. اختار يوم تاني»; totals 20, 20, 15 show places 1, 1, 3.
- [ ] **Step 2: Run, see them fail. Step 3: Implement** with `sharedPlaces` from `lib/core/utils/ranking.dart`. **Step 4: Run, see them pass; `flutter test`; stage, stop.**

**Part 1 can ship here.**

---

# Part 2: stages, levels, setup

### Task 4: Date rules

**Files:** Create `lib/data/services/competition_dates.dart`, `test/competition_dates_test.dart`

**Interfaces:**

```dart
class DatedPaper {
  const DatedPaper({required this.key, this.date, this.hasMarks = false});
  final String key; final DateTime? date; final bool hasMarks;
}
class CompetitionDates {
  const CompetitionDates(this.blocked);
  final Set<DateTime> blocked; // breaks + Saturdays of papers outside any stage or in other years
  DateTime nextFree(DateTime from);     // first free Saturday on or after from
  /// Papers in order → a date each. Null when a paper can't fit before one that has marks.
  Map<String, DateTime>? layOut(List<DatedPaper> inOrder, {required DateTime first, bool restart = false});
  Map<String, DateTime>? postpone(List<DatedPaper> papers, String fromKey);
  Map<String, DateTime>? advance(List<DatedPaper> papers, String fromKey);
  DateTime firstFor(int gradedCount, DateTime today); // last graded on the last Saturday on or before today
}
```

`layOut`: papers without marks that already have dates first share those dates out again in the new order (earliest to the first), so a reorder swaps dates. Then, in order, each takes the later of its date and the next free Saturday after the paper before it. `restart: true` (the first paper's Saturday changed) ignores existing dates.

- [ ] **Step 1: Write the failing tests,** Saturdays from 24 Oct 2026:
  - Eight new papers from 24 Oct → 24, 31 Oct, 7, 14, 21, 28 Nov, 5, 12 Dec. With 14 Nov blocked, the last is 19 Dec.
  - A new paper between two dated ones pushes only what it collides with; removing one leaves the others where they were.
  - Swapping two papers without marks swaps their dates.
  - A new paper before one with marks and no free Saturday between → null.
  - `postpone` from 19 Dec: 19 → 26 Dec, 26 Dec → 2 Jan, and earlier papers don't move. It skips a blocked 26 Dec without giving two papers one date.
  - `advance` straight after `postpone` gives the original dates. It gives null when the Saturday before holds a paper with marks.
  - `firstFor(8, 15 Dec 2026)` → 24 Oct; with 14 Nov blocked → 17 Oct. On Saturday 12 Dec itself → 24 Oct.
- [ ] **Step 2: Run, fail. Step 3: Implement. Step 4: Run, pass; `flutter test`; stage, stop.**

### Task 5: Stages, levels and setup in the database

**Files:**
- Create: `supabase/migrations/20261229002_competition_stages.sql`, `supabase/tests/competition_setup.sql`
- Modify: `supabase/functions/weekly-backup/index.ts` (`competition_stages: ['id']`, `competition_levels: ['year_id']`), `lib/data/supabase/db.dart`

**Interfaces:**
- Tables: `competition_stages(id, year_id → attendance_years cascade, position smallint, name, unique (year_id, position) deferrable)`; `competition_levels(year_id pk, first_pct, second_pct, third_pct, check (100 >= first_pct and first_pct > second_pct and second_pct > third_pct and third_pct >= 1))`; `competitions.stage_id` → stages `on delete set null`. Both tables readable with the competitions rule, no direct writes.
- `competition_setup(p_year uuid) returns jsonb` → `{version, levels: {first, second, third}, stages: [{id, name, papers: [{id, title, maxMark, weekDate, marks}]}], unstaged: [{id, title, weekDate, marks}]}`. Papers are ordered by date. `version` is an md5 of everything in it except mark counts above 1.
- `save_competition_setup(p_year uuid, p_version text, p_setup jsonb) returns jsonb` → the new `competition_setup`. `p_setup` has the same shape; a missing `id` means new; what isn't listed is removed.
- `move_competitions(p_year uuid, p_moves jsonb) returns void`, moves `[{id, from, to}]`.

- [ ] **Step 1: Write `competition_setup.sql`.** Assert:
  - A servant without the permission: 42501 from all three functions, 0 rows from both tables.
  - Saving 2 stages and 3 papers returns them in order, `year_id` is filled, and **no** `competition_added` notification was written. A paper inserted the old way still notifies.
  - A wrong version → 40001 «حد تاني عدّل المسابقات. افتح الصفحة تاني», nothing changed. A paper gaining its first mark changes the version (Review Focus 4).
  - Refused, with nothing changed: leaving out a paper that has marks; moving one; a date that isn't Saturday; two papers on one date; dates out of order; an empty name; levels 50/85/1.
  - `move_competitions` shifts 5 papers by a week in one call although each lands on the next one's old date. It is refused when a `from` is no longer the paper's date or the paper has marks.
- [ ] **Step 2: Run on DEV, fails. Step 3: Write the migration.**
  - Replace `competitions_week_date_key` with the same-named constraint `deferrable initially immediate`, so it is checked after the whole statement. Update all dates in one statement.
  - `notify_competition_added()`: return early when `new.stage_id is not null`.
  - `competition_fill_year()`: a paper with a stage takes the stage's year.
  - Functions are `security definer set search_path = public, pg_temp`, check the permission first, lock the `attendance_years` row, and are revoked from `public, anon`.
- [ ] **Step 4: Run it and `competition_marks.sql` on DEV.** Expected: «ALL CHECKS PASSED» twice. **Step 5: `flutter test`, stage, stop.** At release, `weekly-backup` is deployed after the migration, or the backup fails on a missing table.

### Task 6: CompetitionBoard

**Files:** Create `lib/data/services/competition_board.dart`, `test/competition_board_test.dart`; modify `lib/data/models/competition.dart`

**Interfaces:**

```dart
enum CompetitionLevel { first, second, third, none } // labels in AppStrings
class CompetitionLevels {
  const CompetitionLevels({this.firstPct = 85, this.secondPct = 50, this.thirdPct = 1});
  CompetitionLevel of(int total, int max);
}
class CompetitionStage { final String id, yearId, name; final int position; }
// Competition gains: final String? stageId;   CompetitionMark gains: final String? className;
class BoardChild { final String id, name, classId, className; final Gender gender; }
class BoardScore { final int total, max, papers; final double percent; final CompetitionLevel? level; } // level null: no counted paper
class BoardRow { final int place; final BoardChild child; final BoardScore score; }
class ClassLevels { final String classId, className; final int children, first, second, third, none; }

class CompetitionBoard {
  CompetitionBoard({required List<CompetitionStage> stages, required List<Competition> papers,
      required List<CompetitionMark> marks, required List<BoardChild> children,
      CompetitionLevels levels = const CompetitionLevels()});
  List<Competition> papersOf(String? stageId);   // null = every paper in a stage, by date
  List<Competition> get unstaged;
  List<Competition> countedIn(String? stageId);
  Competition? get next;                          // first paper dated after every counted one
  int handedIn(String paperId);
  int? markOf(String childId, String paperId);
  BoardScore scoreOf(String childId, {String? stageId});
  List<BoardRow> ranking({String? stageId, Set<String> classIds = const {}});
  List<ClassLevels> classLevels({String? stageId});
  List<BoardChild> missing(String paperId, {Set<String> classIds = const {}});
}
```

- [ ] **Step 1: Write the failing tests,** 2 stages, 10 marks per paper:
  - 68 of 80 → first; 67 of 80 → second; 40 of 80 → second; 39 → third; 1 of 80 → third; 0 → none.
  - 3 of 8 papers have marks: the maximum is 30, for the stage and the year. A stage without marks: `level == null`.
  - A zero counts as handed in; a blank doesn't, and its 10 marks still count in the maximum.
  - Paper outside a stage: in `unstaged`, in no total.
  - Totals 20, 20, 15 → places 1, 1, 3. Filtering to one class starts at 1 again. A child with no marks isn't in `ranking` and is in `classLevels.none` and `missing`.
  - Marks of a child not in `children` (made inactive) add to no count, but the paper still counts (Review Focus 5). A moved child appears once, under the new class.
  - `next`: papers 1, 2, 4 have marks → 5, not 3. All have marks → null.
  - Class rows add up: `first + second + third + none == children`.
- [ ] **Step 2: Run, fail. Step 3: Implement. Step 4: Run, pass; `flutter test`; stage, stop.**

### Task 7: Repository and «المستويات»

**Files:**
- Modify: `lib/data/repositories/competition_repository.dart`, `lib/core/l10n/app_strings.dart`
- Create: `lib/features/competitions/competition_levels_sheet.dart`, `test/competition_repository_test.dart`, `test/competition_levels_sheet_test.dart`

**Interfaces:**
- Consumes: Tasks 4 to 6.
- Produces:

```dart
Future<CompetitionBoard> board(AttendanceYear year);
Future<CompetitionSetup> setup(String yearId);
Future<CompetitionSetup> saveSetup(String yearId, CompetitionSetup setup);
Future<void> movePapers(String yearId, List<({String id, DateTime from, DateTime to})> moves);
Future<Set<DateTime>> blockedSaturdays(String yearId); // lesson_breaks + papers outside this year's stages
Future<bool> editCompetitionLevels(BuildContext context, AttendanceYear year); // the sheet; true when saved
```

`board` for the current year uses active children with today's class. For a past year: the children who have marks, active or not, under the mark's `class_name` (as both `classId` and `className`). It reads with table requests, not a function, so the offline copy works. The sheet goes through `runOnline`.

- [ ] **Step 1: Write the failing tests.** Sheet: opens with 85 / 50 / 1 when nothing is saved; limits out of order or outside 1 to 100 can't be saved, with the reason; saving sends the stages and papers back untouched with the version; a 40001 shows its message and keeps the numbers; offline shows the usual "needs internet" message. Repository: `board` for a past year groups by `class_name`; `blockedSaturdays` has breaks, papers without a stage and other years' papers.
- [ ] **Step 2: Run, fail. Step 3: Build** the sheet with three number fields (اول من، تانى من، تالت من).
- [ ] **Step 4: Run, pass; `flutter test`; stage, stop.**

### Task 8: The papers tab, adding papers and stages

**Files:**
- Modify: `lib/features/competitions/competitions_screen.dart`, `competition_form_screen.dart`, `lib/core/l10n/app_strings.dart`
- Create: `lib/features/competitions/papers_tab.dart`, `test/competition_papers_tab_test.dart`

**Interfaces:** Produces `PapersTab({required CompetitionBoard board, required bool isCurrentYear, required VoidCallback onChanged})`. The shell loads one board per chosen year and hands it to every tab. `CompetitionFormScreen({super.key, required AttendanceYear year, Competition? competition, String? stageId})`: every save here (add, edit, order, remove a paper without marks, stages) reads `setup`, changes it, lays the dates out with `CompetitionDates`, and goes through `saveSetup` with the version, inside `runOnline`. A marked paper is deleted with `deleteCompetition` (admin).

- [ ] **Step 1: Write the failing tests:**
  - No papers → «لسه مفيش مسابقات السنة دي» and «إضافة مسابقة».
  - Adding: to an existing stage; with «مرحلة جديدة» (one save creates the stage and its paper); «+ مسابقة» in a card has that stage chosen. The form shows the Saturday and the later papers that move. The first paper of a year asks for its Saturday, a free one only; editing it moves every date after it, and is locked with the reason once any paper has marks.
  - The same add works for the admin, a general servant and a servant with the permission; a servant without it has no page.
  - Editing the name, full mark or stage; قدّم / أخّر swaps dates of papers without marks and is off next to one with marks; a stage with marks has no «حذف». A 40001 shows its message and keeps what was typed; leaving with changes asks first; offline shows the usual message.
  - Papers without a stage are listed under «من غير مرحلة».
  - «سلّموا 2 من 3» with the bar; the stage with the next paper is open, a later one closed.
  - «تأجيل أسبوع» asks «لوقا 7 وكل اللي بعدها هيتأخروا أسبوع. لوقا 7 هتبقى السبت 26 ديسمبر.» and sends every move in one request. «تقديم أسبوع» is off when `advance` is null.
  - The next paper's Saturday is in `lesson_breaks` → «السبت ده إجازة».
  - A paper with marks: «حذف» only for the admin. The form has no free date field for a paper in a stage.
  - The year picker only with two years that have papers; a past year has no «الجاية» card and nothing to add or edit.
  - The «المستويات» card shows the year's limits and «تعديل» opens the sheet. The import entries appear in Task 11.
- [ ] **Step 2: Run, fail. Step 3: Build it as `papers.png`,** keeping today's floating «إضافة مسابقة». The «الترتيب» tab keeps today's content until Task 12.
- [ ] **Step 4: Run, pass; `flutter test`; stage, stop.**

**Part 2 can ship here.** On production, don't add the stages by hand: the import creates them.

---

# Part 3: the import

### Task 9: Reading the sheet and matching names

**Files:** Create `lib/data/services/competition_sheet.dart`, `test/competition_sheet_test.dart`, `test/competition_sheet_real_test.dart`

**Interfaces:**

```dart
class SheetPaper { final String title; final int maxMark; }
class SheetStage { final String name; final List<SheetPaper> papers; }
class SheetRow { final int row; final String name, className; final Map<(int, int), int> marks; } // (stage, paper) → mark
class SheetBadCell { final int row; final String name, paper, text; }
class CompetitionSheet {
  final List<SheetStage> stages; final List<SheetRow> rows;
  final List<SheetBadCell> bad; final CompetitionLevels levels;
  int get markCount; int get gradedPapers; // up to the last paper that has a mark
  static CompetitionSheet parse(List<int> bytes); // throws AppFailure when «الدرجات» isn't there or isn't in this layout
}
class SheetMatch { final SheetRow row; String? childId; bool skipped; final List<BoardChild> suggestions; }
List<SheetMatch> matchSheet(CompetitionSheet sheet, List<BoardChild> children);
bool sheetReady(List<SheetMatch> matches); // every row linked or skipped, no child linked twice
```

Layout of «الدرجات»: row 1 has the stage names over their first paper; row 2 the headers («الاسم», «الفصل», papers, then «مجموع…» and «مستوى…» closing each stage, then the year's columns); children from row 3; rows without a name are skipped. Paper titles get «لوقا » in front when they start with a digit. Full mark: 10. «من 80» in the stage's total header must equal 10 × its papers, otherwise the layout is refused. Levels come from the tab «المستويات» (0.85 → 85).

Matching: same class, then equal `ArabicSort.key`. «3 إبتدائى أولاد» is «3 ولاد»: the digit, then بنات or ولاد/أولاد. Two sheet rows or two children with the same name in a class match nothing. `suggestions`: children of that class sharing the first name, then the same full name in another class. They are offered, never chosen.

- [ ] **Step 1: Write the failing tests** on a workbook built in the test with made-up names: the four stages with 8, 7, 7, 8 papers and their titles; marks as int, as `9.0`, as text «9»; 9.5, 11, «غ» and a formula land in `bad`; a nameless row is skipped; أ/ا, ى/ي, ة/ه and double spaces still match; «أولاد» matches «ولاد»; twins of one name stay unmatched; one child linked twice makes `sheetReady` false (Review Focus 3); a workbook without «الدرجات» gives «ده مش شيت الدرجات».
- [ ] **Step 2: Run, fail. Step 3: Implement. Step 4: Run, pass.**
- [ ] **Step 5: Check the real sheet on this computer.** `competition_sheet_real_test.dart` reads the path in the environment variable `LUKE_SHEET`, skips without it, and prints counts only. Expected with the 2026-12-15 file: 179 rows, 30 papers, 616 marks, per paper 89, 71, 89, 90, 75, 79, 71, 52, 0 bad cells; feeding it to `CompetitionBoard` gives stage 1 levels 29 / 37 / 56 / 57.
- [ ] **Step 6: `flutter test`, stage, stop.**

### Task 10: The import function

**Files:** Create `supabase/migrations/20261229003_competition_import.sql`, `supabase/tests/competition_import.sql`; modify the repository

**Interfaces:**
- SQL: `import_competition_marks(p_year uuid, p_version text, p_setup jsonb, p_delete uuid[], p_marks jsonb) returns jsonb` → `{added, kept}`. `p_marks`: `[{stage, paper, childId, mark}]`, zero-based places in the setup. `p_setup` null means the year is already set up.
- Dart: `Future<({int added, int kept})> importMarks({required String yearId, required CompetitionSetup current, CompetitionSetup? newSetup, required List<String> deleteIds, required List<({int stage, int paper, String childId, int mark})> marks})`.

- [ ] **Step 1: Write the SQL check.** Assert: a general servant → 42501; setup + delete + marks in one call; a deleted test paper's Saturday can be used by a new one; `p_delete` naming a paper in a stage is refused; one bad mark (11) rolls everything back, deletions included; a second identical call gives `added 0` and changes nothing; a mark changed in the app between the two stays; `marked_by` is the admin; no notifications.
- [ ] **Step 2: Run on DEV, fails. Step 3: Write it:** delete, then `save_competition_setup`, then one `insert … on conflict do nothing`. **Step 4: Run all three SQL files: «ALL CHECKS PASSED». Step 5: `flutter test`, stage, stop.**

### Task 11: The import page

**Files:** Create `lib/features/competitions/competition_import_screen.dart`, `test/competition_import_screen_test.dart`; modify `competitions_screen.dart`, `papers_tab.dart`

- [ ] **Step 1: Write the failing tests:**
  - «استيراد من شيت الدرجات» is in the header menu, and on the empty page, for the admin only.
  - Counts as in `import.png`; «استيراد الدرجات» is off while a name has no choice, on after «اربط» or «سيبه».
  - «اربط» opens the class's children, suggestions first, without the ones already linked.
  - First Saturday suggested by `firstFor`; a date that puts a graded paper in the future is refused with the reason; each graded paper's date is listed.
  - Papers without a stage are ticked for deletion with their name, date and mark count; an unticked one's Saturday is skipped.
  - Year already set up: no date or deletion section; papers are matched by stage place and title; a sheet paper the app doesn't have is listed and left out; marks that differ are listed as «في الشيت 7، في البرنامج 9» and the app's stays.
  - Bad cells are listed. Confirming says how many papers will be deleted and that it can't be undone. Failure keeps every choice. Done page as `import_done.png` with the real numbers.
- [ ] **Step 2: Run, fail. Step 3: Build. Step 4: Run, pass; `flutter test`; stage, stop.**
- [ ] **Step 5: On DEV, import a made-up sheet** of the same layout with 10 children, 2 unmatched names and 1 bad cell. Check the marks on the page against the file.

**Part 3 can ship here.** On production the user runs the import. Then compare «سلّموا» per paper with the sheet as it is that day, less the names that were skipped or aren't active; the stage 1 levels are compared in Part 4. Until both match, the sheet is the record.

---

# Part 4: ranking, summary, export

### Task 12: Ranking, class summary, not handed in

**Files:** Create `ranking_tab.dart`, `class_summary_tab.dart`, `missing_children_screen.dart` in `lib/features/competitions/`, `test/competition_ranking_test.dart`; modify `competitions_screen.dart`, `competition_repository.dart`

- [ ] **Step 1: Write the failing tests:**
  - «السنة لحد دلوقتي: 3 مسابقات من 8، الدرجة من 30»; choosing a stage changes rows, line and places; a stage with no marks says «لسه».
  - Filter to two classes: places start at 1 and ties share.
  - Summary rows and total match the board; a tap on a class opens the ranking filtered to it.
  - «اللي سلّموا» lists counted papers only. The page shows «سلّموا 2 من 3», «سلّمت 1 من 3» / «ماسلّمتش ولا مسابقة» by the child's gender, and «سجّل الدرجات» opens the marks page; after saving, the list updates.
  - 180 children and 30 papers build without overflow at width 320 and text scale 1.3.
- [ ] **Step 2: Run, fail. Step 3: Build as `rank_year.png`, `rank_class.png`, `summary.png`, `missing.png`.** Use `ClassFilterChips`. Remove `cumulativeScores` and `ChildCompetitionScore` from the app; the view stays for installed versions.
- [ ] **Step 4: Run, pass; `flutter test`; stage, stop.**

### Task 13: (dropped)

The child's card in the profile. Decided 2026-12-15: nothing about the competitions is added to the class page or the child's profile; it all stays in «المسابقات». Today's card in the profile is left as it is.

### Task 14: Export

**Files:** Create `lib/features/competitions/competition_export_sheet.dart`; modify `lib/data/services/excel_service.dart`, `competitions_screen.dart`; test `test/competition_grades_export_test.dart`

**Interfaces:** Produces `static List<int> competitionGradesWorkbook(CompetitionBoard board, {String? stageId})` with the tabs «الدرجات», «ملخص المستويات», «المستويات».

- [ ] **Step 1: Write the failing tests:** opened again, the year file has the stage names over their papers, totals and levels equal to the board, blanks empty and zeros 0; one stage has only its papers; children are in class then name order; `CompetitionSheet.parse` reads the year file back with the same marks. The existing `competitions_export_test.dart` still passes.
- [ ] **Step 2: Run, fail. Step 3: Implement** with `_banner`, `_text`, `_pct`, `_encode`. The sheet offers «السنة كلها», «مرحلة واحدة», «مسابقات بعينها» (today's picker). **Step 4: Run, pass; `flutter test`; stage, stop.**

### Task 15: The whole thing on DEV

- [ ] **Step 1:** Run `flutter analyze`, `flutter test`, the three SQL files, `servant_permissions.sql` and `year_end.sql` on DEV. Expected: no issues, all pass.
- [ ] **Step 2:** Build with `build_dev.ps1` and click through as an admin, a general servant, a servant with «المسابقات» and a plain servant: set up, enter marks, correct someone else's, postpone and bring back, rank, summary, export. At phone width.
- [ ] **Step 3:** Go offline, enter two marks, come back: both are saved once.
- [ ] **Step 4:** Old versions: check out the 1.0.81 release commit in a separate folder, build it with `build_dev.ps1`, and list papers, add one, save marks. All still work.
- [ ] **Step 5:** Add the `kWhatsNew` entry for the release that ships this (the user gives the go and the build number). Report what was checked and what wasn't.
