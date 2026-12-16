import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/repositories/competition_repository.dart';

import 'support/competition_server.dart';

void main() {
  const repository = CompetitionRepository();
  late CompetitionServer server;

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
    final board = await repository.board(server.years.first);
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

  test('the year\'s own levels are used', () async {
    server.levels.add({
      'year_id': 'y',
      'first_pct': 95,
      'second_pct': 60,
      'third_pct': 10,
    });
    final board = await repository.board(server.years.first);
    expect(board.scoreOf('a').level, CompetitionLevel.second);
  });

  test('a past year: who has marks, under the class of their marks', () async {
    server
      ..stage('o1', 'الأولى', year: 'old')
      ..paper('o', 'قديمة', '2025-10-25',
          stage: 'o1',
          year: 'old',
          marked: {'a': 4, 'left': 8},
          className: 'تالتة ولاد');
    final board = await repository.board(server.years.last);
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
    final board = await repository.board(server.years.last);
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
        setup.copyWith(
            levels: const CompetitionLevels(
                firstPct: 90, secondPct: 60, thirdPct: 5)));
    expect(saved.levels.firstPct, 90);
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

  test('importing sends the marks by their place, all in one request',
      () async {
    final setup = await repository.setup('y');
    final done = await repository.importMarks(
      yearId: 'y',
      current: setup,
      deleteIds: const [],
      marks: const [
        (stage: 0, paper: 0, childId: 'a', mark: 3),
        (stage: 0, paper: 1, childId: 'a', mark: 8),
      ],
    );
    expect((done.added, done.kept), (1, 1));
    final (name, sent) = server.writes.single;
    expect(name, 'import_competition_marks');
    expect(sent, {
      'p_year': 'y',
      'p_version': 'v1',
      'p_setup': null,
      'p_delete': <Object>[],
      'p_marks': [
        {'stage': 0, 'paper': 0, 'childId': 'a', 'mark': 3},
        {'stage': 0, 'paper': 1, 'childId': 'a', 'mark': 8},
      ],
    });
  });
}
