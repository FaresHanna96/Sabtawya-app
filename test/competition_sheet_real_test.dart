// Checks the real grades sheet on the computer that has it. It holds
// children's names: only counts are printed, and it is never committed.
//   LUKE_SHEET=<path> flutter test test/competition_sheet_real_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/services/competition_board.dart';
import 'package:sabtawya/data/services/competition_sheet.dart';

void main() {
  final path = Platform.environment['LUKE_SHEET'];

  test('the real sheet', () {
    final sheet = CompetitionSheet.parse(File(path!).readAsBytesSync());
    final perPaper = <(int, int), int>{};
    for (final row in sheet.rows) {
      for (final at in row.marks.keys) {
        perPaper[at] = (perPaper[at] ?? 0) + 1;
      }
    }
    final papers = [
      for (final (i, s) in sheet.stages.indexed)
        for (final (j, p) in s.papers.indexed) (i, j, p),
    ];
    // ignore: avoid_print
    print('rows ${sheet.rows.length}, papers ${papers.length}, '
        'graded ${sheet.gradedPapers}, marks ${sheet.markCount}, '
        'bad ${sheet.bad.length}, '
        'per paper ${[for (final (i, j, _) in papers) perPaper[(i, j)] ?? 0]}');

    final day = DateTime(2026, 9);
    final board = CompetitionBoard(
      levels: sheet.levels,
      stages: [
        for (final (i, s) in sheet.stages.indexed)
          CompetitionStage(
              id: '$i',
              yearId: 'y',
              groupId: 'g',
              name: s.name,
              position: i),
      ],
      papers: [
        for (final (n, (i, j, p)) in papers.indexed)
          Competition(
            id: '$i/$j',
            title: p.title,
            weekDate: day.add(Duration(days: 7 * n)),
            maxMark: p.maxMark,
            createdBy: 'u',
            createdAt: day,
            stageId: '$i',
          ),
      ],
      marks: [
        for (final row in sheet.rows)
          for (final m in row.marks.entries)
            CompetitionMark(
              id: '${row.row}/${m.key}',
              competitionId: '${m.key.$1}/${m.key.$2}',
              childId: '${row.row}',
              mark: m.value,
              markedBy: 'u',
              markedAt: day,
            ),
      ],
      children: [
        for (final row in sheet.rows)
          BoardChild(
            id: '${row.row}',
            name: '${row.row}',
            classId: row.className,
            className: row.className,
            gender: Gender.boy,
          ),
      ],
    );
    final levels = board.classLevels(stageId: '0');
    int sum(int Function(ClassLevels) of) =>
        levels.fold(0, (total, c) => total + of(c));
    final stage1 = [
      sum((c) => c.first),
      sum((c) => c.second),
      sum((c) => c.third),
      sum((c) => c.none),
    ];
    // ignore: avoid_print
    print('stage 1 levels $stage1');
    expect(stage1.reduce((a, b) => a + b), sheet.rows.length);
    expect(papers, hasLength(30));
  }, skip: path == null ? 'LUKE_SHEET is not set' : false);
}
