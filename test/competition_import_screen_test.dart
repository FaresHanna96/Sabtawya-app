// «استيراد من شيت الدرجات»: what it shows before saving, the choices it waits
// for, and what it sends. Made-up names only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/connectivity_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/services/file_service.dart';
import 'package:sabtawya/features/competitions/competition_import_screen.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/competition_server.dart' hide Row;
import 'support/grades_sheet.dart';
import 'support/permission_session.dart';

/// The last Saturday (today, on a Saturday), [weeks] later.
DateTime _sat(int weeks) {
  final s = AppDateUtils.lastSaturday(DateTime.now());
  return DateTime(s.year, s.month, s.day + 7 * weeks);
}

String _iso(int weeks) => AppDateUtils.toIsoDate(_sat(weeks));
String _label(int weeks) => AppDateUtils.formatWeekdayMonth(_sat(weeks));

const _boys = '3 إبتدائى أولاد';
const _stages = {
  'الأولى': ['مقدمة', '1'],
  'التانية': ['2'],
};

void main() {
  late CompetitionServer server;

  setUp(() {
    server = CompetitionServer()
      ..child('a', 'أبانوب سمير', className: '3 ولاد')
      ..child('b', 'بيشوي جورج فؤاد', className: '3 ولاد')
      ..child('c', 'كيرلس عادل', className: '3 ولاد')
      ..child('d', 'بيشوي عادل', className: '3 ولاد')
      ..child('e', 'بيشوي جورج',
          classId: 'c2', className: '4 ولاد', order: 2);
  });
  tearDown(() async {
    ConnectivityService.instance.markOnline();
    await server.dispose();
  });

  /// أبانوب matches; «بيشوي جورج» and «غريب فادي» don't.
  const lines = [
    GradeLine('ابانوب سمير', _boys, [9, 8]),
    GradeLine('بيشوي جورج', _boys, [7, 'غ']),
    GradeLine('غريب فادي', _boys, [null, 5]),
  ];

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    AppRole role = AppRole.admin,
  }) async {
    tester.view.physicalSize = const Size(700, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: PermissionSession(role: role),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: page,
      ),
    ));
    await settle(tester);
  }

  Future<void> open(WidgetTester tester, [List<GradeLine> of = lines]) async {
    await show(
      tester,
      CompetitionImportScreen(
        year: server.years.first,
        pick: () async => PickedWorkbook(
            name: 'sheet.xlsx', bytes: gradesSheet(of, stages: _stages)),
      ),
    );
    await tap(tester, find.text(AppStrings.competitionImportPick));
  }

  Finder nameRow(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(SheetNameRow));
  Finder inRow(String name, String text) =>
      find.descendant(of: nameRow(name), matching: find.text(text));
  final save = find.widgetWithText(
      FilledButton, AppStrings.competitionImportTitle);
  bool canSave(WidgetTester tester) =>
      tester.widget<FilledButton>(save).onPressed != null;

  /// Links بيشوي and skips غريب.
  Future<void> decide(WidgetTester tester) async {
    await tap(tester, inRow('بيشوي جورج', AppStrings.competitionImportLink));
    await tap(tester, find.text('بيشوي جورج فؤاد'));
    await tap(tester, inRow('غريب فادي', AppStrings.competitionImportSkip));
  }

  Future<void> confirm(WidgetTester tester) async {
    await tap(tester, save);
    await tap(
        tester,
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
  }

  Map<String, dynamic> sent() {
    expect(server.writes.single.$1, 'import_competition_marks');
    return server.writes.single.$2;
  }

  group('opening it', () {
    testWidgets('the admin, on the empty page and from the menu',
        (tester) async {
      await show(tester, const CompetitionsScreen());
      expect(find.text(AppStrings.competitionImport), findsOneWidget);
      await tap(tester, find.text(AppStrings.competitionImport));
      expect(find.byType(CompetitionImportScreen), findsOneWidget);
    });

    testWidgets('with papers it is in the menu', (tester) async {
      server
        ..stage('s1', 'الأولى')
        ..paper('p1', 'مقدمة', _iso(0), stage: 's1');
      await show(tester, const CompetitionsScreen());
      expect(find.text(AppStrings.competitionImport), findsNothing);
      await tap(
          tester,
          find.descendant(
              of: find.byType(AppBar), matching: find.byIcon(Icons.more_vert)));
      await tap(tester, find.text(AppStrings.competitionImport));
      expect(find.byType(CompetitionImportScreen), findsOneWidget);
    });

    testWidgets('nobody else', (tester) async {
      await show(tester, const CompetitionsScreen(),
          role: AppRole.generalServant);
      expect(find.text(AppStrings.addCompetition), findsOneWidget);
      expect(find.text(AppStrings.competitionImport), findsNothing);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });

    testWidgets('another file is refused, and another can be chosen',
        (tester) async {
      await show(
        tester,
        CompetitionImportScreen(
          year: server.years.first,
          pick: () async => const PickedWorkbook(name: 'x', bytes: [1, 2]),
        ),
      );
      await tap(tester, find.text(AppStrings.competitionImportPick));
      expect(find.text(AppStrings.competitionSheetWrong), findsOneWidget);
      expect(find.text(AppStrings.competitionImportPick), findsOneWidget);
    });
  });

  group('names', () {
    testWidgets('the counts, and saving waits for every name', (tester) async {
      await open(tester);
      expect(find.text('4 درجات'), findsOneWidget);
      expect(find.text('في مسابقتين من الأولى'), findsOneWidget);
      expect(find.text('اسم واحد مطابق'), findsOneWidget);
      expect(find.text('اسمين محتاجين قرارك'), findsOneWidget);
      expect(nameRow('ابانوب سمير'), findsNothing);
      expect(canSave(tester), isFalse);

      await decide(tester);
      expect(
          inRow('بيشوي جورج',
              '$_boys • ${AppStrings.competitionImportLinked('بيشوي جورج فؤاد')}'),
          findsOneWidget);
      expect(
          inRow('غريب فادي',
              '$_boys • ${AppStrings.competitionImportSkipped}'),
          findsOneWidget);
      expect(canSave(tester), isTrue);

      // Changing one's mind.
      await tap(
          tester,
          find.descendant(
              of: nameRow('غريب فادي'),
              matching: find.byTooltip(AppStrings.competitionImportChange)));
      expect(canSave(tester), isFalse);
    });

    testWidgets('the closest first, without who is linked already',
        (tester) async {
      await open(tester);
      await tap(tester, inRow('بيشوي جورج', AppStrings.competitionImportLink));
      final names = [
        for (final t in tester.widgetList<ListTile>(find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(ListTile))))
          (t.title! as Text).data,
      ];
      expect(names,
          ['بيشوي جورج فؤاد', 'بيشوي عادل', 'بيشوي جورج', 'كيرلس عادل']);

      // Searching looks in every class.
      await tester.enterText(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.byType(TextField)),
          'جورج');
      await settle(tester);
      expect(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.byType(ListTile)),
          findsNWidgets(2));
    });
  });

  group('a year not set up', () {
    testWidgets('sends the setup, the deletions and the marks together',
        (tester) async {
      server.paper('t1', 'تجربة', _iso(-9), marked: {'a': 3, 'c': 4});
      server.paper('t2', 'تجربة 2', _iso(-8));
      await open(tester);
      expect(find.text('مقدمة: ${_label(-1)}'), findsOneWidget);
      expect(find.text('لوقا 1: ${_label(0)}'), findsOneWidget);
      // Only the papers that have marks.
      expect(find.textContaining('لوقا 2:'), findsNothing);
      expect(find.text('ابانوب سمير • لوقا 1: «غ»'), findsNothing);
      expect(find.text('بيشوي جورج • لوقا 1: «غ»'), findsOneWidget);

      expect(tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
          .map((t) => t.value), [true, true]);
      expect(find.textContaining('درجتين'), findsOneWidget);
      await tap(tester, find.text('تجربة 2'));

      await decide(tester);
      await tap(tester, save);
      // It says what goes, and that it doesn't come back.
      expect(
          find.descendant(
              of: find.byType(AlertDialog),
              matching: find.textContaining('مسابقة واحدة')),
          findsOneWidget);
      expect(find.textContaining('مش هترجع'), findsOneWidget);
      await tap(
          tester,
          find.descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(FilledButton)));

      final body = sent();
      expect(body['p_delete'], ['t1']);
      expect([
        for (final s in body['p_setup']['stages'] as List)
          for (final p in s['papers'] as List)
            '${s['name']} ${p['title']} ${p['weekDate']}',
      ], [
        'الأولى مقدمة ${_iso(-1)}',
        'الأولى لوقا 1 ${_iso(0)}',
        'التانية لوقا 2 ${_iso(1)}',
      ]);
      expect(body['p_marks'], [
        {'stage': 0, 'paper': 0, 'childId': 'a', 'mark': 9},
        {'stage': 0, 'paper': 1, 'childId': 'a', 'mark': 8},
        {'stage': 0, 'paper': 0, 'childId': 'b', 'mark': 7},
      ]);
      expect(find.text(AppStrings.competitionImportDone), findsOneWidget);
      expect(find.text('اتضافت 3 درجات'), findsOneWidget);
    });

    testWidgets('a first Saturday that puts a graded paper ahead',
        (tester) async {
      await open(tester);
      await decide(tester);
      expect(canSave(tester), isTrue);
      await tap(tester, find.byIcon(Icons.edit_calendar_outlined));
      Navigator.of(tester.element(find.byType(CalendarDatePicker)))
          .pop(_sat(0));
      await settle(tester);
      expect(find.text(AppStrings.competitionImportAhead('لوقا 1', _label(1))),
          findsOneWidget);
      expect(canSave(tester), isFalse);
    });

    testWidgets('a refused save keeps every choice', (tester) async {
      await open(tester);
      await decide(tester);
      server.refuse = ('PT409', 'حد تاني عدّل المسابقات. افتح الصفحة تاني');
      await confirm(tester);
      expect(find.text('حد تاني عدّل المسابقات. افتح الصفحة تاني'),
          findsOneWidget);
      expect(find.text(AppStrings.competitionImportDone), findsNothing);
      expect(canSave(tester), isTrue);

      server
        ..refuse = null
        ..writes.clear();
      await tester.pump(const Duration(seconds: 6));
      await confirm(tester);
      expect((sent()['p_marks'] as List), hasLength(3));
    });

    testWidgets('someone sets the year up meanwhile: their setup is used',
        (tester) async {
      await open(tester);
      await decide(tester);
      server
        ..stage('s1', 'الأولى')
        ..paper('p1', 'مقدمة', _iso(-3), stage: 's1')
        ..version = 2;
      await confirm(tester);
      expect(find.text(AppStrings.competitionImportMissing), findsOneWidget);
      expect(canSave(tester), isTrue);

      server.writes.clear();
      await tester.pump(const Duration(seconds: 6));
      await confirm(tester);
      expect(sent()['p_setup'], isNull);
      expect(sent()['p_marks'], hasLength(2));
    });

    testWidgets('needs the internet', (tester) async {
      await open(tester);
      await decide(tester);
      ConnectivityService.instance.markOffline();
      await tap(tester, save);
      expect(find.text(AppStrings.needsConnection), findsOneWidget);
      expect(server.writes, isEmpty);
    });
  });

  testWidgets('the same sheet again has nothing to move', (tester) async {
    server
      ..stage('s1', 'الأولى')
      ..stage('s2', 'التانية')
      ..paper('p1', 'مقدمة', _iso(-5), stage: 's1', marked: {'a': 6})
      ..paper('p2', 'لوقا 1', _iso(-4), stage: 's1', marked: {'a': 8});
    await open(tester, const [
      GradeLine('ابانوب سمير', _boys, [9, 8]),
    ]);
    expect(find.text(AppStrings.competitionImportNothing), findsOneWidget);
    expect(canSave(tester), isFalse);
  });

  testWidgets('stages made by hand before the sheet: says how to start over',
      (tester) async {
    server
      ..stage('s1', 'الأولى')
      ..paper('p1', 'ورقة', _iso(1), stage: 's1');
    await open(tester);
    expect(find.text(AppStrings.competitionImportStartOver), findsOneWidget);
  });

  testWidgets('a year already set up only takes what is missing',
      (tester) async {
    server
      ..stage('s1', 'الأولى')
      ..stage('s2', 'التانية')
      ..paper('p1', 'مقدمة', _iso(-5), stage: 's1', marked: {'a': 6})
      ..paper('p2', 'لوقا 1', _iso(-4), stage: 's1')
      ..paper('t1', 'تجربة', _iso(-9));
    await open(tester);
    expect(find.text(AppStrings.competitionFirstSaturday), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(find.text(AppStrings.competitionImportMissing), findsOneWidget);
    expect(find.text('لوقا 2'), findsOneWidget);
    expect(find.text(AppStrings.competitionImportStartOver), findsNothing);
    expect(find.text('أبانوب سمير • مقدمة: في الشيت 9، في التطبيق 6'),
        findsOneWidget);

    await decide(tester);
    await tap(tester, save);
    // Only the new ones are promised: one of the three is there already.
    expect(find.text(AppStrings.competitionImportWill(2)), findsOneWidget);
    await tap(
        tester,
        find.descendant(
            of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
    final body = sent();
    expect(body['p_setup'], isNull);
    expect(body['p_delete'], isEmpty);
    expect(find.text('اتضافت درجتين، ودرجة واحدة كانت موجودة'), findsOneWidget);
    expect(
        server.marks.firstWhere(
            (m) => m['competition_id'] == 'p1' && m['child_id'] == 'a')['mark'],
        6);
  });
}
