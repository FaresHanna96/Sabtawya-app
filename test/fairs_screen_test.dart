// «معارض الطايو»: the list of a year's معارض, open first, and the form that
// makes or edits one.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/tayio_fair.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/home/more_entries.dart';
import 'package:sabtawya/features/tayio_fairs/fair_form_screen.dart';
import 'package:sabtawya/features/tayio_fairs/fairs_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

final _today = DateTime(2026, 12, 12); // a Saturday

TayioFair _fair(String id, DateTime from, List<DateTime> days) => TayioFair(
    id: id,
    yearId: 'y',
    name: 'معرض $id',
    startsOn: from,
    endsOn: days.first,
    openDays: days);

Widget _app(SessionController session, Widget child) =>
    ChangeNotifierProvider<SessionController>.value(
      value: session,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

void main() {
  final overview = FairsOverview(
    fairs: [
      _fair('old', DateTime(2026, 10, 1),
          [DateTime(2026, 10, 24), DateTime(2026, 10, 31)]),
      _fair('now', DateTime(2026, 11, 1), [DateTime(2026, 12, 12)]),
      _fair('next', DateTime(2026, 12, 13), [DateTime(2026, 12, 26)]),
    ],
    came: const {'now': 4, 'old': 9},
    total: 12,
  );

  testWidgets('open first, then upcoming, then finished', (tester) async {
    await tester.pumpWidget(_app(
      PermissionSession(role: AppRole.admin),
      FairsScreen(load: () async => overview, today: _today),
    ));
    await tester.pumpAndSettle();

    final ys = [
      for (final id in ['now', 'next', 'old'])
        tester.getTopLeft(find.byKey(ValueKey('fair-$id'))).dy,
    ];
    expect(ys[0] < ys[1] && ys[1] < ys[2], isTrue);
    expect(find.text(AppStrings.fairOpenToday), findsOneWidget);
    expect(find.text('السبت، 26 ديسمبر 2026 · باقي 14 يوم'), findsOneWidget);
    // Opened twice: both Saturdays.
    expect(find.text('كان السبت، 24 أكتوبر 2026 والسبت، 31 أكتوبر 2026'),
        findsOneWidget);
    expect(find.text(AppStrings.fairStatusOpen), findsOneWidget);
    expect(find.text(AppStrings.fairCame(4, 12)), findsOneWidget);
    expect(find.text(AppStrings.fairCame(9, 12)), findsOneWidget);
  });

  testWidgets('«معرض جديد» only for those who manage', (tester) async {
    await tester.pumpWidget(_app(
      PermissionSession(permissions: const {}),
      FairsScreen(load: () async => overview, today: _today),
    ));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.fairNew), findsNothing);

    await tester.pumpWidget(_app(
      PermissionSession(permissions: {
        ServantPermission.viewAllClasses,
        ServantPermission.tayioFairs,
      }),
      FairsScreen(load: () async => overview, today: _today),
    ));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.fairNew), findsOneWidget);
  });

  testWidgets('earlier years stay readable, under their name', (tester) async {
    await tester.pumpWidget(_app(
      PermissionSession(role: AppRole.admin),
      FairsScreen(
        load: () async => FairsOverview(
          fairs: overview.fairs,
          came: const {'now': 4, 'old': 9, 'before': 7},
          total: 12,
          past: [
            (
              '2025 - 2026',
              [
                _fair('before', DateTime(2025, 12, 1), [DateTime(2025, 12, 6)])
              ]
            ),
          ],
        ),
        today: _today,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
        find.byKey(const ValueKey('fair-before')), 200);
    expect(find.text('2025 - 2026'), findsOneWidget);
    // Today's number of children says nothing about that year.
    expect(find.text(AppStrings.fairCameOnlyCount(7)), findsOneWidget);
  });

  testWidgets('no معارض: says so', (tester) async {
    await tester.pumpWidget(_app(
      PermissionSession(role: AppRole.admin),
      FairsScreen(
        load: () async => const FairsOverview(fairs: [], came: {}, total: 0),
        today: _today,
      ),
    ));
    // The empty picture keeps moving: pump instead of settling.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AppStrings.fairsEmpty), findsOneWidget);
  });

  group('the form', () {
    late List<http.Request> sent;
    late http.Response Function(http.Request) answer;

    setUp(() {
      sent = [];
      Db.testClient = SupabaseClient(
        'https://example.supabase.co',
        'key',
        httpClient: MockClient((r) async {
          sent.add(r);
          return answer(r);
        }),
      );
    });
    tearDown(() => Db.testClient = null);

    testWidgets('an empty name is refused', (tester) async {
      await tester.pumpWidget(
          _app(PermissionSession(role: AppRole.admin), const FairFormScreen()));
      await tester.tap(find.text(AppStrings.save));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairNameRequired), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('the creator picks its Saturday, and only a Saturday',
        (tester) async {
      answer = (r) => http.Response.bytes(
          utf8.encode(jsonEncode({
            'id': 'new',
            'year_id': 'y',
            'name': 'معرض الصيف',
            'starts_on': '2026-11-21',
            'ends_on': '2026-12-19',
            'open_days': ['2026-12-19'],
          })),
          201,
          request: r,
          headers: {'content-type': 'application/json; charset=utf-8'});
      await tester.pumpWidget(_app(
          PermissionSession(role: AppRole.admin),
          FairFormScreen(
              today: DateTime(2026, 12, 9), after: DateTime(2026, 11, 20))));
      // Next Saturday, counting since the last معرض.
      expect(find.text('السبت، 12 ديسمبر 2026'), findsOneWidget);
      expect(find.text('21 نوفمبر 2026'), findsOneWidget);
      expect(find.text('12 ديسمبر 2026'), findsOneWidget);

      await tester.tap(find.text('السبت، 12 ديسمبر 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('16')); // a Wednesday
      await tester.pumpAndSettle();
      expect(find.byType(CalendarDatePicker), findsOneWidget);
      await tester.tap(find.text('19'));
      await tester.pumpAndSettle();
      expect(find.byType(CalendarDatePicker), findsNothing);
      expect(find.text('السبت، 19 ديسمبر 2026'), findsOneWidget);
      // The period ran to the معرض's day, so it follows it.
      expect(find.text('19 ديسمبر 2026'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).first, 'معرض الصيف');
      await tester.tap(find.text(AppStrings.save));
      await tester.pumpAndSettle();
      final body = jsonDecode(sent.single.body) as Map;
      expect(body['open_days'], ['2026-12-19']);
      expect(body['starts_on'], '2026-11-21');
      expect(body['ends_on'], '2026-12-19');
    });

    testWidgets('after a معرض counting past next Saturday: the one after it',
        (tester) async {
      await tester.pumpWidget(_app(
          PermissionSession(role: AppRole.admin),
          FairFormScreen(
              today: DateTime(2026, 12, 10), after: DateTime(2026, 12, 16))));
      expect(find.text('السبت، 19 ديسمبر 2026'), findsOneWidget);
      expect(find.text('17 ديسمبر 2026'), findsOneWidget);
    });

    testWidgets('editing one opened again keeps the Saturday it was held on',
        (tester) async {
      answer = (r) => http.Response('{}', 400, request: r);
      await tester.pumpWidget(_app(
          PermissionSession(role: AppRole.admin),
          FairFormScreen(
            today: DateTime(2026, 12, 14),
            fair: _fair('a', DateTime(2026, 11, 1),
                [DateTime(2026, 12, 12), DateTime(2026, 12, 19)]),
          )));
      await tester.tap(find.text('السبت، 19 ديسمبر 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('26'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.save));
      await tester.pumpAndSettle();
      final body = jsonDecode(sent.single.body) as Map;
      expect(body['open_days'], ['2026-12-12', '2026-12-26']);
      expect(body['ends_on'], '2026-12-12');
    });

    testWidgets('the server\'s overlap message is shown', (tester) async {
      const overlap =
          'الفترة دي داخلة في «معرض عيد الميلاد» (2026-11-01 ← 2026-12-12)';
      answer = (r) => http.Response.bytes(
            utf8.encode(jsonEncode({'code': 'P0001', 'message': overlap})),
            400,
            request: r,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
      await tester.pumpWidget(
          _app(PermissionSession(role: AppRole.admin), const FairFormScreen()));
      await tester.enterText(find.byType(TextFormField).first, 'معرض الصيف');
      await tester.tap(find.text(AppStrings.save));
      await tester.pumpAndSettle();
      expect(sent.single.url.path, endsWith('/tayio_fairs'));
      expect(find.text(overlap), findsOneWidget);
    });
  });

  group('المزيد', () {
    Set<String> ids(MoreRole role) =>
        {for (final e in MoreCatalog.entriesFor(role)) e.id};

    test('«معارض الطايو» for everyone, «أبطال مدارس الأحد» not for servants',
        () {
      for (final role in MoreRole.values) {
        expect(ids(role), contains('tayioFairs'), reason: '$role');
      }
      expect(ids(MoreRole.admin), contains('reports'));
      expect(ids(MoreRole.generalServant), contains('reports'));
      expect(ids(MoreRole.servant), isNot(contains('reports')));
      final reports = MoreCatalog.all.firstWhere((e) => e.id == 'reports');
      expect(reports.title, AppStrings.sundaySchoolChampions);
      final fairs = MoreCatalog.all.firstWhere((e) => e.id == 'tayioFairs');
      expect(fairs.title, AppStrings.fairsTitle);
      expect(fairs.group, MoreGroup.reports);
      expect(fairs.count, MoreCount.openFair);
      expect(MoreCatalog.all.where((e) => e.title == 'ابطال الطايو'), isEmpty);
    });
  });
}
