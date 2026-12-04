// المخدومين, الحضور, the activities, the competitions, the announcements and
// the reports
// (ابطال الطايو) show the logo loader until their data arrives (the pale skeleton rows were
// read as "no loader").
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/app_widgets.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/announcements/announcements_screen.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';
import 'package:sabtawya/features/children/children_screen.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/features/events/events_screen.dart';
import 'package:sabtawya/features/reports/reports_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

class _Admin extends SessionController {
  _Admin() : super(auth: const _NoAuth());

  @override
  bool get isAdmin => true;

  @override
  List<ClassOverview> get myClasses => const [
        ClassOverview(
          classId: 'c1',
          className: '5 بنين',
          sortOrder: 1,
          isActive: true,
          activeChildren: 0,
          boysCount: 0,
          girlsCount: 0,
          servantsCount: 1,
        ),
      ];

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

void main() {
  /// Holds every database answer back until the test lets it go.
  late Completer<void> answer;
  late SupabaseClient client;

  // The attendance screen reads its drafts box: opened up front, as file work
  // does not run inside a widget test.
  late Directory dir;
  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('screen_loader');
    Hive.init(dir.path);
    await Hive.openBox<dynamic>('attendance_drafts');
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() {
    answer = Completer<void>();
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        await answer.future;
        return http.Response(
          '[]',
          200,
          headers: {'content-type': 'application/json'},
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

  final screens = <String, Widget Function()>{
    'children': () => const ChildrenScreen(),
    'attendance': () => const AttendanceScreen(),
    'events': () => const EventsScreen(),
    'competitions': () => const CompetitionsScreen(),
    'announcements': () => const AnnouncementsScreen(),
    'reports': () => const ReportsScreen(),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key} shows the loader until its data arrives',
        (tester) async {
      await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
        value: _Admin(),
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: entry.value(),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.byType(LoadingView), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      answer.complete();
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 400));
      }

      expect(find.byType(LoadingView), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
