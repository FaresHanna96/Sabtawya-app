// The activity log screen against a fake server: a class's attendance is one
// card, and searching by a child asks for the class entries it is in.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/repositories/report_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/activity_log/activity_log_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _taking = {
  'id': 7,
  'action': 'insert',
  'entity': 'attendance_records',
  'entity_id': 's1',
  'actor_name': 'مريم',
  'created_at': '2026-12-19T09:00:00Z',
  'details': {
    'kind': 'taking',
    'session_id': 's1',
    'session_date': '2026-12-19',
    'class_name': 'ملائكة',
    'child_ids': ['k1', 'k2', 'k3'],
    'present': 2,
    'absent': 1,
  },
};

void main() {
  late SupabaseClient client;
  late List<Uri> logRequests;
  late List<Map<String, Object?>> Function(Uri) log;

  setUp(() {
    logRequests = [];
    log = (_) => [_taking];
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        Object body = <Object>[];
        if (request.url.path.endsWith('/activity_log')) {
          logRequests.add(request.url);
          body = log(request.url);
        } else if (request.url.path.endsWith('/profiles')) {
          body = [
            {'id': 'p1', 'full_name': 'أبانوب سمير', 'role': 'servant'},
          ];
        }
        return http.Response(jsonEncode(body), 200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request);
      }),
    );
    Db.testClient = client;
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  testWidgets('a class taken is one card with who, class, day and counts',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ActivityLogScreen()));
    await tester.pumpAndSettle();

    expect(find.text('مريم'), findsOneWidget);
    expect(find.text('سجّل حضور فصل ملائكة'), findsOneWidget);
    expect(
        find.text('السبت، 19 ديسمبر 2026 • حضر 2، غاب 1'), findsOneWidget);
    expect(find.byIcon(Icons.fact_check_rounded), findsOneWidget);
  });

  Future<void> openOnPhone(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // The picture of an empty list moves for ever otherwise.
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(const MaterialApp(
      home: Directionality(
          textDirection: TextDirection.rtl, child: ActivityLogScreen()),
    ));
    await tester.pumpAndSettle();
  }

  Map<String, Object?> at(int id, DateTime time) =>
      {..._taking, 'id': id, 'created_at': time.toUtc().toIso8601String()};

  testWidgets('entries sit under the day they happened', (tester) async {
    final now = DateTime.now();
    final noon = DateTime(now.year, now.month, now.day, 12);
    final yesterday = DateTime(now.year, now.month, now.day - 1, 12);
    log = (_) => [at(3, noon), at(2, noon), at(1, yesterday)];
    await openOnPhone(tester);

    expect(find.text('اليوم'), findsOneWidget);
    expect(find.text('أمس'), findsOneWidget);
    expect(find.text('مريم'), findsNWidgets(3));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a servant is picked by name and taken off with the ✕',
      (tester) async {
    await openOnPhone(tester);
    await tester.tap(find.text(AppStrings.logByServant));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أبانوب سمير'));
    await tester.pumpAndSettle();

    expect(logRequests.last.queryParameters['actor_id'], 'eq.p1');
    expect(find.text('أبانوب سمير'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(logRequests.last.queryParameters.containsKey('actor_id'), isFalse);
    expect(find.text(AppStrings.logAnyServant), findsOneWidget);
  });

  testWidgets('kind and period narrow the log, and one tap clears both',
      (tester) async {
    log = (url) =>
        url.queryParameters.containsKey('created_at') ? [] : [_taking];
    await openOnPhone(tester);
    expect(find.text(AppStrings.logClear), findsNothing);

    await tester.tap(find.text(AppStrings.logByEntity));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.logEntityAttendance));
    await tester.pumpAndSettle();
    expect(logRequests.last.queryParameters['entity'], 'eq.attendance_records');

    await tester.tap(find.text(AppStrings.logByPeriod));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.logPeriodWeek));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.logEmptyFiltered), findsOneWidget);

    await tester.tap(find.text(AppStrings.logClear));
    await tester.pumpAndSettle();
    final last = logRequests.last.queryParameters;
    expect(last.containsKey('entity'), isFalse);
    expect(last.containsKey('created_at'), isFalse);
    expect(find.text('سجّل حضور فصل ملائكة'), findsOneWidget);
  });

  testWidgets('scrolling down brings the next page by itself', (tester) async {
    // Small rows: a large answer is read in an isolate, which a widget test
    // does not wait for.
    Map<String, Object?> row(int id, int day) => {
          'id': id,
          'action': 'update',
          'entity': 'children',
          'created_at': DateTime(2026, 12, day, 12).toUtc().toIso8601String(),
        };
    log = (url) => url.queryParameters['offset'] == '50'
        ? [row(1, 18)]
        : [for (var i = 0; i < 50; i++) row(100 - i, 19)];
    await openOnPhone(tester);
    expect(logRequests, hasLength(1));

    await tester.drag(find.byType(ListView), const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(logRequests, hasLength(2));
    await tester.drag(find.byType(ListView), const Offset(0, -6000));
    await tester.pumpAndSettle();
    expect(find.textContaining('الجمعة 18 ديسمبر'), findsOneWidget);
    expect(find.text(AppStrings.logLoadMore), findsNothing);
  });

  test('searching by a child also asks for the class entries', () async {
    final found = await const ReportRepository().activityPage(childId: 'k2');
    expect(found.single.isTaking, isTrue);
    expect(logRequests.single.queryParameters['or'],
        '(${ReportRepository.activityOfChild('k2')})');
  });
}
