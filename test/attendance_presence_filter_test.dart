// «الكل / حضور / غياب / لسه» on the attendance sheet: lists the children by
// whether any of the four activities is ticked. It only narrows the list.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

/// Came to قداس only (not مدارس الأحد): still «حضور».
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
    bool asTab = false,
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
        // As a tab it sits inside the shell's own Scaffold.
        home: asTab
            ? Scaffold(
                body: AttendanceScreen(initialDate: DateTime(2026, 11, 28)),
              )
            : AttendanceScreen(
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

  Finder segment(AttendancePresence p) =>
      find.byKey(ValueKey('presence-${p.name}'));

  AttendancePresence chosen(WidgetTester tester) => tester
      .widget<AttendancePresenceBar>(find.byType(AttendancePresenceBar))
      .value;

  /// The number of each: all, attended, absent, not marked yet.
  List<int?> counts(WidgetTester tester) {
    final bar = tester
        .widget<AttendancePresenceBar>(find.byType(AttendancePresenceBar));
    return [for (final p in AttendancePresence.values) bar.counts[p]];
  }

  Future<void> pick(WidgetTester tester, AttendancePresence p) async {
    await tester.tap(segment(p));
    await _settle(tester);
  }

  List<String> listed(WidgetTester tester) => [
        for (final c in tester
            .widgetList<AttendanceEntryCard>(find.byType(AttendanceEntryCard)))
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

    expect(chosen(tester), AttendancePresence.all);
    expect(listed(tester), [_came, _absent, _unrecorded]);
    await close(tester);
  });

  testWidgets('«حضور» lists a child ticked in any activity', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.attended);

    expect(listed(tester), [_came]);
    await close(tester);
  });

  testWidgets('«غياب» lists the saved absent, «لسه» the unrecorded',
      (tester) async {
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.absent);

    expect(listed(tester), [_absent]);
    await pick(tester, AttendancePresence.unmarked);
    expect(listed(tester), [_unrecorded]);
    await pick(tester, AttendancePresence.all);
    expect(listed(tester), [_came, _absent, _unrecorded]);
    await close(tester);
  });

  testWidgets('a child ticked in «غياب» stays until saved', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.absent);

    await tester.tap(mark(_absent, AppStrings.sundaySchoolShort));
    await tester.pump();
    // Still there for the second activity.
    await tester.tap(mark(_absent, AppStrings.massShort));
    await _settle(tester);
    expect(listed(tester), [_absent]);

    await tester.tap(find.byKey(const ValueKey('saveAttendance')));
    await _settle(tester);

    expect(saved['s-new']!['k2'], containsPair('mass', true));
    // The one nobody ticked was written as absent by the same save.
    expect(listed(tester), [_unrecorded]);
    await close(tester);
  });

  testWidgets('a child unticked in «حضور» stays until saved', (tester) async {
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.attended);

    await tester.tap(mark(_came, AppStrings.massShort));
    await _settle(tester);

    expect(listed(tester), [_came]);
    await close(tester);
  });

  testWidgets('works with the search, and clearing brings everyone back',
      (tester) async {
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.absent);
    await tester.tap(find.byKey(const ValueKey('searchToggle')));
    await _settle(tester);
    final search = find.byKey(const ValueKey('headerSearch'));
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
    await pick(tester, AttendancePresence.attended);

    await tester.tap(find.byTooltip(AppStrings.attendanceDate).first);
    await _settle(tester);

    expect(chosen(tester), AttendancePresence.attended);
    expect(listed(tester), isEmpty);
    expect(find.text(AppStrings.nobodyAttended), findsOneWidget);
    await close(tester);
  });

  testWidgets('a Saturday nobody marked yet says «لسه», not «غياب»',
      (tester) async {
    await pumpSheet(tester);
    expect(find.text('${AppStrings.notAttendedChip}  1'), findsOneWidget);

    await tester.tap(find.byTooltip(AppStrings.attendanceDate).first);
    await _settle(tester);

    expect(find.text('${AppStrings.notMarkedYetChip}  3'), findsOneWidget);
    expect(segment(AttendancePresence.absent), findsNothing);
    await close(tester);
  });

  testWidgets('says when there is nobody left who did not come',
      (tester) async {
    saved['s-new'] = {
      for (final id in ['k1', 'k3']) id: {'sunday_school': true},
      'k2': <String, dynamic>{},
    };
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.absent);
    await tester.tap(mark(_absent, AppStrings.massShort));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('saveAttendance')));
    await _settle(tester);

    expect(find.text(AppStrings.everyoneAttended), findsOneWidget);
    await close(tester);
  });

  testWidgets('«علّم الكل حضور» only marks the children listed',
      (tester) async {
    await pumpSheet(tester);
    await pick(tester, AttendancePresence.absent);

    await _openActions(tester);
    await tester.tap(find.byKey(const ValueKey('markAll')));
    await _settle(tester);
    await tester.tap(find.text(AppStrings.allActivities));
    await _settle(tester);
    await pick(tester, AttendancePresence.all);

    final cards = tester
        .widgetList<AttendanceEntryCard>(find.byType(AttendanceEntryCard));
    expect(cards.map((c) => c.entry.sundaySchool), [false, true, false]);
    await close(tester);
  });

  testWidgets('the counters always add up, whatever is searched',
      (tester) async {
    await pumpSheet(tester);
    expect(counts(tester), [3, 1, 1, 1]);

    await tester.tap(find.byKey(const ValueKey('searchToggle')));
    await _settle(tester);
    final search = find.byKey(const ValueKey('headerSearch'));
    await tester.enterText(search, 'مينا');
    await _settle(tester);
    expect(counts(tester), [3, 1, 1, 1]);
    await tester.enterText(search, '');
    await _settle(tester);

    // Ticked and not saved yet: counted once, though the line stays where it
    // is until the save.
    await pick(tester, AttendancePresence.absent);
    await tester.tap(mark(_absent, AppStrings.massShort));
    await _settle(tester);
    expect(counts(tester), [3, 2, 0, 1]);
    expect(listed(tester), [_absent]);
    await pick(tester, AttendancePresence.attended);
    expect(listed(tester), [_came, _absent]);

    await tester.tap(find.byKey(const ValueKey('saveAttendance')));
    await _settle(tester);
    expect(counts(tester), [3, 2, 1, 0]);
    await close(tester);
  });

  testWidgets('the class and the Saturday share a row on a phone',
      (tester) async {
    await pumpSheet(tester, size: const Size(360, 2400));

    final name = tester.getCenter(find.text('فصل 1').first);
    final pill = tester.getCenter(find
        .ancestor(
          of: find.byIcon(Icons.event_rounded),
          matching: find.byType(InkWell),
        )
        .first);
    expect((name.dy - pill.dy).abs(), lessThan(6));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  final markAll = find.byKey(const ValueKey('markAll'));

  testWidgets('the shortcuts hold the list actions and the day ones',
      (tester) async {
    await pumpSheet(tester);
    expect(find.byType(FloatingActionButton), findsNothing);
    await _openActions(tester);
    expect(markAll, findsOneWidget);
    expect(find.byKey(const ValueKey('clearAll')), findsOneWidget);
    expect(find.textContaining(AppStrings.recordedCount), findsOneWidget);
    await close(tester);
  });

  testWidgets('the search opens from its icon and closes clean',
      (tester) async {
    await pumpSheet(tester);
    final toggle = find.byKey(const ValueKey('searchToggle'));
    final header = find.byKey(const ValueKey('headerSearch'));
    expect(header, findsNothing);

    await tester.tap(toggle);
    await _settle(tester);
    await tester.enterText(header, 'مينا');
    await _settle(tester);
    expect(listed(tester), [_absent]);

    await tester.tap(toggle);
    await _settle(tester);
    expect(header, findsNothing);
    expect(listed(tester), [_came, _absent, _unrecorded]);
    await close(tester);
  });

  testWidgets('the last child scrolls clear of the bottom bar', (tester) async {
    await pumpSheet(tester, size: const Size(360, 640));
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await _settle(tester);

    final last = tester.getRect(find.ancestor(
      of: find.text(_unrecorded),
      matching: find.byType(AttendanceEntryCard),
    ));
    final dock = tester.getRect(find.byType(AttendanceDock));
    expect(last.bottom, lessThanOrEqualTo(dock.top));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('class and date are two matching boxes, arrows inside the date',
      (tester) async {
    await pumpSheet(tester, size: const Size(360, 2400));

    final classBox = find.byKey(const ValueKey('classBox'));
    final dateBox = find.byKey(const ValueKey('dateBox'));
    expect(tester.getSize(classBox).height, tester.getSize(dateBox).height);
    expect(tester.getSize(dateBox).height, inInclusiveRange(44, 48));
    final arrows = find.descendant(
      of: dateBox,
      matching: find.byTooltip(AppStrings.attendanceDate),
    );
    expect(arrows, findsNWidgets(2));
    expect(tester.getSize(arrows.first).width, greaterThanOrEqualTo(40));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  for (final asTab in [false, true]) {
    testWidgets('a message sits above the bottom bar (tab: $asTab)',
        (tester) async {
      await pumpSheet(tester, size: const Size(360, 700), asTab: asTab);
      await _openActions(tester);
      await tester.tap(markAll);
      await _settle(tester);
      await tester.tap(find.text(AppStrings.allActivities));
      await _settle(tester);

      void aboveTheBar() {
        expect(find.byType(SnackBar), findsOneWidget);
        // The bar the person sees, inside the snack bar's own margins.
        final message = tester.getRect(find
            .descendant(
              of: find.byType(SnackBar),
              matching: find.byType(Material),
            )
            .first);
        final dock = tester.getRect(find.byType(AttendanceDock));
        expect(message.bottom, lessThanOrEqualTo(dock.top));
        expect(dock.top - message.bottom, lessThan(24), reason: 'no big gap');
      }

      // «علّم الكل حضور» with its undo, then the message after saving.
      aboveTheBar();
      await tester.tap(find.byKey(const ValueKey('saveAttendance')));
      await _settle(tester);
      expect(find.text(AppStrings.attendanceSaved), findsOneWidget);
      aboveTheBar();
      await close(tester);
    });
  }

  testWidgets('the pinned bar is slim, and its search opens from the icon',
      (tester) async {
    await pumpSheet(tester, size: const Size(360, 370));
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await _settle(tester);

    final toggle = find.byKey(const ValueKey('pinnedSearchToggle'));
    final field = find.byKey(const ValueKey('pinnedSearch'));
    expect(toggle.hitTestable(), findsOneWidget);
    expect(field, findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(toggle);
    await _settle(tester);
    await tester.enterText(field, 'مينا');
    await _settle(tester);
    expect(listed(tester), [_absent]);
    // Still pinned over the now short list, so the search can be closed.
    await tester.tap(toggle);
    await _settle(tester);
    expect(field, findsNothing);
    expect(listed(tester), contains(_came));
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('the hidden pinned bar paints nothing over what is above',
      (tester) async {
    // As in the shell: the offline line sits right above the tab.
    const line = Color(0xFFFF0000);
    tester.view.physicalSize = const Size(360, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final shot = GlobalKey();
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: _Session(),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: RepaintBoundary(
          key: shot,
          child: Column(
            children: [
              const SizedBox(
                  width: 360, height: 30, child: ColoredBox(color: line)),
              Expanded(
                child: AttendanceScreen(initialDate: DateTime(2026, 11, 28)),
              ),
            ],
          ),
        ),
      ),
    ));
    await _settle(tester);

    final boundary =
        shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = (await image.toByteData())!;
      for (var y = 0; y < 30; y++) {
        for (var x = 0; x < 360; x += 4) {
          final at = (y * image.width + x) * 4;
          expect(
            [
              bytes.getUint8(at),
              bytes.getUint8(at + 1),
              bytes.getUint8(at + 2)
            ],
            [255, 0, 0],
            reason: 'covered at $x,$y',
          );
        }
      }
      image.dispose();
    });
    await close(tester);
  });

  testWidgets('the top takes little of the screen', (tester) async {
    await pumpSheet(tester, size: const Size(360, 2400));

    final top = tester.getRect(find.byKey(const ValueKey('classBox'))).top;
    final bottom = tester.getRect(find.byType(AttendancePresenceBar)).bottom;
    expect(bottom - top, lessThanOrEqualTo(140));
    // A past Saturday says only its date.
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('dateBox')),
        matching: find.byType(Text),
      ),
      findsOneWidget,
    );
    await close(tester);
  });

  testWidgets('fits a narrow phone with large text', (tester) async {
    await pumpSheet(tester, size: const Size(320, 2400), textScale: 1.6);
    await pick(tester, AttendancePresence.absent);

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

/// Opens «خيارات», when the sheet offers it.
Future<void> _openActions(WidgetTester tester) async {
  final toggle = find.byKey(const ValueKey('attendanceActions'));
  if (toggle.evaluate().isEmpty) return;
  await tester.tap(toggle);
  await _settle(tester);
}
