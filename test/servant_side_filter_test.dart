// «خدام ولاد» / «خدام بنات» on «تقييم الخدام» and in the servants' reports,
// against a fake database.
import 'dart:convert';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/excel/export_screen.dart';
import 'package:sabtawya/features/excel/servant_yearly_export.dart';
import 'package:sabtawya/features/servant_activities/admin_servant_activities_screen.dart';
import 'package:sabtawya/features/servant_activities/servant_side.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _person(String id, String name, String? gender,
        {String role = 'servant'}) =>
    {
      'id': id,
      'full_name': name,
      'role': role,
      'gender': gender,
      'is_active': true,
    };

Map<String, dynamic> _serves(String id, String classId, String className) => {
      'assignment_id': 'a$id',
      'class_id': classId,
      'class_name': className,
      'servant_id': id,
      'servant_name': id,
      'servant_is_active': true,
    };

Future<http.Response> _handle(http.Request request) async {
  http.Response json(Object body, [int status = 200]) => http.Response.bytes(
        utf8.encode(jsonEncode(body)),
        status,
        headers: {'content-type': 'application/json; charset=utf-8'},
        request: request,
      );
  if (request.url.path.contains('/rpc/')) {
    return json({'message': 'missing', 'code': 'PGRST202'}, 404);
  }
  return switch (request.url.pathSegments.last) {
    'profiles' => json([
        _person('s1', 'مينا', 'boy'),
        _person('s2', 'مريم', 'girl'),
        _person('s3', 'بيشوي', null), // no gender saved: the class tells
        _person('g1', 'مارينا', 'girl', role: 'general_servant'),
        _person('g2', 'كيرلس', null, role: 'general_servant'),
      ]),
    'v_class_servants' => json([
        _serves('s1', 'c3b', '3 ولاد'),
        _serves('s2', 'c3g', '3 بنات'),
        _serves('s3', 'c4b', '4 ولاد'),
      ]),
    'attendance_sessions' => json([
        {'id': 'ses1', 'session_date': '2026-10-24'},
      ]),
    _ => json([]),
  };
}

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

final _year = AttendanceYear(
  id: 'y',
  name: 'year',
  startDate: DateTime(2026, 9, 26),
  endDate: DateTime(2027, 6, 26),
  sessionWeekday: 6,
  pointsSundaySchool: 5,
  pointsVespers: 5,
  pointsMass: 5,
  pointsConfession: 5,
  maxPointsPerSession: 20,
  isCurrent: true,
);

ClassOverview _class(String id, String name) => ClassOverview(
      classId: id,
      className: name,
      sortOrder: 0,
      isActive: true,
      activeChildren: 0,
      boysCount: 0,
      girlsCount: 0,
      servantsCount: 1,
    );

final _classes = [
  _class('c3b', '3 ولاد'),
  _class('c3g', '3 بنات'),
  _class('c4b', '4 ولاد'),
];

class _Admin extends SessionController {
  _Admin(this.classes) : super(auth: const _NoAuth());
  final List<ClassOverview> classes;
  @override
  List<ClassOverview> get visibleClasses => classes;
  @override
  bool get isAdmin => true;
  @override
  AttendanceYear? get currentYear => _year;
}

void main() {
  late SupabaseClient client;

  setUp(() {
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient(_handle),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, Widget screen,
      {List<ClassOverview> classes = const [],
      Size size = const Size(900, 2400),
      double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: _Admin(classes),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(
              size: size,
              disableAnimations: true,
              textScaler: TextScaler.linear(textScale)),
          child:
              Directionality(textDirection: TextDirection.rtl, child: screen),
        ),
      ),
    ));
    await settle(tester);
  }

  test('the class says the side; the own gender only where it does not', () {
    expect(servantSide(null, '3 ولاد'), Gender.boy);
    expect(servantSide(null, '6 بنات'), Gender.girl);
    expect(servantSide(Gender.girl, '4 ولاد'), Gender.boy);
    expect(servantSide(Gender.girl, null), Gender.girl);
    expect(servantSide(Gender.boy, 'حضانة'), Gender.boy);
    expect(servantSide(null, null), isNull);
  });

  Future<Set<String>?> scope({Set<String> classes = const {}, Gender? side}) =>
      servantIdsInScope(classIds: classes, side: side);

  test('the servants a report covers: classes and side together', () async {
    expect(await scope(), isNull);
    expect(await scope(side: Gender.boy), {'s1', 's3'});
    expect(await scope(side: Gender.girl), {'s2', 'g1'});
    expect(await scope(classes: {'c3b', 'c3g'}), {'s1', 's2'});
    expect(await scope(classes: {'c3b', 'c3g'}, side: Gender.girl), {'s2'});
    expect(await scope(classes: {'c3b'}, side: Gender.girl), isEmpty);
  });

  test('the yearly report holds only the chosen side and says so', () async {
    final bytes = await buildServantYearlyReport(
      year: _year,
      classIds: const {},
      side: Gender.girl,
      scope: AppStrings.girlsServants,
    );
    final text = [
      for (final r in Excel.decodeBytes(bytes!).tables.values.first.rows)
        for (final c in r) '${c?.value ?? ''}',
    ];
    expect(text, containsAll(['مريم', 'مارينا']));
    expect(text, isNot(contains('مينا')));
    expect(text, isNot(contains('بيشوي')));
    expect(text.join('\n'), contains('خدام بنات'));

    expect(
      await buildServantYearlyReport(
          year: _year, classIds: const {'c3b'}, side: Gender.girl),
      isNull,
    );
  });

  Finder sideSwitch([Finder? within]) => within == null
      ? find.byType(ServantSideSwitch)
      : find.descendant(of: within, matching: find.byType(ServantSideSwitch));

  Future<void> pick(WidgetTester tester, String label, [Finder? within]) async {
    await tester.tap(
        find.descendant(of: sideSwitch(within), matching: find.text(label)));
    await settle(tester);
  }

  Gender? picked(WidgetTester tester, [Finder? within]) =>
      tester.widget<ServantSideSwitch>(sideSwitch(within)).selected;

  testWidgets('«تقييم الخدام» shows one side with its count; الكل shows all',
      (tester) async {
    await open(tester, const AdminServantActivitiesScreen());
    for (final n in ['مينا', 'مريم', 'بيشوي', 'مارينا', 'كيرلس']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    // الكل 5, خدام ولاد 2, خدام بنات 2: كيرلس has no known side.
    expect(tester.widget<ServantSideSwitch>(sideSwitch()).counts,
        {null: 5, Gender.boy: 2, Gender.girl: 2});

    await pick(tester, AppStrings.boysServants);
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text('بيشوي'), findsOneWidget);
    for (final n in ['مريم', 'مارينا', 'كيرلس']) {
      expect(find.text(n), findsNothing, reason: n);
    }

    await pick(tester, AppStrings.girlsServants);
    expect(find.text('مريم'), findsOneWidget);
    expect(find.text('مارينا'), findsOneWidget);
    expect(find.text('مينا'), findsNothing);

    await pick(tester, AppStrings.all);
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text('كيرلس'), findsOneWidget);
  });

  testWidgets('a search that finds nobody says so', (tester) async {
    await open(tester, const AdminServantActivitiesScreen());
    expect(find.text(AppStrings.noResults), findsNothing);
    await tester.enterText(find.byType(TextField), 'xyz');
    await settle(tester);
    expect(find.text(AppStrings.noResults), findsOneWidget);
  });

  testWidgets('one button holds every order of the list', (tester) async {
    await open(tester, const AdminServantActivitiesScreen());
    final button = find.textContaining(AppStrings.sortBy);
    expect(find.text('${AppStrings.sortBy}: ${AppStrings.sortServantName}'),
        findsOneWidget);
    await tester.tap(button);
    await settle(tester);
    await tester.tap(find.text(AppStrings.sortServantLowest),
        warnIfMissed: false);
    await settle(tester);
    expect(find.text('${AppStrings.sortBy}: ${AppStrings.sortServantLowest}'),
        findsOneWidget);
  });

  testWidgets('the export sheet starts on the side the screen shows',
      (tester) async {
    await open(tester, const AdminServantActivitiesScreen());
    await pick(tester, AppStrings.girlsServants);
    await tester.tap(find.byTooltip(AppStrings.exportEvent));
    await settle(tester);
    final sheet = find.byType(BottomSheet);
    expect(picked(tester, sheet), Gender.girl);
    // Each report says what it will hold.
    final covers = find.descendant(
        of: sheet,
        matching: find
            .text('${AppStrings.girlsServants} • ${AppStrings.allClasses}'));
    expect(covers, findsNWidgets(2));

    await pick(tester, AppStrings.all, sheet);
    expect(picked(tester, sheet), isNull);
    expect(covers, findsNothing);
  });

  testWidgets('the sheet offers only the classes of the chosen side',
      (tester) async {
    await open(tester, const AdminServantActivitiesScreen(), classes: _classes);
    await tester.tap(find.byTooltip(AppStrings.exportEvent));
    await settle(tester);
    final sheet = find.byType(BottomSheet);
    ClassFilterChips chips() => tester.widget(
        find.descendant(of: sheet, matching: find.byType(ClassFilterChips)));
    expect([for (final c in chips().classes) c.name],
        ['3 ولاد', '3 بنات', '4 ولاد']);

    chips().onChanged({'c3b', 'c3g'});
    await settle(tester);
    await pick(tester, AppStrings.boysServants, sheet);
    expect([for (final c in chips().classes) c.name], ['3 ولاد', '4 ولاد']);
    // A class of the other side is dropped, not left to give an empty report.
    expect(chips().selectedIds, {'c3b'});
  });

  testWidgets('the filters fit a small phone with large text', (tester) async {
    await open(tester, const AdminServantActivitiesScreen(),
        size: const Size(320, 560), textScale: 1.5, classes: _classes);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip(AppStrings.exportEvent));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Excel reports screen offers the sides', (tester) async {
    await open(tester, const ExportScreen());
    await pick(tester, AppStrings.boysServants);
    expect(picked(tester), Gender.boy);
    // The switch, and the two servants' tiles naming what they will hold.
    expect(find.textContaining(AppStrings.boysServants), findsNWidgets(3));
  });
}
