// A خادم who sees every class still gets their own on the home page and the
// follow-up screens first.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/app_notification.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/repositories/report_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/children/absence_followup_screen.dart';
import 'package:sabtawya/features/children/birthday_screen.dart';
import 'package:sabtawya/features/children/missing_info_screen.dart';
import 'package:sabtawya/features/home/more_counts.dart';
import 'package:sabtawya/features/home/more_entries.dart';
import 'package:sabtawya/features/notifications/notification_router.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

final _today = DateTime.now();

/// Off for «بيانات ناقصة», which opens on the missing birthdays.
bool _born = true;

Map<String, dynamic> _child(String id, String name, String classId) => {
      'id': id,
      'class_id': classId,
      'full_name': name,
      'gender': 'boy',
      'is_active': true,
      // Birthday today, and the rest of the data missing.
      if (_born) 'birth_date': '2016-${_today.month.toString().padLeft(2, '0')}-'
          '${_today.day.toString().padLeft(2, '0')}',
    };

Map<String, dynamic> _streak(String id, String name, String classId) => {
      'year_id': 'y',
      'child_id': id,
      'child_name': name,
      'class_id': classId,
      'absent_streak': 2,
      'present_streak': 0,
    };

Map<String, dynamic> _week(String classId, int present) => {
      'session_date':
          _today.subtract(const Duration(days: 7)).toIso8601String().substring(0, 10),
      'class_id': classId,
      'present_count': present,
      'active_children': 10,
      'recorded_count': 10,
    };

void main() {
  late SupabaseClient client;

  setUpAll(() async {
    await Hive.openBox<dynamic>('asked_missing_info', bytes: Uint8List(0));
  });

  setUp(() {
    _born = true;
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object body = <Object>[];
        if (path.endsWith('/children')) {
          body = [
            _child('k1', 'مينا عادل', 'c1'),
            _child('k2', 'مارك سامي', 'c2'),
          ];
        } else if (path.endsWith('streak') || path.endsWith('streaks')) {
          body = [
            _streak('k1', 'مينا عادل', 'c1'),
            _streak('k2', 'مارك سامي', 'c2'),
          ];
        } else if (path.endsWith('/v_class_session_summary')) {
          body = [_week('c1', 3), _week('c2', 5)];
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

  test('the menu numbers count the own class', () async {
    final scoped = await MoreCounts.load(
        yearId: 'y', isAdmin: false, classIds: {'c1'});
    expect(scoped[MoreCount.absence], 1);
    expect(scoped[MoreCount.missingInfo], 1);
    expect(scoped[MoreCount.birthdays], 1);

    final all = await MoreCounts.load(yearId: 'y', isAdmin: false);
    expect(all[MoreCount.absence], 2);
    expect(all[MoreCount.missingInfo], 2);
    expect(all[MoreCount.birthdays], 2);
  });

  test('the home chart counts the own class', () async {
    const reports = ReportRepository();
    final scoped = await reports.weeklyAttendance('y', classIds: {'c1'});
    expect(scoped.single.present, 3);
    final all = await reports.weeklyAttendance('y');
    expect(all.single.present, 8);
  });

  Future<void> open(WidgetTester tester, Widget screen,
      [PermissionSession? session]) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
      create: (_) => session ?? _Year(),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: screen,
      ),
    ));
    // Not pumpAndSettle: a page may keep a repeating animation.
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final (name, screen) in <(String, Widget Function(bool))>[
    ('absence', (all) => AbsenceFollowUpScreen(allClasses: all)),
    ('missing data', (all) => MissingInfoScreen(allClasses: all)),
    ('birthdays', (all) => BirthdayScreen(allClasses: all)),
  ]) {
    testWidgets('$name opens on the own class', (tester) async {
      _born = name != 'missing data';
      await open(tester, screen(false));
      expect(find.text('مينا عادل'), findsOneWidget);
      expect(find.text('مارك سامي'), findsNothing);
    });

    testWidgets('$name from a service-wide notice opens on all',
        (tester) async {
      _born = name != 'missing data';
      await open(tester, screen(true));
      expect(find.text('مينا عادل'), findsOneWidget);
      expect(find.text('مارك سامي'), findsOneWidget);
    });
  }

  Future<Widget> route(String kind, [String? ref]) async {
    final target = await notificationTarget(
      AppNotification(
        id: 'n',
        kind: kind,
        title: 't',
        body: 'b',
        refId: ref,
        createdAt: DateTime(2026, 12, 1),
      ),
      viewer: const NotificationViewer(),
    );
    return (target as OpenScreen).screen;
  }

  test('notices without a class open on all of them', () async {
    expect(
      (await route('absence_followup') as AbsenceFollowUpScreen).allClasses,
      isTrue,
    );
    expect(
      (await route('missing_info') as MissingInfoScreen).allClasses,
      isTrue,
    );
    expect((await route('birthdays') as BirthdayScreen).allClasses, isTrue);
    final one = await route('absence_followup', 'c2') as AbsenceFollowUpScreen;
    expect(one.allClasses, isFalse);
    expect(one.initialClassIds, {'c2'});
  });
}

class _Year extends PermissionSession {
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
