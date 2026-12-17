// «خدمتي» end to end against a fake database: the servant's own year, with
// each Saturday and each prep in one place only.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/repositories/servant_activity_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/servant_activities/lesson_prep_screen.dart';
import 'package:sabtawya/features/servant_activities/my_activities_screen.dart';
import 'package:sabtawya/features/servant_activities/servant_follow_widgets.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _iso(DateTime d) => ServantActivityRepository.isoDate(d);

final _now = DateTime.now();

/// A past Saturday-like day: [i] weeks back from yesterday (never today, so
/// the test does not depend on the weekday it runs on).
DateTime _day(int i) => DateTime(_now.year, _now.month, _now.day - 1 - 7 * i);

/// Four held, this week's, and two later ones.
final _days = [for (var i = 3; i >= -3; i--) _day(i)];

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

class _Servant extends SessionController {
  _Servant() : super(auth: const _NoAuth());

  @override
  bool get isAdmin => false;

  @override
  List<ClassOverview> get myClasses => [
        ClassOverview.fromMap(const {'class_id': 'c', 'class_name': 'صف 3'}),
      ];

  @override
  AttendanceYear? get currentYear => AttendanceYear(
        id: 'y',
        name: 'year',
        startDate: _days.first,
        endDate: _days.last,
        sessionWeekday: 6,
        pointsSundaySchool: 5,
        pointsVespers: 5,
        pointsMass: 5,
        pointsConfession: 5,
        maxPointsPerSession: 20,
        isCurrent: true,
      );
}

void main() {
  late SupabaseClient client;
  late List<Map<String, dynamic>> preps;

  Map<String, dynamic> prep(int i, String status) => {
        'id': 'p$i',
        'servant_id': 's1',
        'session_id': 'ses-${_iso(_day(i))}',
        'status': status,
        'attendance_sessions': {'session_date': _iso(_day(i))},
      };

  Future<http.Response> handle(http.Request request) async {
    final table = request.url.pathSegments.last;
    final query = request.url.queryParametersAll;
    http.Response json(Object body) => http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );
    if (table == 'attendance_sessions') {
      if (query['is_break']?.contains('eq.true') ?? false) return json([]);
      return json([
        for (final d in _days)
          {
            'id': 'ses-${_iso(d)}',
            'year_id': 'y',
            'class_id': 'c',
            'session_date': _iso(d),
            'is_locked': false,
          },
      ]);
    }
    if (table == 'servant_lesson_preps') return json(preps);
    if (table == 'servant_attendances') {
      return json([
        for (final i in [0, 1, 2])
          {
            'id': 'm$i',
            'servant_id': 's1',
            'activity_type': 'sunday_school',
            'date': _iso(_day(i)),
            'recorded_by': 'a',
          },
      ]);
    }
    return json([]);
  }

  setUp(() async {
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient(handle),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    String part(Object o) =>
        base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
    final exp = _now.add(const Duration(days: 1)).millisecondsSinceEpoch ~/ 1000;
    await client.auth.setInitialSession(jsonEncode({
      'access_token':
          '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'exp': exp, 'sub': 's1'})}.c2ln',
      'token_type': 'bearer',
      'expires_in': 86400,
      'refresh_token': 'r',
      'user': {
        'id': 's1',
        'aud': 'authenticated',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
        'created_at': _now.toIso8601String(),
      },
    }));
    Db.testClient = client;
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester) async {
    const size = Size(400, 2400);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: _Servant(),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (_, child) => MediaQuery(
          data: const MediaQueryData(size: size, disableAnimations: true),
          child: Directionality(
              textDirection: TextDirection.rtl, child: child!),
        ),
        home: const MyActivitiesScreen(showAppBar: true),
      ),
    ));
    await settle(tester);
  }

  testWidgets('each number once, and the missing prep opens its Saturday',
      (tester) async {
    preps = [
      prep(0, 'accepted'),
      prep(1, 'commented'),
      prep(2, 'pending'),
      prep(-1, 'pending'), // this week's
      prep(-2, 'accepted'), // sent early
    ];
    await open(tester);

    expect(find.text(AppStrings.myActivityReport), findsOneWidget);
    expect(find.text('3 من 4'), findsOneWidget); // خدمة
    expect(find.textContaining('%'), findsNothing);
    expect(find.text(AppStrings.sendMonthReport), findsNothing);
    expect(find.text(AppStrings.prepsCommentedCount(1)), findsOneWidget);

    // This week's prep is in its own card only; the early one is a line.
    expect(find.byType(PrepTodoCard), findsOneWidget);
    expect(find.text(AppStrings.notYet), findsOneWidget);
    // Of the two later Saturdays, only the one with no prep is left.
    expect(
        find.text('${AppStrings.upcomingSaturdays} (1)'), findsOneWidget);

    expect(find.text(AppStrings.missingPrepsHint(1)), findsOneWidget);
    await tester.tap(find.descendant(
        of: find.byType(ServantSaturdaysCard),
        matching: find.byIcon(Icons.upload_rounded)));
    await settle(tester);
    final screen =
        tester.widget<LessonPrepScreen>(find.byType(LessonPrepScreen));
    expect(screen.sessionId, 'ses-${_iso(_day(3))}');
  });

  testWidgets('the comment strip opens the commented prep', (tester) async {
    preps = [
      for (final i in [0, 2, 3]) prep(i, 'accepted'),
      prep(1, 'commented'),
    ];
    await open(tester);
    expect(find.byType(ServantSaturdaysCard), findsOneWidget);
    expect(find.textContaining('ناقصك'), findsNothing);
    await tester.tap(find.text(AppStrings.openComment));
    await settle(tester);
    final screen =
        tester.widget<LessonPrepScreen>(find.byType(LessonPrepScreen));
    expect(screen.sessionId, 'ses-${_iso(_day(1))}');
  });
}
