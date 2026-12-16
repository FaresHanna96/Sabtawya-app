import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/models/competition_setup.dart';
import 'package:sabtawya/data/services/competition_planner.dart';

DateTime _d(int month, int day, [int year = 2026]) =>
    DateTime(year, month, day);

SetupPaper _p(String id, DateTime date, [int marks = 0]) =>
    SetupPaper(id: id, title: 'لوقا $id', date: date, marks: marks);

CompetitionSetup _setup(
  List<List<SetupPaper>> stages, {
  List<SetupPaper> unstaged = const [],
}) =>
    CompetitionSetup(
      version: 'v',
      levels: const CompetitionLevels(),
      stages: [
        for (final (i, papers) in stages.indexed)
          SetupStage(id: 's${i + 1}', name: 'مرحلة ${i + 1}', papers: papers),
      ],
      unstaged: unstaged,
    );

/// Stage by stage: «title d/m».
List<List<String>> _shape(CompetitionSetup? setup) => [
      for (final s in setup!.stages)
        [for (final p in s.papers) '${p.title} ${p.date!.day}/${p.date!.month}'],
    ];

void main() {
  final today = _d(12, 15);
  CompetitionPlanner plan(CompetitionSetup setup,
          [Set<DateTime> blocked = const {}]) =>
      CompetitionPlanner(setup, blocked, today: today);

  final year = _setup([
    [_p('1', _d(12, 5), 4), _p('2', _d(12, 12), 3)],
    [_p('3', _d(12, 19)), _p('4', _d(12, 26))],
  ]);

  group('adding', () {
    test('at the end of the last stage: the next Saturday', () {
      final saved = plan(year).put(title: 'جديدة', maxMark: 20, stageId: 's2')!;
      expect(saved.date, _d(1, 2, 2027));
      expect(saved.moved, isEmpty);
      expect(saved.setup.stages.last.papers.last.maxMark, 20);
      expect(saved.setup.stages.last.papers.last.id, isNull);
    });

    test('to an earlier stage pushes the later papers, and says which', () {
      final saved = plan(year).put(title: 'جديدة', maxMark: 10, stageId: 's1')!;
      expect(saved.date, _d(12, 19));
      expect(
        [for (final m in saved.moved) (m.paper.title, m.from, m.to)],
        [
          ('لوقا 3', _d(12, 19), _d(12, 26)),
          ('لوقا 4', _d(12, 26), _d(1, 2, 2027)),
        ],
      );
    });

    test('with a new stage after the others', () {
      final saved = plan(year)
          .put(title: 'جديدة', maxMark: 10, newStage: ' التالتة ')!;
      expect(saved.setup.stages.map((s) => s.name),
          ['مرحلة 1', 'مرحلة 2', 'التالتة']);
      expect(_shape(saved.setup).last, ['جديدة 2/1']);
    });

    test('the first paper of the year starts on the chosen Saturday', () {
      final planner = plan(_setup([]));
      expect(planner.asksFirstSaturday(null), isTrue);
      final saved = planner.put(
          title: 'مقدمة', maxMark: 10, newStage: 'الأولى', first: _d(10, 24))!;
      expect(saved.date, _d(10, 24));
    });

    test('its turn may be a Saturday already gone: either can be had', () {
      final planner = plan(_setup([
        [_p('1', _d(10, 24), 2)],
      ]));
      expect(
          planner.put(title: 'ج', maxMark: 10, stageId: 's1')!.date, _d(12, 19));
      expect(
          planner.put(title: 'ج', maxMark: 10, stageId: 's1', inTurn: true)!.date,
          _d(10, 31));
    });

    test('no room before papers that have marks', () {
      final planner = plan(_setup([
        [_p('1', _d(12, 5), 4)],
        [_p('2', _d(12, 12), 3)],
      ]));
      expect(planner.put(title: 'ج', maxMark: 10, stageId: 's1'), isNull);
    });
  });

  group('editing', () {
    test('a name changes nothing else', () {
      final saved = plan(year)
          .put(paperId: '3', title: 'تانية', maxMark: 10, stageId: 's2')!;
      expect(_shape(saved.setup).last, ['تانية 19/12', 'لوقا 4 26/12']);
      expect(saved.setup.stages.last.papers.first.id, '3');
      expect(saved.moved, isEmpty);
    });

    test('another stage: to its end, with the dates dealt out again', () {
      final saved = plan(_setup([
        [_p('1', _d(12, 19)), _p('2', _d(12, 26))],
        [_p('3', _d(1, 2, 2027))],
      ])).put(paperId: '1', title: 'لوقا 1', maxMark: 10, stageId: 's2')!;
      expect(_shape(saved.setup), [
        ['لوقا 2 19/12'],
        ['لوقا 3 26/12', 'لوقا 1 2/1'],
      ]);
    });

    test('a paper with marks changes stage by its date only', () {
      final planner = plan(year);
      expect(
        _shape(planner
            .put(paperId: '2', title: 'لوقا 2', maxMark: 10, stageId: 's2')!
            .setup),
        [
          ['لوقا 1 5/12'],
          ['لوقا 2 12/12', 'لوقا 3 19/12', 'لوقا 4 26/12'],
        ],
      );
      expect(
          planner.put(paperId: '1', title: 'x', maxMark: 10, stageId: 's2'),
          isNull);
    });

    test('the first Saturday moves every date after it', () {
      final planner = plan(_setup([
        [_p('1', _d(12, 19)), _p('2', _d(1, 9, 2027))],
      ]));
      expect(planner.asksFirstSaturday('1'), isTrue);
      expect(planner.asksFirstSaturday('2'), isFalse);
      final saved = planner.put(
          paperId: '1',
          title: 'لوقا 1',
          maxMark: 10,
          stageId: 's1',
          first: _d(12, 26))!;
      expect(_shape(saved.setup), [
        ['لوقا 1 26/12', 'لوقا 2 2/1'],
      ]);
    });

    test('once a paper has marks, the first Saturday stays', () {
      expect(plan(year).asksFirstSaturday('1'), isFalse);
      expect(plan(year).isFirst('1'), isTrue);
    });

    test('a paper from outside the stages joins one', () {
      final setup = _setup([
        [_p('1', _d(12, 5), 4)],
      ], unstaged: [
        _p('old', _d(12, 12), 2),
        _p('new', _d(12, 19)),
      ]);
      final planner = plan(setup, {_d(12, 12), _d(12, 19)});
      final marked = planner.put(
          paperId: 'old', title: 'قديمة', maxMark: 10, stageId: 's1')!;
      expect(_shape(marked.setup).single.last, 'قديمة 12/12');
      expect(marked.setup.unstaged.map((p) => p.id), ['new']);
      final blank = planner.put(
          paperId: 'new', title: 'جديدة', maxMark: 10, stageId: 's1')!;
      expect(blank.date, _d(12, 19));
    });
  });

  group('order', () {
    test('two papers without marks swap their dates', () {
      final planner = plan(year);
      expect(planner.movePaper('4', -1), isNotNull);
      expect(_shape(planner.movePaper('4', -1)).last,
          ['لوقا 4 19/12', 'لوقا 3 26/12']);
      expect(planner.movePaper('4', 1), isNull, reason: 'the last');
      expect(planner.movePaper('3', -1), isNull, reason: 'the first');
    });

    test('never past one that has marks', () {
      final planner = plan(_setup([
        [_p('1', _d(12, 12), 4), _p('2', _d(12, 19)), _p('3', _d(12, 26))],
      ]));
      expect(planner.movePaper('2', -1), isNull);
      expect(planner.movePaper('1', 1), isNull);
      expect(planner.movePaper('2', 1), isNotNull);
    });

    test('a stage moves with its papers', () {
      final planner = plan(_setup([
        [_p('1', _d(12, 12), 1)],
        [_p('2', _d(12, 19)), _p('3', _d(12, 26))],
        [_p('4', _d(1, 2, 2027))],
      ]));
      expect(_shape(planner.moveStage('s3', -1)), [
        ['لوقا 1 12/12'],
        ['لوقا 4 19/12'],
        ['لوقا 2 26/12', 'لوقا 3 2/1'],
      ]);
      expect(planner.moveStage('s2', -1), isNull, reason: 'past marks');
      expect(planner.moveStage('s3', 1), isNull);
    });
  });

  group('removing', () {
    test('a paper leaves the others where they were', () {
      expect(_shape(plan(year).removePaper('3')).last, ['لوقا 4 26/12']);
      expect(plan(year).removePaper('1'), isNull, reason: 'it has marks');
    });

    test('a stage only without marks', () {
      expect(_shape(plan(year).removeStage('s2')), hasLength(1));
      expect(plan(year).removeStage('s1'), isNull);
    });

    test('a stage gets another name', () {
      expect(plan(year).renameStage('s1', ' أ ').stages.first.name, 'أ');
    });
  });

  test('what is sent back is what came, plus the change', () {
    final json = {
      'version': 'v',
      'levels': {'first': 85, 'second': 50, 'third': 1},
      'stages': [
        {
          'id': 's1',
          'name': 'الأولى',
          'papers': [
            {
              'id': '1',
              'title': 'مقدمة',
              'maxMark': 10,
              'weekDate': '2026-10-24',
              'marks': 3,
            },
          ],
        },
      ],
      'unstaged': <Object>[],
    };
    final setup = CompetitionSetup.fromMap(json);
    expect(setup.stages.single.papers.single.hasMarks, isTrue);
    expect(AppDateUtils.toIsoDate(setup.stages.single.papers.single.date!),
        '2026-10-24');
    final sent = setup.toMap();
    expect(sent['levels'], json['levels']);
    expect((sent['stages'] as List).single['papers'].single, {
      'id': '1',
      'title': 'مقدمة',
      'maxMark': 10,
      'weekDate': '2026-10-24',
    });
  });
}
