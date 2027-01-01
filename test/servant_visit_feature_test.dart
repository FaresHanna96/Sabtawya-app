// A servant's افتقاد (it took قداس's place), end to end against a fake
// database: the admin ticks it, the counts, the reports and the وسام.
import 'dart:convert';

import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/repositories/servant_activity_repository.dart';
import 'package:sabtawya/data/services/excel_service.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/servant_activities/admin_servant_activities_screen.dart';
import 'package:sabtawya/features/servant_activities/servant_activity_detail_screen.dart';
import 'package:sabtawya/features/servant_activities/servant_badges.dart';
import 'package:sabtawya/features/servant_activities/servant_follow_widgets.dart';
import 'package:sabtawya/features/servant_activities/servant_year.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _repo = ServantActivityRepository();

String _iso(DateTime d) => ServantActivityRepository.isoDate(d);

final _now = DateTime.now();
final _today = DateTime(_now.year, _now.month, _now.day);

/// The latest Saturday up to today, and the one still to come.
final _lastSaturday =
    DateTime(_today.year, _today.month, _today.day - (_today.weekday + 1) % 7);
final _nextSaturday =
    DateTime(_lastSaturday.year, _lastSaturday.month, _lastSaturday.day + 7);

/// Sixteen held Saturdays (at least three months), then the coming one.
final _saturdays = [
  for (var i = 15; i >= 0; i--)
    DateTime(
        _lastSaturday.year, _lastSaturday.month, _lastSaturday.day - 7 * i),
  _nextSaturday,
];

/// The tables the servant screens read, held in memory.
class _Database {
  final marks = <Map<String, dynamic>>[];
  final inserted = <Map<String, dynamic>>[];
  final preps = <Map<String, dynamic>>[];
  final updated = <Map<String, dynamic>>[];
  var _id = 0;

  void mark(String type, DateTime date, {String servant = 's1'}) => marks.add({
        'id': 'm${_id++}',
        'servant_id': servant,
        'activity_type': type,
        'date': _iso(date),
        'recorded_by': 'admin',
        'profiles': {'full_name': 'مينا سمير'},
      });

  bool _matches(Map<String, dynamic> row, Map<String, List<String>> query) {
    for (final entry in query.entries) {
      if (!row.containsKey(entry.key)) continue;
      for (final filter in entry.value) {
        final dot = filter.indexOf('.');
        final op = filter.substring(0, dot);
        final value = filter.substring(dot + 1);
        final cell = '${row[entry.key]}';
        if (op == 'eq' && cell != value) return false;
        if (op == 'gte' && cell.compareTo(value) < 0) return false;
        if (op == 'lte' && cell.compareTo(value) > 0) return false;
      }
    }
    return true;
  }

  Future<http.Response> handle(http.Request request) async {
    final table = request.url.pathSegments.last;
    final query = request.url.queryParametersAll;
    http.Response json(Object body, [int status = 200]) => http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
          request: request,
        );

    if (request.url.path.contains('/rpc/')) {
      // No summary function: the app adds the rows up itself.
      return json({'message': 'missing', 'code': 'PGRST202'}, 404);
    }
    if (table == 'profiles') {
      return json([
        {
          'id': 's1',
          'full_name': 'مينا سمير',
          'role': 'servant',
          'is_active': true,
        },
      ]);
    }
    if (table == 'attendance_sessions') {
      if (query['is_break']?.contains('eq.true') ?? false) return json([]);
      final upTo = query['session_date'] ?? const <String>[];
      return json([
        for (final d in _saturdays)
          if (_matches({'session_date': _iso(d)}, {'session_date': upTo}))
            {'id': 'ses-${_iso(d)}', 'session_date': _iso(d)},
      ]);
    }
    if (table == 'servant_attendances') {
      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        inserted.add(body);
        final row = {'id': 'new${_id++}', ...body};
        marks.add(row);
        final one = request.headers['Accept']?.contains('object') ?? false;
        return json(one ? row : [row], 201);
      }
      return json([
        for (final m in marks)
          if (_matches(m, query)) m,
      ]);
    }
    if (table == 'servant_lesson_preps') {
      if (request.method == 'PATCH') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        updated.add(body);
        for (final p in preps) {
          if (_matches(p, {'id': query['id'] ?? const []})) p.addAll(body);
        }
        return json([]);
      }
      return json(preps);
    }
    return json([]);
  }

  void prep(String id, DateTime date, {String status = 'pending'}) =>
      preps.add({
        'id': id,
        'servant_id': 's1',
        'session_id': 'ses-${_iso(date)}',
        'status': status,
        'servant_lesson_prep_photos': <Object>[],
        'attendance_sessions': {'session_date': _iso(date)},
        'profiles': {'full_name': 'مينا سمير'},
      });
}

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
  AttendanceYear? get currentYear => AttendanceYear(
        id: 'y',
        name: 'year',
        startDate: _saturdays.first,
        endDate: _nextSaturday.add(const Duration(days: 60)),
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
  late _Database db;
  late SupabaseClient client;

  setUp(() {
    db = _Database();
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient(db.handle),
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
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester, Widget screen,
      {Size size = const Size(500, 3000), double textScale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: _Admin(),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(
            size: size,
            disableAnimations: true,
            textScaler: TextScaler.linear(textScale),
          ),
          child:
              Directionality(textDirection: TextDirection.rtl, child: screen),
        ),
      ),
    ));
    await settle(tester);
  }

  testWidgets('the admin ticks افتقاد on the Saturday, saved as visit',
      (tester) async {
    await open(tester, const AdminServantActivitiesScreen());
    await tester.tap(find.byType(Tab).at(1));
    await settle(tester);

    expect(find.textContaining('قداس'), findsNothing);
    await tester.tap(find.text(AppStrings.visitShort).first);
    await settle(tester);

    expect(db.inserted.single['activity_type'], 'visit');
    expect(db.inserted.single['servant_id'], 's1');
    expect(db.inserted.single['date'], _iso(_lastSaturday));
  });

  testWidgets('«الكل حضروا» lists its four choices on a short phone',
      (tester) async {
    await open(tester, const AdminServantActivitiesScreen(),
        size: const Size(360, 480), textScale: 1.6);
    await tester.tap(find.byType(Tab).at(1));
    await settle(tester);

    await tester.tap(find.text(AppStrings.allServantsCame));
    await settle(tester);
    expect(find.text(AppStrings.markAllWhich), findsOneWidget);
    expect(tester.takeException(), isNull);
    // The last choice can be reached.
    await tester.scrollUntilVisible(
      find.text(AppStrings.confessionShort).last,
      50,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text(AppStrings.confessionShort).last, findsOneWidget);
  });

  testWidgets('the servant page shows the افتقاد count and the وسام',
      (tester) async {
    for (final d in _saturdays) {
      db.mark('visit', d); // includes the coming Saturday
    }
    db.mark('mass', _lastSaturday); // an old app's late save

    await open(
      tester,
      const ServantActivityDetailScreen(
          servantId: 's1', servantName: 'مينا سمير'),
    );

    // 16 held Saturdays: the coming one is not counted yet.
    expect(find.text('16 من 16'), findsOneWidget);
    expect(find.text(AppStrings.visitShort), findsWidgets);
    expect(find.text(AppStrings.servantBadgeVisit), findsOneWidget);
    expect(find.textContaining('قداس'), findsNothing);
    // Nothing waits: no strip.
    expect(find.text(AppStrings.prepsReview), findsNothing);

    await tester.tap(find.text(AppStrings.servantBadgeVisit));
    await settle(tester);
    expect(find.textContaining(AppStrings.servantBadgeVisitRule),
        findsOneWidget);
  });

  testWidgets('the waiting strip opens the prep, and goes once it is accepted',
      (tester) async {
    db
      ..prep('p1', _lastSaturday)
      // Years ago: not part of this year's page.
      ..prep('old', DateTime(2020, 1, 4));
    await open(
      tester,
      const ServantActivityDetailScreen(
          servantId: 's1', servantName: 'مينا سمير'),
    );
    expect(find.text(AppStrings.prepsWaitingReview(1)), findsOneWidget);
    expect(find.text('0 من 16'), findsNWidgets(5));

    await tester.tap(find.text(AppStrings.prepsReview));
    await settle(tester);
    await tester.tap(find.text(AppStrings.acceptPrep));
    await settle(tester);

    expect(db.updated.single['status'], 'accepted');
    expect(find.text(AppStrings.prepsReview), findsNothing);
    expect(find.text('1 من 16'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(ServantSaturdaysCard),
            matching: find.byIcon(Icons.check_circle_rounded)),
        findsOneWidget);
  });

  group('counts', () {
    setUp(() {
      db
        ..mark('visit', _lastSaturday)
        ..mark('visit', _nextSaturday)
        ..mark('mass', _lastSaturday);
    });

    test('the lists leave out the coming Saturday and old قداس', () async {
      final marks = await _repo.marksForServant(
        servantId: 's1',
        from: _saturdays.first,
        to: _nextSaturday,
      );
      expect(marks.map((m) => (m.activityType, _iso(m.date))),
          [('visit', _iso(_lastSaturday))]);
    });

    test("the Saturday's own page still shows a mark made ahead", () async {
      final marks = await _repo.servantAttendancesForDate(_nextSaturday);
      expect(marks.single.activityType, 'visit');
    });

    test('the summary counts one افتقاد', () async {
      final s = await _repo.activitySummaries(
          from: _saturdays.first, to: _nextSaturday);
      expect(s.single.visitCount, 1);
    });

    test('the monthly report counts one افتقاد', () async {
      db.marks.removeWhere((m) => m['date'] == _iso(_nextSaturday));
      final r = await _repo.servantMonthlyReport(
          year: _lastSaturday.year, month: _lastSaturday.month);
      expect(r.single.visit, 1);
    });
  });

  group('dueOnly', () {
    ServantAttendance m(String type, DateTime d) => ServantAttendance(
        id: type,
        servantId: 's1',
        activityType: type,
        date: d,
        recordedBy: 'a');

    test('a coming افتقاد counts from its Saturday on', () {
      final marks = [m('visit', DateTime(2026, 12, 5))];
      expect(
          ServantActivityRepository.dueOnly(marks, now: DateTime(2026, 12, 4)),
          isEmpty);
      expect(
          ServantActivityRepository.dueOnly(marks, now: DateTime(2026, 12, 5)),
          hasLength(1));
    });

    test('other activities are left as they are', () {
      final marks = [m('confession', DateTime(2026, 12, 5))];
      expect(
          ServantActivityRepository.dueOnly(marks, now: DateTime(2026, 12, 1)),
          hasLength(1));
    });
  });

  group('«خادم مفتقد»', () {
    ServantBadgeState badge(List<DateTime> visits) => ServantYear(
          heldSaturdays: [
            for (var d = DateTime(2026, 9, 5);
                !d.isAfter(DateTime(2026, 11, 28));
                d = DateTime(d.year, d.month, d.day + 7))
              d,
          ],
          marks: [
            for (final d in visits)
              ServantAttendance(
                  id: '$d',
                  servantId: 's1',
                  activityType: 'visit',
                  date: d,
                  recordedBy: 'a'),
          ],
          preps: const [],
          today: DateTime(2026, 11, 29),
        ).badges('s1').singleWhere((b) => b.badge == ServantBadge.visit);

    test('earned with one a month, three months in a row', () {
      final b = badge([
        DateTime(2026, 9, 12),
        DateTime(2026, 10, 3),
        DateTime(2026, 11, 28),
      ]);
      expect(b.earned, isTrue);
      expect(b.progress, 3);
    });

    test('a month without one starts the run again', () {
      final b = badge([DateTime(2026, 9, 12), DateTime(2026, 11, 7)]);
      expect(b.earned, isFalse);
      expect(b.progress, 1);
    });

    test('has its name, rule and look', () {
      expect(ServantBadge.visit.title, 'خادم مفتقد');
      expect(ServantBadge.visit.rule, AppStrings.servantBadgeVisitRule);
    });
  });

  group('reports', () {
    List<String> texts(List<int> bytes) => [
          for (final sheet in Excel.decodeBytes(bytes).tables.values)
            for (final row in sheet.rows)
              for (final cell in row)
                if (cell?.value != null) '${cell!.value}',
        ];

    test('the year sheet has الافتقاد out of the months', () {
      final all = texts(ExcelService.servantYearlyWorkbook(
        summaries: const [
          ServantActivitySummary(
            servantId: 's1',
            servantName: 'مينا',
            totalPreps: 0,
            pendingPreps: 0,
            sundaySchoolCount: 0,
            servantMeetingCount: 0,
            visitCount: 3,
            confessionCount: 0,
          ),
        ],
        heldSaturdays: [DateTime(2026, 10, 3), DateTime(2026, 11, 7)],
      ));
      expect(all, containsAll(['الافتقاد (من 2)', 'عدد المرات: 3\nالنسبة المئوية: 100%', '33.3']));
      expect(all.where((t) => t.contains('قداس')), isEmpty);
    });

    test('the month sheet has الافتقاد', () {
      final all = texts(ExcelService.servantMonthlyWorkbook(
        data: const [
          ServantMonthlyReport(
            servantId: 's1',
            servantName: 'مينا',
            sundaySchool: 0,
            servantMeeting: 0,
            prepsCount: 0,
            visit: 2,
          ),
        ],
        monthLabel: 'نوفمبر',
      ));
      expect(all, containsAll(['الافتقاد', '2']));
      expect(all.where((t) => t.contains('قداس')), isEmpty);
    });

    test('the WhatsApp month report says افتقاد', () {
      final report = ServantMonthReport(
        month: DateTime(2026, 11),
        held: 4,
        counts: const {'visit': 3},
        preps: 0,
      );
      final text = report.text('مينا');
      expect(text, contains('${AppStrings.visitShort} 3'));
      expect(text, isNot(contains('قداس')));
    });
  });
}
