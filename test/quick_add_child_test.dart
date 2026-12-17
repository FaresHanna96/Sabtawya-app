// «+ طفل جديد» on the attendance sheet: a short child form (name, gender,
// mother's mobile), and the child lands on the open sheet ticked مدارس الأحد
// without losing the marks not saved yet.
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
  _Session({this.general = false, this.classCount = 1})
      : super(auth: const _NoAuth());

  final bool general;
  final int classCount;

  @override
  bool get isAdmin => classCount > 1;

  @override
  bool get isGeneralServant => general;

  @override
  List<ClassOverview> get myClasses => [
        for (var i = 1; i <= classCount; i++)
          ClassOverview(
            classId: 'c$i',
            className: 'فصل $i',
            sortOrder: i,
            isActive: true,
            activeChildren: 1,
            boysCount: 1,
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

Map<String, dynamic> _child(String id, String name, [String classId = 'c1']) => {
      'id': id,
      'class_id': classId,
      'full_name': name,
      'gender': 'boy',
      'is_active': true,
    };

void main() {
  late SupabaseClient client;
  late List<Map<String, dynamic>> created;
  late List<Map<String, dynamic>> similar;
  late bool locked;

  // The sheet keeps its drafts in a box: one in memory, as file work does not
  // finish inside a widget test.
  setUpAll(() async {
    await Hive.openBox<dynamic>('attendance_drafts', bytes: Uint8List(0));
  });

  setUp(() {
    created = [];
    similar = [];
    locked = false;
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object body = <Object>[];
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
        } else if (path.endsWith('/children') && request.method == 'POST') {
          final sent = jsonDecode(request.body) as Map<String, dynamic>;
          created.add(sent);
          body = {...sent, 'id': 'new', 'is_active': true};
        } else if (path.endsWith('/children')) {
          body = [_child('k1', 'مينا عادل')];
        } else if (path.endsWith('/rpc/similar_children')) {
          body = similar;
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

  Future<void> pumpSheet(WidgetTester tester, _Session session) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: session,
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: const AttendanceScreen(showAppBar: true),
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

  Finder field(String label) => find.ancestor(
        of: find.textContaining(label, findRichText: true),
        matching: find.byType(TextFormField),
      );

  Future<void> openForm(WidgetTester tester) async {
    await _openActions(tester);
    await tester.tap(find.byKey(const ValueKey('quickAddChild')));
    await _settle(tester);
  }

  Future<void> fill(WidgetTester tester, String name, String phone) async {
    await tester.enterText(field(AppStrings.childName), name);
    await tester.enterText(field(AppStrings.motherMobile), phone);
    await tester.tap(find.text(AppStrings.save));
    await _settle(tester);
  }

  testWidgets('the general servant has no button', (tester) async {
    await pumpSheet(tester, _Session(general: true));
    expect(find.text('مينا عادل'), findsOneWidget);
    await _openActions(tester);
    expect(find.byKey(const ValueKey('quickAddChild')), findsNothing);
    await close(tester);
  });

  testWidgets('a locked Saturday has no button', (tester) async {
    locked = true;
    await pumpSheet(tester, _Session());
    await _openActions(tester);
    expect(find.byKey(const ValueKey('quickAddChild')), findsNothing);
    await close(tester);
  });

  testWidgets('the short form asks only name, gender and the mother\'s mobile',
      (tester) async {
    await pumpSheet(tester, _Session());
    await openForm(tester);

    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text(AppStrings.gender), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);

    await fill(tester, 'كيرلس', '');
    expect(find.text(AppStrings.motherMobileRequired), findsOneWidget);
    expect(created, isEmpty);
    await close(tester);
  });

  testWidgets('a name shorter than three parts adds nobody', (tester) async {
    await pumpSheet(tester, _Session());
    await openForm(tester);
    await fill(tester, 'كيرلس عادل', '01012345678');

    expect(find.text(AppStrings.nameThreeParts), findsOneWidget);
    expect(created, isEmpty);
    await close(tester);
  });

  testWidgets('the new child joins the sheet ticked, other marks kept',
      (tester) async {
    await pumpSheet(tester, _Session());
    // An unsaved mark made before adding.
    await tester.tap(find.text(AppStrings.massShort));
    await tester.pump();

    await openForm(tester);
    await fill(tester, 'كيرلس عادل فهمي', '01012345678');

    expect(created.single['class_id'], 'c1');
    expect(created.single['mother_mobile'], '01012345678');
    final cards = tester
        .widgetList<AttendanceEntryCard>(find.byType(AttendanceEntryCard))
        .toList();
    expect(cards.map((c) => c.entry.child.fullName), ['كيرلس عادل فهمي', 'مينا عادل']);
    expect(cards.first.entry.sundaySchool, isTrue);
    expect(cards.first.entry.vespers, isFalse);
    expect(cards.last.entry.mass, isTrue, reason: 'unsaved mark kept');
    expect(find.byKey(const ValueKey('saveAttendance')), findsOneWidget);
    await close(tester);
  });

  testWidgets('picking a look-alike on the sheet ticks it, no new child',
      (tester) async {
    similar = [
      {
        'key': '',
        'child_id': 'k1',
        'full_name': 'مينا عادل',
        'class_id': 'c1',
        'class_name': 'فصل 1',
        'is_active': true,
        'reason': 'same_name',
      },
    ];
    await pumpSheet(tester, _Session());
    await openForm(tester);
    await fill(tester, 'مينا عادل فهمي', '01012345678');
    await tester.tap(find.text(AppStrings.similarMarkPresent).last);
    await _settle(tester);

    expect(created, isEmpty);
    final card = tester
        .widget<AttendanceEntryCard>(find.byType(AttendanceEntryCard));
    expect(card.entry.sundaySchool, isTrue);
    expect(find.byKey(const ValueKey('saveAttendance')), findsOneWidget);
    await close(tester);
  });

  testWidgets('with several classes the form asks which one', (tester) async {
    await pumpSheet(tester, _Session(classCount: 2));
    await openForm(tester);
    await fill(tester, 'كيرلس عادل فهمي', '01012345678');
    expect(find.text(AppStrings.selectClass), findsWidgets);
    expect(created, isEmpty);

    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await _settle(tester);
    await tester.tap(find.text('فصل 2').last);
    await _settle(tester);
    await tester.tap(find.text(AppStrings.save));
    await _settle(tester);
    expect(created.single['class_id'], 'c2');
    expect(find.text('كيرلس عادل فهمي'), findsOneWidget);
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

/// Opens «خيارات», when the sheet offers it.
Future<void> _openActions(WidgetTester tester) async {
  final toggle = find.byKey(const ValueKey('attendanceActions'));
  if (toggle.evaluate().isEmpty) return;
  await tester.tap(toggle);
  await _settle(tester);
}
