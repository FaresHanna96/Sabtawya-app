// «أبطال الفصل» (was «ابطال الطايو»): its title, its tabs, who gets the class
// filter, «معاه» on each card, and the child opened from their own page.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/core/widgets/class_group_header.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/classes/class_follow_up_strip.dart';
import 'package:sabtawya/features/reports/reports_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

class _Session extends PermissionSession {
  _Session({super.role, super.permissions, super.served});

  @override
  AttendanceYear? get currentYear => AttendanceYear(
        id: 'y',
        name: 'year',
        startDate: DateTime(2026, 9, 1),
        endDate: DateTime(2027, 8, 31),
        sessionWeekday: 6,
        pointsSundaySchool: 5,
        pointsVespers: 5,
        pointsMass: 5,
        pointsConfession: 5,
        maxPointsPerSession: 20,
        isCurrent: true,
      );
}

Map<String, dynamic> _year(String id, String name, int points,
        {String classId = 'c1'}) =>
    {
      'child_id': id,
      'child_name': name,
      'gender': 'boy',
      'class_id': classId,
      'class_name': 'فصل $classId',
      'year_id': 'y',
      'sessions_total': 10,
      'sessions_attended': 8,
      'points': points,
      'max_points': 200,
      'percentage': 80,
    };

void main() {
  late List<Map<String, dynamic>> report;

  setUp(() {
    report = [_year('k1', 'مينا', 50), _year('k2', 'مارك', 40)];
    Db.testClient = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((r) async {
        final path = r.url.path;
        Object body = <Object>[];
        if (path.endsWith('/v_child_year_report')) {
          body = report;
        } else if (path.endsWith('/rpc/fair_wallets')) {
          // «معاه» is the server's number, whatever this reader can count:
          // مينا spent most of theirs and stays first; مارك earned some in
          // another class.
          body = [
            {'child_id': 'k1', 'available': 5},
            {'child_id': 'k2', 'available': 70},
          ];
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200,
            request: r,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
  });
  tearDown(() => Db.testClient = null);

  Future<void> open(WidgetTester tester, SessionController s,
      {Set<String>? classIds, String? highlight}) async {
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: s,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: ReportsScreen(
            initialClassIds: classIds, highlightChildId: highlight),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  testWidgets('all classes: «أبطال مدارس الأحد», with the class filter',
      (tester) async {
    await open(tester, _Session(role: AppRole.admin));
    expect(find.text(AppStrings.sundaySchoolChampions), findsOneWidget);
    expect(find.byType(ClassFilterChips), findsOneWidget);
    for (final t in [
      AppStrings.rankingTab,
      AppStrings.classReport,
      AppStrings.monthlyReport,
    ]) {
      expect(find.text(t), findsOneWidget);
    }
  });

  testWidgets('several classes: one ranking, a class chip beside each name',
      (tester) async {
    report = [
      _year('k1', 'مينا', 50),
      _year('k2', 'مارك', 40),
      _year('k3', 'بيتر', 45, classId: 'c2'),
      _year('k4', 'كيرلس', 10, classId: 'c2'),
    ];
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await open(
        tester, _Session(role: AppRole.admin, served: const {'c1', 'c2'}));
    expect(find.byType(ClassFilterChips), findsOneWidget);
    expect(find.byType(ClassGroupHeader), findsNothing);
    // By طايو across the classes, not class by class.
    final ys = [
      for (final name in ['مينا', 'بيتر', 'مارك', 'كيرلس'])
        tester.getTopLeft(find.text(name)).dy,
    ];
    expect(ys, [...ys]..sort());
    // One numbering: three cups, then 4.
    expect(find.byIcon(Icons.emoji_events_rounded), findsNWidgets(3));
    expect(find.text('4'), findsOneWidget);
    // The class sits on the name's line.
    final peter =
        find.ancestor(of: find.text('بيتر'), matching: find.byType(Row));
    expect(find.descendant(of: peter.first, matching: find.text('فصل c2')),
        findsOneWidget);
  });

  testWidgets('one class: «أبطال فصل …»', (tester) async {
    await open(tester, _Session(role: AppRole.generalServant),
        classIds: {'c1'});
    expect(find.text(AppStrings.classChampionsOf('فصل c1')), findsOneWidget);
    expect(find.byType(ClassFilterChips), findsOneWidget);
  });

  testWidgets('a plain servant: no class filter, even with two classes',
      (tester) async {
    await open(
        tester, _Session(permissions: const {}, served: const {'c1', 'c2'}));
    expect(find.byType(ClassFilterChips), findsNothing);
  });

  testWidgets('«معاه» on each card; spending leaves the order', (tester) async {
    await open(tester, _Session(role: AppRole.admin), classIds: {'c1'});
    expect(find.textContaining(AppStrings.fairAvailable(5)), findsOneWidget);
    expect(find.textContaining(AppStrings.fairAvailable(70)), findsOneWidget);
    expect(tester.getTopLeft(find.text('مينا')).dy,
        lessThan(tester.getTopLeft(find.text('مارك')).dy));
  });

  testWidgets('opened from a child: that card is marked', (tester) async {
    await open(tester, _Session(role: AppRole.admin),
        classIds: {'c1'}, highlight: 'k2');
    final marked = find.byKey(const ValueKey('ranking-highlight'));
    expect(marked, findsOneWidget);
    expect(find.descendant(of: marked, matching: find.text('مارك')),
        findsOneWidget);
  });

  testWidgets('the class page link reads «أبطال الفصل»', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ClassChampionsLinks(onPoints: () {}, onCommitted: () {}),
      ),
    ));
    expect(find.text(AppStrings.classChampions), findsOneWidget);
    expect(find.text('ابطال الطايو'), findsNothing);
  });
}
