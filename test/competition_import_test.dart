// What importing the grades sheet will do, worked out before saving anything.
// Made-up names only.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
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
    List<SetupStage> stages = const [],
    List<SetupPaper> unstaged = const [],
    List<CompetitionMark> marks = const [],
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
        levels: const CompetitionLevels(),
        stages: stages,
        unstaged: unstaged,
      ),
      board: CompetitionBoard(
        stages: const [],
        papers: const [],
        marks: marks,
        children: children,
      ),
      blocked: blocked,
      today: today,
    );
  }

  SetupPaper paper(String id, String title, DateTime date, {int marks = 0}) =>
      SetupPaper(id: id, title: title, date: date, marks: marks);

  CompetitionMark mark(String paper, String child, int value) =>
      CompetitionMark(
        id: '$paper$child',
        competitionId: paper,
        childId: child,
        mark: value,
        markedBy: 'u',
        markedAt: today,
      );

  group('a year not set up', () {
    test('the last graded paper lands on the last Saturday', () {
      final p = plan();
      expect(p.isNewYear, isTrue);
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
      expect(setup.levels.firstPct, 90);
      expect(setup.stages.map((s) => s.name), ['الأولى', 'التانية']);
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

  group('a year already set up', () {
    SheetImport again() => plan(
          stages: [
            SetupStage(id: 's1', name: 'الأولى', papers: [
              // Reordered since, and one spelled differently.
              paper('p2', 'لوقا  1', DateTime(2026, 10, 24), marks: 2),
              paper('p1', 'مقدمه', DateTime(2026, 10, 31), marks: 1),
            ]),
            const SetupStage(id: 's2', name: 'التانية', papers: []),
          ],
          unstaged: [paper('t1', 'تجربة', DateTime(2026, 12, 5))],
          marks: [mark('p1', 'a', 9), mark('p2', 'a', 6)],
        );

    test('marks go by the stage and the paper\'s name', () {
      final p = again();
      expect(p.isNewYear, isFalse);
      expect(p.newSetup, isNull);
      expect(p.deleteIds, isEmpty);
      expect(p.dated, isEmpty);
      expect(p.marks, [
        (stage: 0, paper: 1, childId: 'a', mark: 9),
        (stage: 0, paper: 0, childId: 'a', mark: 8),
        (stage: 0, paper: 0, childId: 'b', mark: 7),
      ]);
      expect(p.ready, isTrue);
    });

    test('lists what the app lacks, and where the marks differ', () {
      final p = again();
      expect(p.missing.map((x) => x.title), ['لوقا 2']);
      final d = p.differences.single;
      expect((d.child.name, d.paper, d.inSheet, d.inApp),
          ('مينا جورج', 'لوقا 1', 8, 6));
    });

    test('a mark over the app\'s full mark is listed, not sent', () {
      final p = plan(stages: [
        SetupStage(id: 's1', name: 'الأولى', papers: [
          SetupPaper(
              id: 'p1',
              title: 'مقدمة',
              maxMark: 5,
              date: DateTime(2026, 10, 24)),
        ]),
      ]);
      expect(p.marks, isEmpty);
      expect(p.tooHigh.single.text, '9');
      expect(p.ready, isFalse);
    });
  });
}
