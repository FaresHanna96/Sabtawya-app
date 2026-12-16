import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/services/competition_board.dart';

const _stages = [
  CompetitionStage(id: 's1', yearId: 'y', name: 'الأولى', position: 1),
  CompetitionStage(id: 's2', yearId: 'y', name: 'التانية', position: 2),
];

/// Paper 1 is on 24 Oct 2026, each next one a week later.
Competition _paper(int n, {String? stage = 's1'}) => Competition(
      id: 'p$n',
      title: 'لوقا $n',
      weekDate: DateTime(2026, 10, 24 + 7 * (n - 1)),
      maxMark: 10,
      createdBy: 'u',
      createdAt: DateTime(2026),
      yearId: 'y',
      stageId: stage,
    );

CompetitionMark _mark(String child, int paper, int mark) => CompetitionMark(
      id: '$child-$paper',
      competitionId: 'p$paper',
      childId: child,
      mark: mark,
      markedBy: 'u',
      markedAt: DateTime(2026),
    );

BoardChild _child(String id, {String classId = 'c1'}) => BoardChild(
      id: id,
      name: id,
      classId: classId,
      className: 'فصل $classId',
      gender: Gender.boy,
    );

/// [marks]: child → paper → mark.
CompetitionBoard _board(
  Map<String, Map<int, int>> marks, {
  List<Competition>? papers,
  List<BoardChild>? children,
}) =>
    CompetitionBoard(
      stages: _stages,
      papers: papers ??
          [
            for (var i = 1; i <= 8; i++) _paper(i),
            for (var i = 9; i <= 10; i++) _paper(i, stage: 's2'),
          ],
      marks: [
        for (final c in marks.entries)
          for (final m in c.value.entries) _mark(c.key, m.key, m.value),
      ],
      children: children ?? [for (final id in marks.keys) _child(id)],
    );

/// [total] spread over papers 1 to 8, ten at most in each.
Map<int, int> _spread(int total) => {
      for (var i = 1; i <= 8; i++) i: (total - 10 * (i - 1)).clamp(0, 10),
    };

void main() {
  test('levels of 80 marks', () {
    final board = _board({
      for (final t in [68, 67, 40, 39, 1, 0]) 't$t': _spread(t),
    });
    expect(
      [for (final t in [68, 67, 40, 39, 1, 0]) board.scoreOf('t$t').level],
      [
        CompetitionLevel.first,
        CompetitionLevel.second,
        CompetitionLevel.second,
        CompetitionLevel.third,
        CompetitionLevel.third,
        CompetitionLevel.none,
      ],
    );
  });

  test('only papers that have marks count in the maximum', () {
    final board = _board({
      'a': {1: 10, 2: 5, 3: 10},
      'b': {1: 4},
    });
    final year = board.scoreOf('a');
    expect((year.total, year.max, year.papers), (25, 30, 3));
    expect(year.percent, closeTo(83.33, 0.01));
    expect(board.scoreOf('a', stageId: 's1').max, 30);
    // Not handed in: the ten marks still count.
    final b = board.scoreOf('b');
    expect((b.total, b.max, b.papers), (4, 30, 1));
  });

  test('a stage without marks has no level yet', () {
    final board = _board({
      'a': {1: 10},
    });
    final s2 = board.scoreOf('a', stageId: 's2');
    expect((s2.max, s2.level, s2.percent), (0, null, 0));
  });

  test('a zero was handed in, a blank was not', () {
    final board = _board({
      'a': {1: 0},
      'b': {2: 7},
    });
    expect(board.handedIn('p1'), 1);
    expect(board.markOf('a', 'p1'), 0);
    expect(board.markOf('b', 'p1'), isNull);
    expect(board.missing('p1').map((c) => c.id), ['b']);
  });

  test('a paper outside the stages is in no total', () {
    final board = _board(
      {
        'a': {1: 5, 2: 9},
      },
      papers: [_paper(1), _paper(2, stage: null)],
    );
    expect(board.unstaged.map((p) => p.id), ['p2']);
    expect(board.papersOf(null).map((p) => p.id), ['p1']);
    final score = board.scoreOf('a');
    expect((score.total, score.max), (5, 10));
  });

  test('papers are in date order whatever order they came in', () {
    final board = _board({}, papers: [_paper(3), _paper(1), _paper(2)]);
    expect(board.papersOf('s1').map((p) => p.id), ['p1', 'p2', 'p3']);
  });

  group('the ranking', () {
    final board = _board(
      {
        'أ': {1: 10, 2: 10},
        'ب': {1: 10, 2: 10},
        'ج': {1: 10, 2: 5},
        'د': {},
        'هـ': {1: 0},
      },
      children: [
        _child('أ'),
        _child('ب', classId: 'c2'),
        _child('ج', classId: 'c2'),
        _child('د', classId: 'c2'),
        _child('هـ'),
      ],
    );

    test('equal totals share a place', () {
      expect(
        board.ranking().map((r) => (r.place, r.child.id)),
        [(1, 'أ'), (1, 'ب'), (3, 'ج'), (4, 'هـ')],
      );
    });

    test('one class starts at 1 again', () {
      expect(
        board.ranking(classIds: {'c2'}).map((r) => (r.place, r.child.id)),
        [(1, 'ب'), (2, 'ج')],
      );
    });

    test('who handed nothing in is counted, not ranked', () {
      expect(board.missing('p1', classIds: {'c2'}).map((c) => c.id), ['د']);
      final rows = board.classLevels();
      expect(rows.map((r) => r.classId), ['c1', 'c2']);
      final c2 = rows.last;
      expect((c2.children, c2.first, c2.second, c2.third, c2.none),
          (3, 1, 1, 0, 1));
      for (final r in rows) {
        expect(r.first + r.second + r.third + r.none, r.children);
      }
    });

    test('a stage ranks only who handed in one of its papers', () {
      expect(board.ranking(stageId: 's2'), isEmpty);
    });
  });

  test('a child no longer active adds to no count, but the paper counts', () {
    final board = _board(
      {
        'a': {1: 10},
        'left': {1: 8, 2: 8},
      },
      children: [_child('a')],
    );
    expect(board.handedIn('p1'), 1);
    expect(board.handedIn('p2'), 0);
    expect(board.scoreOf('a').max, 20);
    expect(board.ranking(), hasLength(1));
    expect(board.classLevels().single.children, 1);
  });

  group('the next paper', () {
    Map<String, Map<int, int>> marked(Iterable<int> papers) => {
          'a': {for (final p in papers) p: 5},
        };

    test('comes after every one that has marks', () {
      expect(_board(marked([1, 2, 4])).next?.id, 'p5');
      expect(_board(marked([])).next?.id, 'p1');
      expect(_board(marked([for (var i = 1; i <= 10; i++) i])).next, isNull);
    });
  });
}
