// The activity log screen against a fake server: a class's attendance is one
// card, and searching by a child asks for the class entries it is in.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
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

  setUp(() {
    logRequests = [];
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        Object body = <Object>[];
        if (request.url.path.endsWith('/activity_log')) {
          logRequests.add(request.url);
          body = [_taking];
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

    expect(find.text('مريم سجّل حضور فصل ملائكة'), findsOneWidget);
    expect(
        find.text('السبت، 19 ديسمبر 2026 • حضر 2، غاب 1'), findsOneWidget);
    expect(find.byIcon(Icons.fact_check_rounded), findsOneWidget);
  });

  test('searching by a child also asks for the class entries', () async {
    final found = await const ReportRepository().activityPage(childId: 'k2');
    expect(found.single.isTaking, isTrue);
    expect(logRequests.single.queryParameters['or'],
        '(${ReportRepository.activityOfChild('k2')})');
  });
}
