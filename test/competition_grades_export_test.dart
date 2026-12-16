// The grades file laid out like the Google sheet, and choosing what to export.
import 'package:excel/excel.dart' hide Border;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/services/competition_board.dart';
import 'package:sabtawya/data/services/competition_sheet.dart';
import 'package:sabtawya/data/services/excel_service.dart';
import 'package:sabtawya/features/competitions/competition_export_sheet.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/competition_server.dart' hide Row;
import 'support/permission_session.dart';

Competition _paper(String id, String title, int week, String? stage) =>
    Competition(
      id: id,
      title: title,
      weekDate: DateTime(2026, 10, 3 + 7 * week),
      maxMark: 10,
      createdBy: 'u',
      createdAt: DateTime(2026),
      stageId: stage,
    );

CompetitionMark _mark(String paper, String child, int mark) => CompetitionMark(
      id: '$paper$child',
      competitionId: paper,
      childId: child,
      mark: mark,
      markedBy: 'u',
      markedAt: DateTime(2026),
    );

BoardChild _child(String id, String name, String className) => BoardChild(
      id: id,
      name: name,
      classId: className,
      className: className,
      gender: Gender.boy,
    );

CompetitionStage _stage(String id, String name, int position) =>
    CompetitionStage(
        id: id, yearId: 'y', groupId: 'g', name: name, position: position);

/// Stage 1 held, stage 2 half held, stage 3 not yet.
CompetitionBoard _board() => CompetitionBoard(
      stages: [
        _stage('s1', 'المرحلة الأولى', 1),
        _stage('s2', 'المرحلة التانية', 2),
        _stage('s3', 'المرحلة التالتة', 3),
      ],
      papers: [
        _paper('p1', 'مقدمة', 0, 's1'),
        _paper('p2', 'لوقا 1 - ج1', 1, 's1'),
        _paper('p3', 'لوقا 2', 2, 's2'),
        _paper('p4', 'لوقا 3', 3, 's2'),
        _paper('p5', 'لوقا 4', 4, 's3'),
        _paper('old', 'تجربة', 5, null),
      ],
      children: [
        _child('a', 'أبانوب', '3 ولاد'),
        _child('b', 'بيشوي', '3 ولاد'),
        _child('m', 'مارينا', '3 بنات'),
      ],
      marks: [
        _mark('p1', 'a', 10),
        _mark('p2', 'a', 7),
        _mark('p3', 'a', 0),
        _mark('p1', 'b', 5),
        _mark('old', 'm', 9),
      ],
      levels: const CompetitionLevels(firstPct: 80, secondPct: 57, thirdPct: 2),
    );

/// A tab as text, blanks as ''.
List<List<String>> _tab(List<int> bytes, String name) => [
      for (final row in Excel.decodeBytes(bytes).tables[name]!.rows)
        [
          for (final cell in row)
            switch (cell?.value) {
              null => '',
              DoubleCellValue(:final value)
                  when value == value.roundToDouble() =>
                '${value.toInt()}',
              final v => '$v',
            }
        ],
    ];

void main() {
  group('the year file', () {
    final bytes = ExcelService.competitionGradesWorkbook(_board());
    final grades = _tab(bytes, 'الدرجات');
    String at(int row, String column) =>
        grades[row][grades[1].indexWhere((h) => h.startsWith(column))];

    test('has the sheet\'s three tabs, the grades first', () {
      final book = Excel.decodeBytes(bytes);
      expect(book.tables.keys, ['الدرجات', 'ملخص المستويات', 'المستويات']);
    });

    test('each stage over its papers, then its total and level', () {
      expect(grades[0][grades[1].indexOf('مقدمة')], 'المرحلة الأولى');
      expect(grades[0][grades[1].indexOf('لوقا 2')], 'المرحلة التانية');
      expect(grades[0][grades[1].indexOf('لوقا 4')], 'المرحلة التالتة');
      expect(grades[1].any((h) => h.contains('تجربة')), isFalse);
    });

    test('children by class then name, blanks empty and zeros 0', () {
      expect([for (final r in grades.skip(2)) r[1]],
          ['أبانوب', 'بيشوي', 'مارينا']);
      expect(at(2, 'لوقا 2'), '0');
      expect(at(3, 'لوقا 2'), '');
      expect(at(4, 'مقدمة'), '');
    });

    test('totals and levels are the board\'s', () {
      expect(at(2, 'مجموع المرحلة الأولى'), '17');
      expect(at(2, 'مستوى المرحلة الأولى'), 'مستوى اول');
      expect(at(3, 'مستوى المرحلة الأولى'), 'مستوى تالت');
      expect(at(4, 'مستوى المرحلة الأولى'), 'بدون مستوى');
      // Nothing held: neither a total nor a level.
      expect(at(2, 'مجموع المرحلة التالتة'), '');
      expect(at(2, 'مستوى المرحلة التالتة'), '');
      // 17 of the 30 held so far is 56.7%, under the 57%.
      expect(at(2, 'المجموع الكلي'), '17');
      expect(at(2, 'النسبة'), '56.7');
      expect(at(2, 'المستوى العام'), 'مستوى تالت');
      expect(grades[1].any((h) => h.contains('من 30')), isTrue);
    });

    test('the classes by level, in the year and each stage held', () {
      final rows = _tab(bytes, 'ملخص المستويات')
          .skipWhile((r) => r[0] != 'المرحلة')
          .skip(1)
          .toList();
      expect(rows, [
        ['المسابقة لحد دلوقتي', '3 ولاد', '2', '0', '0', '2', '0'],
        ['المسابقة لحد دلوقتي', '3 بنات', '1', '0', '0', '0', '1'],
        ['المسابقة لحد دلوقتي', 'الإجمالي', '3', '0', '0', '2', '1'],
        ['المرحلة الأولى', '3 ولاد', '2', '1', '0', '1', '0'],
        ['المرحلة الأولى', '3 بنات', '1', '0', '0', '0', '1'],
        ['المرحلة الأولى', 'الإجمالي', '3', '1', '0', '1', '1'],
        ['المرحلة التانية', '3 ولاد', '2', '0', '0', '0', '2'],
        ['المرحلة التانية', '3 بنات', '1', '0', '0', '0', '1'],
        ['المرحلة التانية', 'الإجمالي', '3', '0', '0', '0', '3'],
      ]);
    });

    test('is read back as the grades sheet, with the same marks', () {
      final sheet = CompetitionSheet.parse(bytes);
      expect([for (final s in sheet.stages) s.name],
          ['المرحلة الأولى', 'المرحلة التانية', 'المرحلة التالتة']);
      expect([for (final p in sheet.stages[0].papers) p.title],
          ['مقدمة', 'لوقا 1 - ج1']);
      expect(sheet.bad, isEmpty);
      expect([
        for (final r in sheet.rows) [r.name, r.className, r.marks],
      ], [
        [
          'أبانوب',
          '3 ولاد',
          {(0, 0): 10, (0, 1): 7, (1, 0): 0}
        ],
        [
          'بيشوي',
          '3 ولاد',
          {(0, 0): 5}
        ],
        ['مارينا', '3 بنات', <(int, int), int>{}],
      ]);
      expect((
        sheet.levels.firstPct,
        sheet.levels.secondPct,
        sheet.levels.thirdPct
      ), (
        80,
        57,
        2
      ));
    });
  });

  test('one stage has only its papers', () {
    final bytes =
        ExcelService.competitionGradesWorkbook(_board(), stageIds: {'s1'});
    final grades = _tab(bytes, 'الدرجات');
    expect(grades[0].where((c) => c.isNotEmpty), ['المرحلة الأولى']);
    expect(grades[1].where((c) => c.isNotEmpty), [
      '#',
      'الاسم',
      'الفصل',
      'مقدمة',
      'لوقا 1 - ج1',
      'مجموع المرحلة الأولى\n(من 20)',
      'مستوى المرحلة الأولى',
    ]);
    expect(grades[2].take(7),
        ['1', 'أبانوب', '3 ولاد', '10', '7', '17', 'مستوى اول']);
    final periods = _tab(bytes, 'ملخص المستويات')
        .skipWhile((r) => r[0] != 'المرحلة')
        .skip(1)
        .map((r) => r[0])
        .toSet();
    expect(periods, {'المرحلة الأولى'});
  });

  test('several stages: theirs alone, then their total together', () {
    final bytes = ExcelService.competitionGradesWorkbook(_board(),
        stageIds: {'s1', 's2'});
    final grades = _tab(bytes, 'الدرجات');
    expect(grades[0].where((c) => c.isNotEmpty),
        ['المرحلة الأولى', 'المرحلة التانية', 'المراحل المختارة']);
    expect(grades[1], isNot(contains('لوقا 4')));
    // Out of the two stages' four papers, three of them held.
    final total = grades[1].indexWhere((h) => h.startsWith('المجموع الكلي'));
    expect(grades[1][total], contains('من 40'));
    expect(grades[1][total + 1], contains('من 30'));
    expect(grades[2][total], '17');
    final periods = _tab(bytes, 'ملخص المستويات')
        .skipWhile((r) => r[0] != 'المرحلة')
        .skip(1)
        .map((r) => r[0])
        .toSet();
    expect(periods,
        {'المراحل المختارة', 'المرحلة الأولى', 'المرحلة التانية'});
    expect([for (final s in CompetitionSheet.parse(bytes).stages) s.name],
        ['المرحلة الأولى', 'المرحلة التانية']);
  });

  test('a stage that has no papers yet is left out', () {
    final board = CompetitionBoard(
      stages: [_stage('s1', 'الأولى', 1), _stage('s2', 'فاضية', 2)],
      papers: [_paper('p1', 'مقدمة', 0, 's1')],
      children: [_child('a', 'أبانوب', '3 ولاد')],
      marks: const [],
    );
    final bytes = ExcelService.competitionGradesWorkbook(board);
    expect([for (final s in CompetitionSheet.parse(bytes).stages) s.name],
        ['الأولى']);
  });

  group('choosing what to export', () {
    late CompetitionServer server;
    setUp(() => server = CompetitionServer());
    tearDown(() => server.dispose());

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> tap(WidgetTester tester, Finder finder) async {
      await tester.tap(finder);
      await settle(tester);
    }

    Future<List<GradesExport?>> open(
        WidgetTester tester, CompetitionBoard board) async {
      final picked = <GradesExport?>[];
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                picked.add(await chooseGradesExport(context, board)),
            child: const Text('افتح'),
          ),
        ),
      ));
      await tap(tester, find.text('افتح'));
      return picked;
    }

    testWidgets('all of it, one of its stages, or papers', (tester) async {
      final picked = await open(tester, _board());
      // Ready as it opens: the sheet, for all of it.
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      await tap(tester, find.text('افتح'));
      await tap(tester, find.text('المرحلة التانية'));
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      await tap(tester, find.text('افتح'));
      await tap(tester, find.text(AppStrings.competitionExportPapers));
      // The button says that a choice comes next.
      await tap(tester, find.text(AppStrings.exportCompetitionsHint));
      expect(picked, const [
        GradesExport(),
        GradesExport(stageIds: {'s2'}),
        GradesExport(papers: true),
      ]);
    });

    testWidgets('slides to celebrate with, with the same choices',
        (tester) async {
      final picked = await open(tester, _board());
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text(AppStrings.exportMakeSlides));
      await tap(tester, find.text('افتح'));
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text('المرحلة التانية'));
      await tap(tester, find.text(AppStrings.exportMakeSlides));
      await tap(tester, find.text('افتح'));
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text(AppStrings.competitionExportPapers));
      await tap(tester, find.text(AppStrings.exportCompetitionsHint));
      expect(picked, const [
        GradesExport(slides: true),
        GradesExport(stageIds: {'s2'}, slides: true),
        GradesExport(papers: true, slides: true),
      ]);
    });

    testWidgets('a stage with no marks yet says so, and makes no slides',
        (tester) async {
      final picked = await open(tester, _board());
      await tap(tester, find.text('المرحلة التالتة'));
      expect(find.text(AppStrings.exportStageNoMarks), findsNothing);
      await tap(tester, find.text(AppStrings.celebrationExport));
      expect(find.text(AppStrings.exportStageNoMarks), findsOneWidget);
      await tap(tester, find.text(AppStrings.exportMakeSlides));
      expect(picked, isEmpty);
      await tap(tester, find.text('المرحلة الأولى'));
      expect(find.text(AppStrings.exportStageNoMarks), findsNothing);
      await tap(tester, find.text(AppStrings.exportMakeSlides));
      // With one that has marks, there is something to make.
      expect(picked, const [
        GradesExport(stageIds: {'s1', 's3'}, slides: true),
      ]);
    });

    testWidgets('several stages together, in either file', (tester) async {
      final picked = await open(tester, _board());
      await tap(tester, find.text('المرحلة الأولى'));
      await tap(tester, find.text('المرحلة التالتة'));
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      await tap(tester, find.text('افتح'));
      // A second tap takes a stage off.
      await tap(tester, find.text('المرحلة الأولى'));
      await tap(tester, find.text('المرحلة التانية'));
      await tap(tester, find.text('المرحلة الأولى'));
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text(AppStrings.exportMakeSlides));
      await tap(tester, find.text('افتح'));
      // None left, or every one, is the whole competition.
      await tap(tester, find.text('المرحلة الأولى'));
      await tap(tester, find.text('المرحلة الأولى'));
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      await tap(tester, find.text('افتح'));
      for (final s in ['الأولى', 'التانية', 'التالتة']) {
        await tap(tester, find.text('المرحلة $s'));
      }
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      expect(picked, const [
        GradesExport(stageIds: {'s1', 's3'}),
        GradesExport(stageIds: {'s2'}, slides: true),
        GradesExport(),
        GradesExport(),
      ]);
    });

    testWidgets('changing the file keeps what was chosen',
        (tester) async {
      final picked = await open(tester, _board());
      await tap(tester, find.text('المرحلة التانية'));
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text(AppStrings.exportMakeSlides));
      await tap(tester, find.text('افتح'));
      await tap(tester, find.text(AppStrings.competitionExportPapers));
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text(AppStrings.exportCompetitionsHint));
      expect(picked, const [
        GradesExport(stageIds: {'s2'}, slides: true),
        GradesExport(papers: true, slides: true),
      ]);
    });

    testWidgets('no marks yet: there is nobody to celebrate', (tester) async {
      final picked = await open(
          tester,
          CompetitionBoard(
            stages: [_stage('s1', 'الأولى', 1)],
            papers: [_paper('p1', 'مقدمة', 0, 's1')],
            children: [_child('a', 'أبانوب', '3 ولاد')],
            marks: const [],
          ));
      expect(find.text(AppStrings.celebrationNobody), findsOneWidget);
      await tap(tester, find.text(AppStrings.celebrationExport));
      expect(find.text(AppStrings.exportMakeSlides), findsNothing);
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      expect(picked, const [GradesExport()]);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 560);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final picked = await open(tester, _board());
      expect(tester.takeException(), isNull);
      // The button stays on screen while the choices scroll.
      await tap(tester, find.text(AppStrings.exportMakeSheet));
      expect(picked, const [GradesExport()]);
    });

    testWidgets('slides of picked papers: only those with marks to pick from',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => exportGrades(
              context,
              _board(),
              const CompetitionGroup(
                  id: 'g',
                  name: 'إنجيل لوقا',
                  position: 0,
                  levels: CompetitionLevels()),
              AttendanceYear(
                id: 'y',
                name: '2026 - 2027',
                startDate: DateTime(2026, 10),
                endDate: DateTime(2027, 9),
                sessionWeekday: 6,
                pointsSundaySchool: 1,
                pointsVespers: 1,
                pointsMass: 1,
                pointsConfession: 1,
                maxPointsPerSession: 4,
                isCurrent: true,
              ),
            ),
            child: const Text('افتح'),
          ),
        ),
      ));
      await tap(tester, find.text('افتح'));
      await tap(tester, find.text(AppStrings.celebrationExport));
      await tap(tester, find.text(AppStrings.competitionExportPapers));
      await tap(tester, find.text(AppStrings.exportCompetitionsHint));
      expect(find.byType(CheckboxListTile), findsNWidgets(3));
      expect(find.text('لوقا 3'), findsNothing);
    });

    testWidgets('papers in no competition are picked one by one',
        (tester) async {
      server
        ..child('a', 'أبانوب')
        ..paper('old', 'تجربة', '2026-10-10', marked: {'a': 5});
      tester.view.physicalSize = const Size(700, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
        value: PermissionSession(role: AppRole.admin),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const CompetitionsScreen(),
        ),
      ));
      await settle(tester);
      await tap(tester, find.byIcon(Icons.ios_share_rounded));
      expect(find.text(AppStrings.exportCompetitionsHint), findsOneWidget);
    });
  });
}
