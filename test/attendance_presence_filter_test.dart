// «الكل / حضر / ما حضرش» on the attendance sheet: lists the children by
// whether any of the four activities is ticked. It only narrows the list.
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
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

class _Session extends SessionController {
  _Session() : super(auth: const _NoAuth());

  @override
  bool get isAdmin => false;

  @override
  List<ClassOverview> get myClasses => const [
        ClassOverview(
          classId: 'c1',
          className: 'فصل 1',
          sortOrder: 1,
          isActive: true,
          activeChildren: 3,
          boysCount: 3,
          girlsCount: 0,
          servantsCount: 1,
        ),
      ];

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

/// Came to قداس only (not مدارس الأحد): still «حضر».
const _came = 'بيشوي سمير';

/// Saved as absent.
const _absent = 'مينا عادل';

/// No saved row at all.
const _unrecorded = 'يوسف نبيل';

void main() {
  late SupabaseClient client;

  /// The saved marks, by session then child.
  late Map<String, Map<String, Map<String, dynamic>>> saved;

  setUpAll(() async {
    await Hive.openBox<dynamic>('attendance_drafts', bytes: Uint8List(0));
  });

  setUp(() async {
    await Hive.box<dynamic>('attendance_drafts').clear();
    saved = {
      's-old': {},
      's-new': {
        'k1': {'mass': true},
        'k2': <String, dynamic>{},
      },
    };
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        final query = Uri.decodeQueryComponent(request.url.query);
        Object body = <Object>[];
        if (path.endsWith('/attendance_sessions')) {
          body = [
            for (final (id, date) in [
              ('s-old', '2026-11-21'),
              ('s-new', '2026-11-28'),
            ])
              {
                'id': id,
                'year_id': 'y',
                'class_id': 'c1',
                'session_date': date,
                'is_locked': false,
              },
          ];
        } else if (path.endsWith('/children')) {
          body = [
            for (final (id, name) in [
              ('k1', _came),
              ('k2', _absent),
              ('k3', _unrecorded),
            ])
              {
                'id': id,
                'class_id': 'c1',
                'full_name': name,
                'gender': 'boy',
                'is_active': true,
              },
          ];
        } else if (path.endsWith('/v_session_scores')) {
          body = [
            for (final s in saved.entries)
              if (query.contains(s.key))
                for (final r in s.value.entries)
                  {'session_id': s.key, 'child_id': r.key, ...r.value},
          ];
        } else if (path.endsWith('/attendance_records') &&
            request.method == 'POST') {
          final sent = jsonDecode(request.body) as List<dynamic>;
          final keep = request.headers['Prefer']?.contains('ignore') ?? false;
          for (final row in sent.cast<Map<String, dynamic>>()) {
            final rows = saved['${row['session_id']}']!;
            final id = '${row['child_id']}';
            if (keep && rows.containsKey(id)) continue;
            rows[id] = {...?rows[id], ...row};
          }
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

  Future<void> pumpSheet(
    WidgetTester tester, {
    Size size = const Size(800, 2400),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: _Session(),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Directionality(textDirection: TextDirection.rtl, child: app!),
        ),
        home: AttendanceScreen(
          showAppBar: true,
          initialDate: DateTime(2026, 11, 28),
        ),
      ),
    ));
    await _settle(tester);
  }

  /// Unmounts the screen and lets the realtime client's timers run out.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => client.removeAllChannels());
    await tester.pump(const Duration(seconds: 60));
  }

  Finder chip(String label) => find.widgetWithText(ChoiceChip, label);

  Future<void> pick(WidgetTester tester, String label) async {
    await tester.tap(chip(label));
    await _settle(tester);
  }

  List<String> listed(WidgetTester tester) => [
        for (final c in tester.widgetList<AttendanceEntryCard>(
            find.byType(AttendanceEntryCard)))
          c.entry.child.fullName,
      ];

  /// The [activity] button on [name]'s card.
  Finder mark(String name, String activity) => find.descendant(
        of: find.ancestor(
          of: find.text(name),
          matching: find.byType(AttendanceEntryCard),
        ),
        matching: find.text(activity),
      );

  testWidgets('starts on «الكل» with every child listed', (tester) async {
    await pumpSheet(tester);

    expect(tester.widget<ChoiceChip>(chip(AppStrings.all)).selected, isTrue);
    expect(listed(tester), [_came, _absent, _unrecorded]);
    await close(tester);
  });

  testWidgets('«حضر» lists a child ticked in any activity', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.attendedChip);

    expect(listed(tester), [_came]);
    await close(tester);
  });

  testWidgets('«ما حضرش» lists the saved absent and the unrecorded',
      (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.notAttendedChip);

    expect(listed(tester), [_absent, _unrecorded]);
    await pick(tester, AppStrings.all);
    expect(listed(tester), [_came, _absent, _unrecorded]);
    await close(tester);
  });

  testWidgets('a child ticked in «ما حضرش» stays until saved', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.notAttendedChip);

    await tester.tap(mark(_absent, AppStrings.sundaySchoolShort));
    await tester.pump();
    // Still there for the second activity.
    await tester.tap(mark(_absent, AppStrings.massShort));
    await _settle(tester);
    expect(listed(tester), [_absent, _unrecorded]);

    await tester.tap(find.text(AppStrings.saveAttendance));
    await _settle(tester);

    expect(saved['s-new']!['k2'], containsPair('mass', true));
    expect(listed(tester), [_unrecorded]);
    await close(tester);
  });

  testWidgets('a child unticked in «حضر» stays until saved', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.attendedChip);

    await tester.tap(mark(_came, AppStrings.massShort));
    await _settle(tester);

    expect(listed(tester), [_came]);
    await close(tester);
  });

  testWidgets('works with the search, and clearing brings everyone back',
      (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.notAttendedChip);
    // The header's box; the pinned bar above holds a second one.
    final search = find.byType(TextField).first;
    await tester.enterText(search, 'مينا');
    await _settle(tester);
    expect(listed(tester), [_absent]);

    await tester.enterText(search, 'بيشوي');
    await _settle(tester);
    expect(listed(tester), isEmpty);
    expect(find.text(AppStrings.noSearchMatch), findsOneWidget);

    await tester.tap(find.text(AppStrings.clearFilters));
    await _settle(tester);
    expect(listed(tester), [_came, _absent, _unrecorded]);
    await close(tester);
  });

  testWidgets('stays chosen on another Saturday, and says when nobody came',
      (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.attendedChip);

    await tester.tap(find.byTooltip(AppStrings.attendanceDate).first);
    await _settle(tester);

    expect(
        tester.widget<ChoiceChip>(chip(AppStrings.attendedChip)).selected,
        isTrue);
    expect(listed(tester), isEmpty);
    expect(find.text(AppStrings.nobodyAttended), findsOneWidget);
    await close(tester);
  });

  testWidgets('says when there is nobody left who did not come',
      (tester) async {
    saved['s-new'] = {
      for (final id in ['k1', 'k2', 'k3']) id: {'sunday_school': true},
    };
    await pumpSheet(tester);
    await pick(tester, AppStrings.notAttendedChip);

    expect(find.text(AppStrings.everyoneAttended), findsOneWidget);
    await close(tester);
  });

  testWidgets('«تحضير الجميع» only marks the children listed', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AppStrings.notAttendedChip);

    await tester.tap(find.byKey(const ValueKey('markAll')));
    await _settle(tester);
    await tester.tap(find.text(AppStrings.allActivities));
    await _settle(tester);
    await pick(tester, AppStrings.all);

    final cards = tester
        .widgetList<AttendanceEntryCard>(find.byType(AttendanceEntryCard));
    expect(cards.map((c) => c.entry.sundaySchool), [false, true, true]);
    await close(tester);
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    await pumpSheet(tester, size: const Size(320, 2400), textScale: 1.6);
    await pick(tester, AppStrings.notAttendedChip);

    expect(tester.takeException(), isNull);
    await close(tester);
  });
}

/// Requests answer on real futures, and the screens animate for ever in
/// places, so settle with a bounded number of frames.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
