// Saving and booking from the whole attendance screen, against a fake server:
// what is written, what is left alone, and what the screen says about it.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/connectivity_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

class _Session extends PermissionSession {
  _Session({super.role});

  String yearId = 'y';
  List<String>? classIds;

  void change({String? year, List<String>? classes}) {
    yearId = year ?? yearId;
    classIds = classes ?? classIds;
    notifyListeners();
  }

  @override
  List<ClassOverview> get visibleClasses => classIds == null
      ? super.visibleClasses
      : [for (final id in classIds!) testClass(id)];

  @override
  AttendanceYear? get currentYear => AttendanceYear(
        id: yearId,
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

const _mina = 'مينا عادل';
const _bola = 'بولا نبيل';
const _mark = 'مارك سامي';
const _children = [
  ('k1', _mina, 'c1'),
  ('k2', _bola, 'c1'),
  ('k3', _mark, 'c2'),
];

void main() {
  late SupabaseClient client;

  /// The attendance rows stored, by session then child.
  late Map<String, Map<String, Map<String, dynamic>>> saved;

  /// The sessions whose absence alerts were asked for.
  late List<String> alerts;

  /// Holds the requests whose path has the first until the second completes.
  (String, Completer<void>)? hold;

  late Set<String> reserved;

  /// «POST» or «DELETE» with the child, as they reach the server.
  late List<String> bookingCalls;
  late bool refuseBooking;

  /// What each child paid.
  late Map<String, num> paid;

  /// The events on the server, the nearest first.
  late List<Map<String, dynamic>> events;

  setUpAll(() async {
    await Hive.openBox<dynamic>('attendance_drafts', bytes: Uint8List(0));
  });

  setUp(() async {
    await Hive.box<dynamic>('attendance_drafts').clear();
    saved = {'s-c1': {}, 's-c2': {}};
    alerts = [];
    hold = null;
    reserved = {};
    bookingCalls = [];
    refuseBooking = false;
    paid = {};
    events = [_event('e', 'وادي النطرون', 'trip', '2035-01-06')];
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        final query = Uri.decodeQueryComponent(request.url.query);
        Object body = <Object>[];
        var status = 200;
        if (hold case (final part, final gate) when path.contains(part)) {
          await gate.future;
        }
        if (path.endsWith('/attendance_sessions')) {
          body = [
            for (final c in ['c1', 'c2'])
              if (query.contains(c))
                {
                  'id': query.contains('year_id=eq.y2') ? 's2-$c' : 's-$c',
                  'year_id': query.contains('year_id=eq.y2') ? 'y2' : 'y',
                  'class_id': c,
                  'session_date': query.contains('year_id=eq.y2')
                      ? '2026-12-05'
                      : '2026-11-28',
                  'is_locked': false,
                },
          ];
        } else if (path.endsWith('/children')) {
          body = [
            for (final (id, name, classId) in _children)
              if (query.contains(classId))
                {
                  'id': id,
                  'class_id': classId,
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
          final keep = request.headers['Prefer']?.contains('ignore') ?? false;
          for (final row in (jsonDecode(request.body) as List<dynamic>)
              .cast<Map<String, dynamic>>()) {
            final rows = saved['${row['session_id']}']!;
            final id = '${row['child_id']}';
            if (keep && rows.containsKey(id)) continue;
            rows[id] = {...?rows[id], ...row};
          }
        } else if (path.endsWith('/rpc/check_absence_alerts')) {
          final sent = jsonDecode(request.body) as Map<String, dynamic>;
          alerts.add('${sent['p_session_id']}');
        } else if (path.endsWith('/events')) {
          body = events;
        } else if (path.endsWith('/v_child_event_balances')) {
          // One event's children, or one child's events.
          body = [
            for (final e in events)
              for (final (id, name, classId) in _children)
                if (query.contains('event_id=eq.${e['id']}') ||
                    query.contains('child_id=eq.$id'))
                  {
                    'event_id': e['id'],
                    'child_id': id,
                    'child_name': name,
                    'class_id': classId,
                    'cost': 10,
                    'total_paid': e['id'] == 'e' ? paid[id] ?? 0 : 0,
                    'remaining': 10 - (e['id'] == 'e' ? paid[id] ?? 0 : 0),
                    'reserved': reserved.contains(_place(e['id'], id)),
                  },
          ];
        } else if (path.endsWith('/event_payments') &&
            request.method == 'POST') {
          final sent = jsonDecode(request.body) as Map<String, dynamic>;
          final id = '${sent['child_id']}';
          paid[id] = (paid[id] ?? 0) + (sent['amount'] as num);
        } else if (path.endsWith('/event_reservations')) {
          if (request.method == 'POST') {
            final sent = jsonDecode(request.body) as Map<String, dynamic>;
            final id = _place(sent['event_id'], '${sent['child_id']}');
            bookingCalls.add('POST $id');
            if (refuseBooking) {
              status = 403;
              body = {'message': 'refused', 'code': '42501'};
            } else {
              reserved.add(id);
            }
          } else if (request.method == 'DELETE') {
            final id = _children
                .map((c) => c.$1)
                .firstWhere((id) => query.contains('child_id=eq.$id'));
            bookingCalls.add('DELETE $id');
            reserved.remove(id);
            body = [
              {'child_id': id},
            ];
          }
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(body)),
          status,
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
    ConnectivityService.instance.markOnline();
    Db.testClient = null;
    await client.dispose();
  });

  Future<void> pump(
    WidgetTester tester, {
    AppRole role = AppRole.servant,
    Size size = const Size(390, 2400),
    _Session? session,
    ValueNotifier<bool>? inFront,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: session ?? _Session(role: role),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        // Like a tab of the home: hidden, it stays alive.
        home: ValueListenableBuilder<bool>(
          valueListenable: inFront ?? ValueNotifier(true),
          builder: (context, on, screen) =>
              TickerMode(enabled: on, child: screen!),
          // No page under it: what it says must show on the screen itself.
          child: AttendanceScreen(
            showAppBar: true,
            initialDate: DateTime(2026, 11, 28),
          ),
        ),
      ),
    ));
    await _settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() => client.removeAllChannels());
    await tester.pump(const Duration(seconds: 60));
  }

  Finder onCard(String name, String label) => find.descendant(
        of: find.ancestor(
          of: find.text(name),
          matching: find.byType(AttendanceEntryCard),
        ),
        matching: find.text(label),
      );

  final save = find.byKey(const ValueKey('saveAttendance'));

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await _settle(tester);
  }

  SaveLabel label(WidgetTester tester) =>
      tester.widget<AttendanceDock>(find.byType(AttendanceDock)).save;

  Map<AttendancePresence, int> counts(WidgetTester tester) => tester
      .widget<AttendancePresenceBar>(find.byType(AttendancePresenceBar))
      .counts;

  void addsUp(WidgetTester tester) {
    final c = counts(tester);
    expect(
      c[AttendancePresence.attended]! +
          c[AttendancePresence.absent]! +
          c[AttendancePresence.unmarked]!,
      c[AttendancePresence.all],
    );
  }

  group('one class', () {
    testWidgets('the button says what it writes, then that it is written',
        (tester) async {
      await pump(tester);
      expect(label(tester).title, AppStrings.markWhoCame);
      addsUp(tester);

      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      expect(label(tester).title, AppStrings.saveCounts(1, 1));
      expect(label(tester).detail, AppStrings.saveRestAbsent);
      expect(saved['s-c1'], isEmpty);
      addsUp(tester);

      await tap(tester, save);
      expect(saved['s-c1']!.keys, unorderedEquals(['k1', 'k2']));
      expect(saved['s-c1']!['k1'], containsPair('sunday_school', true));
      expect(label(tester).saved, isTrue);
      expect(label(tester).detail, AppStrings.countsLine(1, 1));
      expect(onCard(_bola, AppStrings.notAttendedChip), findsOneWidget);
      addsUp(tester);
      await close(tester);
    });

    for (final (moment, path) in [
      ('before the save is sent', 'badge'),
      ('until the saved marks are read back', '/v_session_scores'),
    ]) {
      testWidgets('nothing can be marked $moment', (tester) async {
        await pump(tester);
        await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
        final gate = Completer<void>();
        hold = (path, gate);
        await tap(tester, save);

        bool ticked(String name) => tester
            .widgetList<AttendanceEntryCard>(find.byType(AttendanceEntryCard))
            .singleWhere((c) => c.entry.child.fullName == name)
            .entry
            .sundaySchool;

        await tap(tester, onCard(_bola, AppStrings.sundaySchoolShort));
        expect(ticked(_bola), isFalse, reason: 'it would be lost');
        expect(find.text(AppStrings.waitForSave), findsOneWidget);

        gate.complete();
        await _settle(tester);
        await _settle(tester);
        expect(ticked(_mina), isTrue);
        expect(
            saved['s-c1']!['k2'], isNot(containsPair('sunday_school', true)));

        // Saved: marking works again.
        await tap(tester, onCard(_bola, AppStrings.sundaySchoolShort));
        expect(ticked(_bola), isTrue);
        await close(tester);
      });
    }

    testWidgets('a new year is followed without a restart', (tester) async {
      final session = _Session();
      saved['s2-c1'] = {};
      await pump(tester, session: session);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      session.change(year: 'y2');
      await _settle(tester);

      await tap(tester, onCard(_bola, AppStrings.sundaySchoolShort));
      await tap(tester, save);
      expect(saved['s-c1'], isEmpty, reason: 'the closed year');
      expect(saved['s2-c1']!['k2'], containsPair('sunday_school', true));
      // The mark left in the old year is still on the phone.
      expect(Hive.box<dynamic>('attendance_drafts').containsKey('session:s-c1'),
          isTrue);
      await close(tester);
    });

    testWidgets('a class taken away goes, and unsaved marks stay',
        (tester) async {
      final session = _Session(role: AppRole.admin);
      await pump(tester, role: AppRole.admin, session: session);
      expect(find.text(_mark), findsOneWidget);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      session.change(classes: ['c1']);
      await _settle(tester);

      expect(find.text(_mark), findsNothing);
      expect(label(tester).title, AppStrings.saveCounts(1, 1));

      session.change(classes: ['c1', 'c2']);
      await _settle(tester);
      expect(find.text(_mark), findsOneWidget);
      await close(tester);
    });

    testWidgets('«محدش حضر» writes everyone absent, only once confirmed',
        (tester) async {
      await pump(tester);
      final actions = find.byKey(const ValueKey('attendanceActions'));
      final nobody = find.byKey(const ValueKey('nobodyCame'));

      await tap(tester, actions);
      await tap(tester, nobody);
      await tap(tester, find.text(AppStrings.cancel));
      expect(saved['s-c1'], isEmpty);

      await tap(tester, actions);
      await tap(tester, nobody);
      await tap(tester, find.text(AppStrings.saveAsAbsent));
      expect(saved['s-c1']!.keys, unorderedEquals(['k1', 'k2']));
      expect(counts(tester)[AttendancePresence.absent], 2);

      // Saved: no longer on offer.
      await tap(tester, actions);
      expect(nobody, findsNothing);
      await close(tester);
    });

    testWidgets('«محدش حضر» is not on offer once somebody is marked',
        (tester) async {
      await pump(tester);
      await tap(tester, onCard(_mina, AppStrings.massShort));
      await tap(tester, find.byKey(const ValueKey('attendanceActions')));
      expect(find.byKey(const ValueKey('nobodyCame')), findsNothing);
      await close(tester);
    });

    testWidgets('saved offline: the rest read «غياب», not «لسه»',
        (tester) async {
      await pump(tester);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      ConnectivityService.instance.markOffline();
      await tap(tester, save);

      expect(counts(tester), {
        AttendancePresence.all: 2,
        AttendancePresence.attended: 1,
        AttendancePresence.absent: 1,
        AttendancePresence.unmarked: 0,
      });
      expect(label(tester).saved, isTrue);
      await close(tester);
    });

    testWidgets('a swipe marks مدارس الأحد only, and back takes only it off',
        (tester) async {
      await pump(tester);
      AttendanceEntry mina() => tester
          .widget<AttendanceEntryCard>(find.ancestor(
            of: find.text(_mina),
            matching: find.byType(AttendanceEntryCard),
          ))
          .entry;
      await tap(tester, onCard(_mina, AppStrings.massShort));

      await tester.drag(find.text(_mina), const Offset(-250, 0));
      await _settle(tester);
      expect([mina().sundaySchool, mina().vespers, mina().mass],
          [true, false, true]);

      await tester.drag(find.text(_mina), const Offset(250, 0));
      await _settle(tester);
      expect([mina().sundaySchool, mina().mass], [false, true]);
      await close(tester);
    });

    testWidgets('the swipe tip shows after three ticks, once per phone',
        (tester) async {
      await pump(tester);
      final tick = onCard(_mina, AppStrings.sundaySchoolShort);
      // On, off, on, off: two ticks.
      for (var i = 0; i < 4; i++) {
        await tester.tap(tick);
        await tester.pump();
      }
      expect(find.text(AppStrings.swipeTip), findsNothing);
      await tap(tester, tick);
      expect(find.text(AppStrings.swipeTip), findsOneWidget);
      expect(Hive.box<dynamic>('attendance_drafts').get('pref:swipeTip'), true);
      await close(tester);
    });
  });

  group('every class on screen', () {
    testWidgets('only the class with a mark is written', (tester) async {
      await pump(tester, role: AppRole.admin);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      expect(label(tester).title, AppStrings.saveCounts(1, 1));
      expect(label(tester).detail, AppStrings.saveOnly('فصل c1'));

      await tap(tester, save);
      expect(find.text(AppStrings.confirmSaveTitle('فصل c1')), findsOneWidget);
      expect(find.text(AppStrings.classesNotSaved), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('confirmSave')));

      expect(saved['s-c1'], hasLength(2));
      expect(saved['s-c2'], isEmpty, reason: 'nobody touched that class');
      expect(alerts, ['s-c1']);
      expect(counts(tester), {
        AttendancePresence.all: 3,
        AttendancePresence.attended: 1,
        AttendancePresence.absent: 1,
        AttendancePresence.unmarked: 1,
      });
      await close(tester);
    });

    testWidgets('going back from the list of classes writes nothing',
        (tester) async {
      await pump(tester, role: AppRole.admin);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      await tap(tester, save);
      await tap(tester, find.text(AppStrings.cancel));

      expect(saved.values.every((rows) => rows.isEmpty), isTrue);
      expect(label(tester).title, AppStrings.saveCounts(1, 1));
      await close(tester);
    });

    testWidgets('both classes marked: both are written', (tester) async {
      await pump(tester, role: AppRole.admin);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      await tap(tester, onCard(_mark, AppStrings.massShort));
      await tap(tester, save);
      expect(find.text(AppStrings.classesNotSaved), findsNothing);
      await tap(tester, find.byKey(const ValueKey('confirmSave')));
      expect(saved['s-c1'], hasLength(2));
      expect(saved['s-c2'], hasLength(1));
      await close(tester);
    });
  });

  group('booking while taking attendance', () {
    final book = AppStrings.bookKind('رحلة');

    testWidgets('«حجز» asks first, and leaving the window books nothing',
        (tester) async {
      await pump(tester);
      await tap(tester, onCard(_bola, book));
      expect(find.text(AppStrings.addPayment), findsOneWidget);
      expect(find.text(AppStrings.reserveWithoutPay), findsOneWidget);
      expect(bookingCalls, isEmpty);

      await tester.tapAt(const Offset(10, 10));
      await _settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(bookingCalls, isEmpty);
      expect(onCard(_bola, book), findsOneWidget);
      await close(tester);
    });

    for (final kind in EventKind.values) {
      testWidgets('«حجز ${kind.label}» opens the same window', (tester) async {
        events = [_event('e', 'أي اسم', kind.code, '2035-01-06')];
        await pump(tester);
        await tap(tester, onCard(_bola, AppStrings.bookKind(kind.label)));
        expect(find.text(AppStrings.addPayment), findsOneWidget);
        await tap(tester, find.text(AppStrings.reserveWithoutPay));
        expect(bookingCalls, ['POST k2']);
        expect(onCard(_bola, AppStrings.bookedShort), findsOneWidget);

        // Cancelling names the same type.
        await tap(tester, onCard(_bola, AppStrings.bookedShort));
        await tap(tester, find.text(AppStrings.cancelReservation));
        expect(
            find.textContaining('في ${kind.theLabel} هيتلغى'), findsOneWidget);
        await close(tester);
      });
    }

    testWidgets('booked without paying: back to the list, marks untouched',
        (tester) async {
      await pump(tester);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      await tap(tester, onCard(_bola, book));
      await tap(tester, find.text(AppStrings.reserveWithoutPay));

      expect(bookingCalls, ['POST k2']);
      expect(find.byType(BottomSheet), findsNothing);
      expect(onCard(_bola, AppStrings.bookedShort), findsOneWidget);
      expect(find.text(AppStrings.bookedOf(1, 2)), findsOneWidget);
      expect(saved['s-c1'], isEmpty);
      expect(label(tester).title, AppStrings.saveCounts(1, 1),
          reason: 'the marks are still waiting for the save');
      await close(tester);
    });

    testWidgets('paying some books the place too', (tester) async {
      await tester.runAsync(() => client.auth.setInitialSession(_signedIn()));
      await pump(tester);
      await tap(tester, onCard(_bola, book));
      await tap(tester, find.text(AppStrings.addPayment));
      await tester.enterText(find.byType(TextFormField).first, '4');
      await tap(tester, find.text(AppStrings.save));

      expect(paid, {'k2': 4});
      expect(bookingCalls, isEmpty, reason: 'the payment is the booking');
      expect(find.byType(BottomSheet), findsNothing);
      expect(onCard(_bola, AppStrings.bookedPartShort), findsOneWidget);
      expect(find.text(AppStrings.bookedOf(1, 2)), findsOneWidget);

      // The rest, from the same button: now it is paid.
      await tap(tester, onCard(_bola, AppStrings.bookedPartShort));
      await tap(tester, find.text(AppStrings.addPayment));
      await tester.enterText(find.byType(TextFormField).first, '6');
      await tap(tester, find.text(AppStrings.save));
      await tester.tapAt(const Offset(10, 10));
      await _settle(tester);
      expect(onCard(_bola, AppStrings.bookedPaidShort), findsOneWidget);
      await close(tester);
    });

    final conference = _event('m', 'مؤتمر الشتا', 'conference', '2035-01-02');

    testWidgets('a nearer event added on another tab shows on coming back',
        (tester) async {
      final inFront = ValueNotifier(true);
      await pump(tester, inFront: inFront);
      await tap(tester, onCard(_mina, AppStrings.sundaySchoolShort));
      expect(onCard(_mina, book), findsOneWidget);

      inFront.value = false;
      await _settle(tester);
      events = [conference, ...events];
      inFront.value = true;
      await _settle(tester);

      expect(find.textContaining('مؤتمر الشتا'), findsOneWidget);
      expect(onCard(_mina, AppStrings.bookAny), findsOneWidget);
      expect(label(tester).title, AppStrings.saveCounts(1, 1),
          reason: 'the unsaved marks stay');
      await close(tester);
    });

    testWidgets('the refresh button reads the events again', (tester) async {
      final session = _Session();
      await pump(tester, session: session);
      events = [conference, ...events];
      session.markChanged();
      await _settle(tester);
      expect(find.textContaining('مؤتمر الشتا'), findsOneWidget);
      expect(onCard(_mina, AppStrings.bookAny), findsOneWidget);

      events = [];
      session.markChanged();
      await _settle(tester);
      expect(onCard(_mina, AppStrings.bookAny), findsNothing,
          reason: 'cancelled events leave no button');
      await close(tester);
    });

    testWidgets('the event the servant picked stays', (tester) async {
      events = [conference, ...events];
      final session = _Session();
      await pump(tester, session: session);
      await tap(tester, find.textContaining('مؤتمر الشتا'));
      await tap(tester, find.text('وادي النطرون'));
      expect(find.textContaining('وادي النطرون'), findsOneWidget);
      session.markChanged();
      await _settle(tester);
      expect(find.textContaining('وادي النطرون'), findsOneWidget);
      expect(find.textContaining('مؤتمر الشتا'), findsNothing);
      await close(tester);
    });

    testWidgets('several events: asks which, and the one shown stays',
        (tester) async {
      events = [
        ...events,
        _event('m', 'مؤتمر الشتا', 'conference', '2035-02-02')
      ];
      reserved = {'k2'};
      await pump(tester);

      // Booked in the trip already: the list says so, and offers the other.
      await tap(tester, onCard(_bola, AppStrings.bookedShort));
      expect(find.text(AppStrings.bookWhich), findsOneWidget);
      expect(find.text(AppStrings.addPayment), findsNothing);
      Finder row(String id, String text) => find.descendant(
            of: find.byKey(ValueKey('book-$id')),
            matching: find.text(text),
          );
      expect(row('e', AppStrings.bookedNoPay), findsOneWidget);
      expect(row('m', AppStrings.tripNotBooked), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('book-m')));
      await tap(tester, find.text(AppStrings.reserveWithoutPay));
      expect(bookingCalls, ['POST m/k2']);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text(AppStrings.reservedIn('مؤتمر الشتا')), findsOneWidget);

      // The screen still books the trip.
      expect(find.textContaining('وادي النطرون'), findsOneWidget);
      expect(onCard(_mina, AppStrings.bookAny), findsOneWidget,
          reason: 'no type: it asks which');
      expect(onCard(_bola, AppStrings.bookedShort), findsOneWidget);
      await close(tester);
    });

    testWidgets('several events: closing the list books nothing',
        (tester) async {
      events = [
        ...events,
        _event('m', 'مؤتمر الشتا', 'conference', '2035-02-02')
      ];
      await pump(tester, size: const Size(320, 700));
      await tap(tester, onCard(_mina, AppStrings.bookAny));
      expect(tester.takeException(), isNull, reason: 'fits a small phone');
      await tester.tapAt(const Offset(10, 10));
      await _settle(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(bookingCalls, isEmpty);
      await close(tester);
    });

    testWidgets('a double tap opens one window', (tester) async {
      await pump(tester);
      await tester.tap(onCard(_bola, book));
      await tester.tap(onCard(_bola, book));
      await _settle(tester);
      expect(find.text(AppStrings.reserveWithoutPay), findsOneWidget);
      await close(tester);
    });

    testWidgets('refused: back to the list, which says so', (tester) async {
      refuseBooking = true;
      await pump(tester);
      await tap(tester, onCard(_bola, book));
      await tap(tester, find.text(AppStrings.reserveWithoutPay));
      expect(bookingCalls, ['POST k2']);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        find.descendant(
          of: find.byType(AttendanceScreen),
          matching: find.byType(SnackBar),
        ),
        findsOneWidget,
      );
      expect(onCard(_bola, book), findsOneWidget);
      await close(tester);
    });

    testWidgets('already booked: a tap opens the payment sheet',
        (tester) async {
      reserved = {'k2'};
      await pump(tester);
      await tap(tester, onCard(_bola, AppStrings.bookedShort));
      expect(bookingCalls, isEmpty);
      expect(find.byType(BottomSheet), findsOneWidget);
      await close(tester);
    });
  });

  testWidgets('fits a narrow phone with every column', (tester) async {
    await pump(tester, size: const Size(320, 2400));
    expect(tester.takeException(), isNull);
    await tap(tester, find.byKey(const ValueKey('compactToggle')));
    expect(find.byType(AttendanceEntryRow), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await close(tester);
  });
}

/// A sign-in good for an hour: a payment records who took it.
String _signedIn() {
  final exp =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000;
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return jsonEncode({
    'access_token':
        '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'exp': exp})}.c2ln',
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'r',
    'user': {
      'id': 'u1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
    },
  });
}

/// A child's place: «k2» in the event «e», «m/k2» in another.
String _place(Object? event, String child) =>
    event == 'e' ? child : '$event/$child';

Map<String, dynamic> _event(
        String id, String title, String kind, String date) =>
    {
      'id': id,
      'title': title,
      'kind': kind,
      'event_date': date,
      'cost': 10,
      'created_by': 'a',
      'created_at': '2026-11-01',
    };

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
