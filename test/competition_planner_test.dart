import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/models/competition_setup.dart';
import 'package:sabtawya/data/services/competition_planner.dart';

DateTime _d(int month, int day, [int year = 2026]) =>
    DateTime(year, month, day);

SetupPaper _p(String id, DateTime date, [int marks = 0]) =>
    SetupPaper(id: id, title: 'لوقا $id', date: date, marks: marks);

/// Groups g1, g2… of stages g1s1, g1s2…
CompetitionSetup _setup(List<List<List<SetupPaper>>> groups) =>
    CompetitionSetup(version: 'v', groups: [
      for (final (g, stages) in groups.indexed)
        SetupGroup(id: 'g${g + 1}', name: 'مسابقة ${g + 1}', stages: [
          for (final (s, papers) in stages.indexed)
            SetupStage(
                id: 'g${g + 1}s${s + 1}', name: 'مرحلة ${s + 1}', papers: papers),
        ]),
    ]);

SetupStage _new(String name, int papers) => SetupStage(name: name, papers: [
      for (var i = 1; i <= papers; i++) SetupPaper(title: '$name $i'),
    ]);

/// Group by group, all its papers: «title d/m».
List<List<String>> _shape(CompetitionSetup? setup) => [
      for (final g in setup!.groups)
        [
          for (final s in g.stages)
            for (final p in s.papers)
              '${p.title} ${p.date!.day}/${p.date!.month}',
        ],
    ];

void main() {
  final today = _d(12, 15);
  CompetitionPlanner plan(CompetitionSetup setup,
          [Set<DateTime> blocked = const {}]) =>
      CompetitionPlanner(setup, blocked, today: today);

  /// Two held, two to come.
  final year = _setup([
    [
      [_p('1', _d(12, 5), 4), _p('2', _d(12, 12), 3)],
      [_p('3', _d(12, 19)), _p('4', _d(12, 26))],
    ],
  ]);

  group('a new competition', () {
    test('in an empty year: one paper each Saturday, holidays skipped', () {
      final planner = plan(_setup([]), {_d(12, 26)});
      expect(planner.startOf(null), _d(12, 19));
      final planned = planner.addGroup(
        name: ' لوقا ',
        stages: [_new('أ', 2), _new('ب', 2)],
        first: _d(12, 19),
      )!;
      expect(planned.setup.groups.single.name, 'لوقا');
      expect(planned.setup.groups.single.stages.map((s) => s.name), ['أ', 'ب']);
      expect(_shape(planned.setup).single,
          ['أ 1 19/12', 'أ 2 2/1', 'ب 1 9/1', 'ب 2 16/1']);
      expect(planned.added, hasLength(4));
      expect(planned.moved, isEmpty);
    });

    test('starts after everything planned already', () {
      expect(plan(year).startOf(null), _d(1, 2, 2027));
    });

    test('before one still to come: that one waits, and it says so', () {
      final planner = plan(_setup([
        [
          [_p('1', _d(1, 2, 2027)), _p('2', _d(1, 9, 2027))],
        ],
      ]));
      final planned = planner.addGroup(
          name: 'ج', stages: [_new('ج', 3)], first: _d(12, 26))!;
      expect(_shape(planned.setup), [
        ['ج 1 26/12', 'ج 2 2/1', 'ج 3 9/1'],
        ['لوقا 1 16/1', 'لوقا 2 23/1'],
      ]);
      expect([for (final m in planned.moved) (m.paper.title, m.to)], [
        ('لوقا 1', _d(1, 16, 2027)),
        ('لوقا 2', _d(1, 23, 2027)),
      ]);
    });

    test('a paper on a new holiday stays until it is postponed', () {
      final planner = plan(year, {_d(12, 19)});
      final first = planner.startOf(null);
      expect(first, _d(1, 2, 2027));
      final planned =
          planner.addGroup(name: 'ج', stages: [_new('ج', 1)], first: first)!;
      expect(planned.moved, isEmpty);
      expect(_shape(planned.setup), [
        ['لوقا 1 5/12', 'لوقا 2 12/12', 'لوقا 3 19/12', 'لوقا 4 26/12'],
        ['ج 1 2/1'],
      ]);
    });

    test('on the very day another starts: that one waits', () {
      final planner = plan(_setup([
        [
          [_p('1', _d(12, 19))],
        ],
        [
          [_p('2', _d(12, 26))],
        ],
      ]));
      expect(planner.canStart(_d(12, 26), null), isTrue);
      final planned = planner.addGroup(
          name: 'ج', stages: [_new('ج', 1)], first: _d(12, 26))!;
      expect(_shape(planned.setup), [
        ['لوقا 1 19/12'],
        ['ج 1 26/12'],
        ['لوقا 2 2/1'],
      ]);
      expect(plan(year).canStart(_d(12, 5), null), isFalse,
          reason: 'it has marks');
    });

    test('never over one that has marks', () {
      expect(
          plan(year).addGroup(
              name: 'ج', stages: [_new('ج', 2)], first: _d(11, 28)),
          isNull);
    });

    test('the days it may start on', () {
      final planner = plan(year, {_d(1, 9, 2027)});
      expect(planner.canStart(_d(11, 28), null), isTrue);
      expect(planner.canStart(_d(12, 12), null), isFalse, reason: 'inside');
      expect(planner.canStart(_d(1, 9, 2027), null), isFalse, reason: 'break');
      expect(planner.canStart(_d(1, 3, 2027), null), isFalse, reason: 'Sunday');
    });
  });

  group('a new stage', () {
    test('goes after the others, and the next competition waits', () {
      final planner = plan(_setup([
        [
          [_p('1', _d(12, 12), 3)],
        ],
        [
          [_p('2', _d(12, 19))],
        ],
      ]));
      expect(planner.startOf('g1'), _d(12, 19));
      final planned = planner.addStage(
          groupId: 'g1', stage: _new('ج', 2), first: _d(12, 19))!;
      expect(_shape(planned.setup), [
        ['لوقا 1 12/12', 'ج 1 19/12', 'ج 2 26/12'],
        ['لوقا 2 2/1'],
      ]);
      expect(planned.moved.single.paper.id, '2');
    });

    test('not before the papers it follows', () {
      expect(plan(year).canStart(_d(12, 26), 'g1'), isFalse);
      expect(plan(year).canStart(_d(1, 2, 2027), 'g1'), isTrue);
    });
  });

  group('one paper', () {
    test('added to the last stage: the next Saturday', () {
      final planner = plan(year);
      final day = planner.dayFor(stageId: 'g1s2');
      expect(day, _d(1, 2, 2027));
      final planned = planner.putPaper(
          stageId: 'g1s2', title: ' جديدة ', maxMark: 20, day: day)!;
      expect(planned.added.single.title, 'جديدة');
      expect(planned.added.single.maxMark, 20);
      expect(planned.moved, isEmpty);
    });

    test('added to an earlier stage pushes the later ones, and says which', () {
      final planner = plan(year);
      final planned = planner.putPaper(
          stageId: 'g1s1',
          title: 'جديدة',
          maxMark: 10,
          day: planner.dayFor(stageId: 'g1s1'))!;
      expect(planned.added.single.date, _d(12, 19));
      expect([for (final m in planned.moved) (m.paper.title, m.from, m.to)], [
        ('لوقا 3', _d(12, 19), _d(12, 26)),
        ('لوقا 4', _d(12, 26), _d(1, 2, 2027)),
      ]);
    });

    test('a Saturday already gone can be chosen, never before the one before',
        () {
      final planner = plan(_setup([
        [
          [_p('1', _d(10, 24), 2)],
        ],
      ]));
      expect(planner.dayFor(stageId: 'g1s1'), _d(12, 19));
      expect(planner.canHold(_d(10, 31), stageId: 'g1s1'), isTrue);
      expect(planner.canHold(_d(10, 24), stageId: 'g1s1'), isFalse);
      expect(
          planner
              .putPaper(
                  stageId: 'g1s1', title: 'ج', maxMark: 10, day: _d(10, 31))!
              .added
              .single
              .date,
          _d(10, 31));
    });

    test('a new name changes nothing else', () {
      final planner = plan(year);
      expect(planner.dayFor(stageId: 'g1s2', paperId: '3'), _d(12, 19));
      final planned = planner.putPaper(
          paperId: '3',
          stageId: 'g1s2',
          title: 'تانية',
          maxMark: 10,
          day: _d(12, 19))!;
      expect(_shape(planned.setup).single.skip(2), ['تانية 19/12', 'لوقا 4 26/12']);
      expect(planned.moved, isEmpty);
    });

    test('another day moves only what it lands on', () {
      final planned = plan(_setup([
        [
          [
            _p('1', _d(12, 19)),
            _p('2', _d(12, 26)),
            _p('3', _d(1, 16, 2027)),
          ],
        ],
      ])).putPaper(
          paperId: '1',
          stageId: 'g1s1',
          title: 'لوقا 1',
          maxMark: 10,
          day: _d(12, 26))!;
      expect(_shape(planned.setup).single,
          ['لوقا 1 26/12', 'لوقا 2 2/1', 'لوقا 3 16/1']);
    });

    test('no room before papers that have marks', () {
      final planner = plan(_setup([
        [
          [_p('1', _d(12, 5), 4)],
          [_p('2', _d(12, 12), 3)],
        ],
      ]));
      expect(
          planner.putPaper(
              stageId: 'g1s1',
              title: 'ج',
              maxMark: 10,
              day: planner.dayFor(stageId: 'g1s1')),
          isNull);
    });

    test('removed, it leaves the others where they were', () {
      expect(_shape(plan(year).removePaper('3')).single,
          ['لوقا 1 5/12', 'لوقا 2 12/12', 'لوقا 4 26/12']);
      expect(plan(year).removePaper('1'), isNull, reason: 'it has marks');
    });

    test('a week later or earlier takes the next competition with it', () {
      final planner = plan(_setup([
        [
          [_p('1', _d(12, 12), 3), _p('2', _d(12, 19))],
        ],
        [
          [_p('3', _d(12, 26))],
        ],
      ]));
      expect(planner.shift('2', later: true),
          {'2': _d(12, 26), '3': _d(1, 2, 2027)});
      expect(planner.shift('2', later: false), isNull, reason: 'taken');
    });
  });

  test('a stage is renamed, and removed only without marks', () {
    final planner = plan(year);
    expect(planner.renameStage('g1s1', ' أ ').groups.single.stages.first.name,
        'أ');
    expect(planner.removeStage('g1s2')!.groups.single.stages, hasLength(1));
    expect(planner.removeStage('g1s1'), isNull);
  });

  test('a competition gets another name and levels, the other stays', () {
    final setup = _setup([
      [<SetupPaper>[]],
      [<SetupPaper>[]],
    ]);
    final renamed = plan(setup).changeGroup('g2',
        name: ' أعمال ',
        levels: const CompetitionLevels(
            firstPct: 90, secondPct: 60, thirdPct: 5));
    expect(renamed.groups.map((g) => g.name), ['مسابقة 1', 'أعمال']);
    expect(renamed.groups.map((g) => g.levels.firstPct), [85, 90]);
  });

  test('what is sent back is what came, plus the change', () {
    final group = {
      'id': 'g1',
      'name': 'لوقا',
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
            },
          ],
        },
      ],
    };
    final setup = CompetitionSetup.fromMap({
      'version': 'v',
      'groups': [group],
      'unstaged': <Object>[],
    });
    expect(AppDateUtils.toIsoDate(setup.papers.single.date!), '2026-10-24');
    expect(setup.toMap(), {
      'groups': [group],
    });
  });
}
