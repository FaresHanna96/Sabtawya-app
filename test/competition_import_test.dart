// What importing the grades sheet will do, worked out before saving anything.
// Made-up names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition_setup.dart';
import 'package:sabtawya/data/services/competition_board.dart';
import 'package:sabtawya/data/services/competition_import.dart';
import 'package:sabtawya/data/services/competition_sheet.dart';

import 'support/grades_sheet.dart';

const _stages = {
  'الأولى': ['مقدمة', '1'],
  'التانية': ['2'],
};

BoardChild _child(String id, String name) => BoardChild(
      id: id,
      name: name,
      classId: 'c',
      className: '3 ولاد',
      gender: Gender.boy,
    );

void main() {
  // A Tuesday; the Saturdays before it are 12, 5 December and 28 November.
  final today = DateTime(2026, 12, 15);
  final children = [_child('a', 'مينا جورج'), _child('b', 'بيشوي سمير')];

  SheetImport plan({
    List<GradeLine>? lines,
    List<SetupGroup> groups = const [],
    List<SetupPaper> unstaged = const [],
    Set<DateTime> blocked = const {},
  }) {
    final sheet = CompetitionSheet.parse(gradesSheet(
      lines ??
          const [
            GradeLine('مينا جورج', '3 إبتدائى أولاد', [9, 8]),
            GradeLine('بيشوي سمير', '3 إبتدائى أولاد', [null, 7]),
          ],
      stages: _stages,
      levels: const [0.9, 0.6, 0.2],
    ));
    return SheetImport(
      sheet: sheet,
      matches: matchSheet(sheet, children),
      setup: CompetitionSetup(
        version: 'v1',
        groups: groups,
        unstaged: unstaged,
      ),
      children: children,
      blocked: blocked,
      today: today,
    );
  }

  SetupPaper paper(String id, String title, DateTime date, {int marks = 0}) =>
      SetupPaper(id: id, title: title, date: date, marks: marks);

  group('the sheet as a new competition', () {
    test('the last graded paper lands on the last Saturday', () {
      final p = plan();
      expect([
        for (final d in p.dated) d.date
      ], [
        DateTime(2026, 12, 5),
        DateTime(2026, 12, 12),
        DateTime(2026, 12, 19)
      ]);
      expect([for (final d in p.dated) d.graded], [true, true, false]);
      expect(p.inFuture, isNull);

      final setup = p.newSetup!;
      expect(setup.version, 'v1');
      expect(setup.groups.single.name, AppStrings.competitionImportName);
      expect(setup.groups.single.levels.firstPct, 90);
      expect(setup.groups.single.stages.map((s) => s.name), ['الأولى', 'التانية']);
      expect(setup.papers.map((x) => x.title), ['مقدمة', 'لوقا 1', 'لوقا 2']);
      expect(p.marks, [
        (stage: 0, paper: 0, childId: 'a', mark: 9),
        (stage: 0, paper: 1, childId: 'a', mark: 8),
        (stage: 0, paper: 1, childId: 'b', mark: 7),
      ]);
      expect(p.ready, isTrue);
    });

    test('a first Saturday that puts a graded paper ahead is refused', () {
      final p = plan()..first = DateTime(2026, 12, 12);
      expect(p.inFuture?.paper.title, 'لوقا 1');
      expect(p.inFuture?.date, DateTime(2026, 12, 19));
      expect(p.ready, isFalse);
    });

    test('old tests are deleted; one that stays keeps its Saturday', () {
      final p = plan(unstaged: [
        paper('t1', 'تجربة', DateTime(2026, 12, 5), marks: 2),
        paper('t2', 'تجربة 2', DateTime(2026, 11, 7)),
      ]);
      expect(p.deleteIds, ['t1', 't2']);
      expect(p.dated.first.date, DateTime(2026, 12, 5));
      p.keep.add('t1');
      expect(p.deleteIds, ['t2']);
      expect(p.dated.map((d) => d.date).take(2),
          [DateTime(2026, 11, 28), DateTime(2026, 12, 12)]);
    });

    test('a holiday stays skipped though an old test is on it', () {
      final p = plan(
        unstaged: [paper('t1', 'تجربة', DateTime(2026, 12, 5))],
        blocked: {DateTime(2026, 12, 5)},
      );
      expect(p.dated.map((d) => d.date).take(2),
          [DateTime(2026, 11, 28), DateTime(2026, 12, 12)]);
      expect(p.isFree(DateTime(2026, 12, 5)), isFalse);
    });

    test('a skipped name sends nothing', () {
      final p = plan(lines: const [
        GradeLine('مينا جورج', '3 إبتدائى أولاد', [9]),
        GradeLine('غريب', '3 إبتدائى أولاد', [5]),
      ]);
      expect(p.waiting, 1);
      expect(p.ready, isFalse);
      p.matches[1].skipped = true;
      expect(p.waiting, 0);
      expect(p.ready, isTrue);
      expect(p.marks, hasLength(1));
    });
  });

  group('with other competitions in the year', () {
    test('one still to come waits for it', () {
      final p = plan(groups: [
        SetupGroup(id: 'g', name: 'أعمال', stages: [
          SetupStage(id: 's', name: 'الأولى', papers: [
            paper('x', 'أعمال 1', DateTime(2026, 12, 19)),
          ]),
        ]),
      ]);
      expect(p.newSetup!.groups.map((g) => g.id), [null, 'g']);
      expect(p.newSetup!.papers.last.date, DateTime(2026, 12, 26));
      expect(p.ready, isTrue);
    });

    test('marks already on those Saturdays: not twice', () {
      final p = plan(groups: [
        SetupGroup(id: 'g', name: 'لوقا', stages: [
          SetupStage(id: 's', name: 'الأولى', papers: [
            paper('x', 'مقدمة', DateTime(2026, 12, 5), marks: 2),
            paper('y', 'لوقا 1', DateTime(2026, 12, 12), marks: 2),
          ]),
        ]),
      ]);
      expect(p.newSetup, isNull);
      expect(p.ready, isFalse);
    });
  });
}
