// Attendance for a servant who sees more classes than they serve.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

class _Session extends PermissionSession {
  _Session({super.permissions});

  @override
  AttendanceYear? get currentYear => AttendanceYear(
        id: 'y',
        name: 'year',
        startDate: DateTime(2020, 1, 1),
        endDate: DateTime(2035, 12, 31),
        sessionWeekday: 6,
        pointsSundaySchool: 5,
        pointsVespers: 5,
        pointsMass: 5,
        pointsConfession: 5,
        maxPointsPerSession: 20,
        isCurrent: true,
      );
}

const _attendance = {
  ServantPermission.viewAllClasses,
  ServantPermission.attendanceAll,
};

Map<String, dynamic> _child(String id, String name, [String classId = 'c1']) => {
      'id': id,
      'class_id': classId,
      'full_name': name,
      'gender': 'boy',
      'is_active': true,
    };

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late SupabaseClient client;
  late bool locked;
  late List<String> writes;

  setUpAll(() async {
    await Hive.openBox<dynamic>('attendance_drafts', bytes: Uint8List(0));
  });

  setUp(() {
    locked = false;
    writes = [];
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object body = <Object>[];
        if (request.method != 'GET') writes.add(request.body);
        if (path.endsWith('/attendance_sessions')) {
          body = [
            for (final c in ['c1', 'c2'])
              if (request.url.query.contains(c))
                {
                  'id': 's-$c',
                  'year_id': 'y',
                  'class_id': c,
                  'session_date': '2026-11-28',
                  'is_locked': locked,
                },
          ];
        } else if (path.endsWith('/events')) {
          body = [
            {
              'id': 'e',
              'title': 'رحلة',
              'event_date': '2035-01-06',
              'cost': 10,
              'created_by': 'a',
              'created_at': '2026-11-01',
            }
          ];
        } else if (path.endsWith('/children')) {
          body = [
            if (request.url.query.contains('c1')) _child('k1', 'مينا عادل'),
            if (request.url.query.contains('c2'))
              _child('k2', 'مارك سامي', 'c2'),
          ];
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
      }),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  Future<void> pump(WidgetTester tester, _Session session,
      {String? classId}) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: session,
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: AttendanceScreen(showAppBar: true, initialClassId: classId),
      ),
    ));
    await _settle(tester);
    await _openActions(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => client.removeAllChannels());
    await tester.pump(const Duration(seconds: 60));
  }

  final markAll = find.byKey(const ValueKey('markAll'));
  final quickAdd = find.byKey(const ValueKey('quickAddChild'));
  final compact = find.byKey(const ValueKey('compactToggle'));

  testWidgets('opens on the served class', (tester) async {
    await pump(tester, _Session());
    expect(find.text('مينا عادل'), findsOneWidget);
    expect(find.text('مارك سامي'), findsNothing);
    expect(markAll, findsOneWidget);
    expect(find.text(AppStrings.viewOnly), findsNothing);
    await close(tester);
  });

  testWidgets('another class is read only', (tester) async {
    await pump(tester, _Session(), classId: 'c2');
    expect(find.text('مارك سامي'), findsOneWidget);
    expect(find.text(AppStrings.viewOnly), findsOneWidget);
    expect(markAll, findsNothing);
    expect(quickAdd, findsNothing);
    // Only the way the list looks is on offer, and nothing to save.
    expect(compact, findsOneWidget);
    expect(find.byKey(const ValueKey('attendanceActions')), findsNothing);
    await tester.tap(find.text('مارك سامي'));
    await _settle(tester);
    expect(find.byKey(const ValueKey('saveAttendance')), findsNothing);
    await close(tester);
    expect(writes, isEmpty);
  });

  testWidgets('«حضور كل الفصول» takes it, adding children stays home',
      (tester) async {
    await pump(tester, _Session(permissions: _attendance), classId: 'c2');
    expect(find.text(AppStrings.viewOnly), findsNothing);
    expect(markAll, findsOneWidget);
    expect(quickAdd, findsNothing);
    await close(tester);
  });

  testWidgets('the booking count covers only the children it can see',
      (tester) async {
    await pump(tester, _Session(), classId: 'c2');
    expect(find.textContaining(AppStrings.bookingFor('رحلة')), findsNothing);
    await close(tester);
  });

  testWidgets('the own class keeps its booking bar', (tester) async {
    await pump(tester, _Session());
    expect(find.textContaining(AppStrings.bookingFor('رحلة')), findsOneWidget);
    expect(find.text(AppStrings.bookedOf(0, 1)), findsOneWidget);
    await close(tester);
  });

  testWidgets('a locked Saturday stays locked', (tester) async {
    locked = true;
    await pump(tester, _Session(permissions: _attendance), classId: 'c2');
    expect(markAll, findsNothing);
    await close(tester);
  });
}

/// Opens «خيارات», when the sheet offers it.
Future<void> _openActions(WidgetTester tester) async {
  final toggle = find.byKey(const ValueKey('attendanceActions'));
  if (toggle.evaluate().isEmpty) return;
  await tester.tap(toggle);
  await _settle(tester);
}
