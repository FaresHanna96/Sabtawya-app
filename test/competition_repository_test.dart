import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/models/competition_setup.dart';
import 'package:sabtawya/data/repositories/competition_repository.dart';
import 'package:sabtawya/data/services/competition_board.dart';
import 'package:sabtawya/data/services/competition_planner.dart';

import 'support/competition_server.dart';

void main() {
  const repository = CompetitionRepository();
  late CompetitionServer server;

  Future<CompetitionBoard> boardOf(AttendanceYear year, String group) async =>
      (await repository.year(year)).boardOf(group);

  setUp(() {
    server = CompetitionServer()
      ..years = [testYear('y'), testYear('old', current: false, start: 2025)]
      ..stage('s1', 'الأولى')
      ..paper('p1', 'مقدمة', '2026-10-24',
          stage: 's1', marked: {'a': 9, 'left': 5}, className: 'فصل قديم')
      ..paper('p2', 'لوقا 1', '2026-10-31', stage: 's1')
      ..child('b', 'بيشوي', classId: 'c2', className: 'فصل ب', order: 1)
      ..child('c', 'كيرلس', classId: 'c1', className: 'فصل أ', order: 2)
      ..child('a', 'أبانوب', classId: 'c1', className: 'فصل أ', order: 2)
      ..child('left', 'مينا', active: false);
  });
  tearDown(() => server.dispose());

  test('this year: active children in class order, under today\'s class',
      () async {
    final board = await boardOf(server.years.first, 'g-y');
    expect([for (final c in board.children) (c.name, c.className)], [
      ('بيشوي', 'فصل ب'),
      ('أبانوب', 'فصل أ'),
      ('كيرلس', 'فصل أ'),
    ]);
    expect(board.stages.single.name, 'الأولى');
    expect(board.handedIn('p1'), 1);
    expect(board.next?.id, 'p2');
    expect(board.scoreOf('a').level, CompetitionLevel.first);
  });

  test('a paper only other classes have marks in still counts', () async {
    server
      ..paper('p0', 'زمان', '2026-10-17', stage: 's1', marked: {'b': 10})
      ..marksOfOnly = {'a', 'c'};
    final all = (await repository.year(server.years.first)).boardOf('g-y');
    expect(all.countedIn(null).map((p) => p.id), ['p1'],
        reason: 'who reads every mark needs no word from the server');

    final mine = (await repository.year(server.years.first, classIds: {'c1'}))
        .boardOf('g-y');
    expect(mine.countedIn(null).map((p) => p.id), ['p0', 'p1']);
    expect(mine.handedIn('p0'), 0);
    // 9 of 20 as the admin has it, not 9 of 10.
    expect(mine.scoreOf('a').max, 20);
    expect(mine.scoreOf('a').level, CompetitionLevel.third);
    expect(mine.next?.id, 'p2', reason: 'nobody has marks in it');
  });

  test('each competition has its own papers and levels', () async {
    server
      ..group('g2', 'أعمال', levels: (95, 60, 10))
      ..stage('s2', 'الأولى', group: 'g2')
      ..paper('p3', 'أعمال 1', '2026-11-07', stage: 's2', marked: {'a': 9})
      ..paper('u', 'زمان', '2026-09-05');
    final year = await repository.year(server.years.first);
    expect(year.groups.map((g) => g.name), ['مسابقة لوقا', 'أعمال']);
    expect(year.unstaged.map((p) => p.id), ['u']);
    expect(year.next, isNull, reason: 'the last one has marks');

    final first = year.boardOf('g-y');
    expect(first.papersOf(null).map((p) => p.id), ['p1', 'p2']);
    expect(first.scoreOf('a').max, 10);
    expect(first.scoreOf('a').level, CompetitionLevel.first);
    final second = year.boardOf('g2');
    expect(second.papersOf(null).map((p) => p.id), ['p3']);
    expect(second.scoreOf('a').level, CompetitionLevel.second);
  });

  test('a past year: who has marks, under the class of their marks', () async {
    server
      ..stage('o1', 'الأولى', year: 'old')
      ..paper('o', 'قديمة', '2025-10-25',
          stage: 'o1',
          year: 'old',
          marked: {'a': 4, 'left': 8},
          className: 'تالتة ولاد');
    final board = await boardOf(server.years.last, 'g-old');
    expect([for (final c in board.children) (c.name, c.classId, c.className)], [
      ('أبانوب', 'تالتة ولاد', 'تالتة ولاد'),
      ('مينا', 'تالتة ولاد', 'تالتة ولاد'),
    ]);
    expect(board.papersOf(null).map((p) => p.id), ['o']);
  });

  test('a past year: a child who changed class is under the last one',
      () async {
    server
      ..stage('o1', 'الأولى', year: 'old')
      // Read in the order of their ids: the latest paper first.
      ..paper('o1', 'آخر', '2026-03-07',
          stage: 'o1', year: 'old', marked: {'a': 4}, className: 'رابعة')
      ..paper('o2', 'أول', '2025-10-25',
          stage: 'o1', year: 'old', marked: {'a': 4}, className: 'تالتة')
      ..paper('o3', 'من غير فصل', '2026-03-14',
          stage: 'o1', year: 'old', marked: {'a': 4});
    final board = await boardOf(server.years.last, 'g-old');
    expect(board.children.single.className, 'رابعة');
  });

  test('the years to choose from: those with papers, and this one', () async {
    server.papers.clear();
    expect((await repository.yearsWithPapers()).map((y) => y.id), ['y']);
    server.paper('o', 'قديمة', '2025-10-25', year: 'old');
    expect(
        (await repository.yearsWithPapers()).map((y) => y.id), ['y', 'old']);
  });

  test('Saturdays no paper can take', () async {
    server
      ..breaks = [
        {'break_date': '2026-11-14'},
      ]
      ..paper('u', 'من غير مرحلة', '2026-12-05')
      ..stage('o1', 'الأولى', year: 'old')
      ..paper('o', 'قديمة', '2026-09-05', stage: 'o1', year: 'old')
      ..paper('n', 'من غير سنة', '2026-09-12', year: null);
    expect(await repository.blockedSaturdays('y'), {
      DateTime(2026, 11, 14),
      DateTime(2026, 12, 5),
      DateTime(2026, 9, 5),
      DateTime(2026, 9, 12),
    });
  });

  test('saving sends the version it read; an older one is refused', () async {
    final setup = await repository.setup('y');
    final saved = await repository.saveSetup(
        'y',
        CompetitionPlanner(setup, const {}).changeGroup('g-y',
            levels: const CompetitionLevels(
                firstPct: 90, secondPct: 60, thirdPct: 5)));
    expect(saved.groups.single.levels.firstPct, 90);
    expect(saved.version, isNot(setup.version));
    expect(saved.papers, hasLength(2));

    await expectLater(
      repository.saveSetup('y', setup),
      throwsA(isA<AppFailure>().having((f) => f.message, 'message',
          'حد تاني عدّل المسابقات. افتح الصفحة تاني')),
    );
  });

  test('moving sends every paper in one request', () async {
    await repository.movePapers('y', [
      (id: 'p1', from: DateTime(2026, 10, 24), to: DateTime(2026, 10, 31)),
      (id: 'p2', from: DateTime(2026, 10, 31), to: DateTime(2026, 11, 7)),
    ]);
    final (name, body) = server.writes.single;
    expect(name, 'move_competitions');
    expect(body['p_moves'], [
      {'id': 'p1', 'from': '2026-10-24', 'to': '2026-10-31'},
      {'id': 'p2', 'from': '2026-10-31', 'to': '2026-11-07'},
    ]);
  });

  test('the days this year\'s papers outside the stages hold can be left out',
      () async {
    server
      ..paper('t', 'تجربة', '2026-11-07')
      ..breaks.add({'break_date': '2026-11-14'});
    expect(await repository.blockedSaturdays('y', outside: false),
        {DateTime(2026, 11, 14)});
    expect(await repository.blockedSaturdays('y'),
        {DateTime(2026, 11, 7), DateTime(2026, 11, 14)});
  });

  test('deleting a competition says what was seen', () async {
    final setup = await repository.setup('y');
    await repository.deleteGroup(setup, setup.groups.single);
    final (name, sent) = server.writes.single;
    expect(name, 'delete_competition_group');
    expect(sent, {'p_group': 'g-y', 'p_version': 'v1', 'p_marks': 2});
    expect(server.papers, isEmpty);
  });

  test('importing sends the marks by their place, all in one request',
      () async {
    final setup = await repository.setup('y');
    final planned = CompetitionPlanner(setup, const {}).addGroup(
      name: 'أعمال',
      stages: const [
        SetupStage(name: 'الأولى', papers: [SetupPaper(title: 'أعمال 1')]),
      ],
      first: DateTime(2026, 11, 7),
    )!;
    final added = await repository.importMarks(
      yearId: 'y',
      setup: planned.setup,
      deleteIds: const [],
      marks: const [(stage: 0, paper: 0, childId: 'a', mark: 3)],
    );
    expect(added, 1);
    final (name, sent) = server.writes.single;
    expect(name, 'import_competition_marks');
    expect(sent..remove('p_setup'), {
      'p_year': 'y',
      'p_version': 'v1',
      'p_group': 1,
      'p_delete': <Object>[],
      'p_marks': [
        {'stage': 0, 'paper': 0, 'childId': 'a', 'mark': 3},
      ],
    });
  });
}
