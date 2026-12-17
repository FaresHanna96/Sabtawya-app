// «استلم الهدية» on the children's birthdays.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/attendance.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/children/birthday_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

class _Session extends PermissionSession {
  _Session({super.role, super.permissions});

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

Map<String, dynamic> _child(String id, String name, String classId,
        {String gender = 'boy'}) =>
    {
      'id': id,
      'class_id': classId,
      'full_name': name,
      'gender': gender,
      'is_active': true,
      'mobile': '01200000000',
      // The first of the month: past on most days, never a missing date.
      'birth_date':
          '2016-${DateTime.now().month.toString().padLeft(2, '0')}-01',
    };

void main() {
  late SupabaseClient client;
  late List<http.Request> writes;
  late int readStatus;
  late int writeStatus;

  final gotIt = AppStrings.giftReceived(false);
  const notYet = AppStrings.giftMark;

  setUp(() {
    writes = [];
    readStatus = 200;
    writeStatus = 201;
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object body = <Object>[];
        var status = 200;
        if (path.endsWith('/children')) {
          body = [
            _child('k1', 'مينا عادل', 'c1'),
            _child('k2', 'مارك سامي', 'c1'),
            _child('k3', 'مريم هاني', 'c2', gender: 'girl'),
          ];
        } else if (path.endsWith('/child_birthday_gifts')) {
          if (request.method == 'GET') {
            status = readStatus;
            body = [
              {
                'child_id': 'k2',
                'year_id': 'y',
                'given_at': '2026-12-05T10:00:00Z',
                'giver': {'full_name': 'بيتر'},
              }
            ];
          } else {
            writes.add(request);
            status = writeStatus;
          }
        }
        return http.Response.bytes(
          utf8.encode(jsonEncode(status < 400 ? body : {'message': 'no'})),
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
    Db.testClient = null;
    await client.dispose();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(WidgetTester tester,
      {AppRole role = AppRole.servant,
      bool all = false,
      Set<ServantPermission> permissions = const {
        ServantPermission.viewAllClasses,
      },
      Size size = const Size(360, 1600)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
      create: (_) => _Session(role: role, permissions: permissions),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: BirthdayScreen(allClasses: all),
      ),
    ));
    await settle(tester);
  }

  Finder chip(String label, int count) =>
      find.text('$label $count', findRichText: true);

  testWidgets('the filter shows who is left, and who received it',
      (tester) async {
    await open(tester);
    expect(chip(AppStrings.all, 2), findsOneWidget);
    await tester.tap(chip(AppStrings.giftFilterNotYet, 1));
    await settle(tester);
    expect(find.text('مينا عادل'), findsOneWidget);
    expect(find.text('مارك سامي'), findsNothing);

    // Marked: it leaves «لسه», says so, and the filter stays in reach.
    await tester.tap(find.text(notYet));
    await settle(tester);
    expect(find.text('مينا عادل'), findsNothing);
    expect(find.text(AppStrings.giftSaved('مينا عادل', false)), findsOneWidget);
    expect(find.text(AppStrings.giftNoneLeft), findsOneWidget);

    await tester.tap(chip(AppStrings.giftFilterReceived, 2));
    await settle(tester);
    expect(find.text('مينا عادل'), findsOneWidget);
    expect(find.text('مارك سامي'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('says who received it, with a count', (tester) async {
    await open(tester);
    expect(find.text(gotIt), findsOneWidget);
    expect(find.text(notYet), findsOneWidget);
    expect(chip(AppStrings.giftFilterReceived, 1), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap marks it at once', (tester) async {
    await open(tester);
    await tester.tap(find.text(notYet));
    await settle(tester);
    expect(find.text(gotIt), findsNWidgets(2));
    expect(chip(AppStrings.giftFilterReceived, 2), findsOneWidget);
    final sent = writes.single;
    expect(sent.method, 'POST');
    expect(sent.url.queryParameters['on_conflict'], 'child_id,year_id');
    expect(jsonDecode(sent.body), {'child_id': 'k1', 'year_id': 'y'});
  });

  testWidgets('a mark that was not saved is put back', (tester) async {
    writeStatus = 403;
    await open(tester);
    await tester.tap(find.text(notYet));
    await settle(tester);
    expect(chip(AppStrings.giftFilterReceived, 1), findsOneWidget);
    expect(find.text(notYet), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('taking a mark back asks first and says who made it',
      (tester) async {
    await open(tester);
    await tester.tap(find.text(gotIt));
    await settle(tester);
    expect(find.text(AppStrings.giftUndoTitle(false)), findsOneWidget);
    expect(find.textContaining('من بيتر'), findsOneWidget);
    await tester.tap(find.text(AppStrings.cancel));
    await settle(tester);
    expect(writes, isEmpty);

    await tester.tap(find.text(gotIt));
    await settle(tester);
    await tester.tap(find.text(AppStrings.giftUndoConfirm(false)));
    await settle(tester);
    expect(writes.single.method, 'DELETE');
    expect(writes.single.url.queryParameters['child_id'], 'eq.k2');
    expect(writes.single.url.queryParameters['year_id'], 'eq.y');
    expect(find.text(notYet), findsNWidgets(2));
  });

  testWidgets('another class is read only', (tester) async {
    await open(tester, all: true);
    final girl = find.text(AppStrings.giftNotReceived(true));
    expect(girl, findsOneWidget);
    await tester.tap(girl, warnIfMissed: false);
    await tester.pump();
    expect(writes, isEmpty);
  });

  testWidgets('a trip leader, who reads every child, marks only their class',
      (tester) async {
    await open(tester, permissions: const {});
    VoidCallback? tapOf(String label) => tester
        .widget<InkWell>(find
            .ancestor(of: find.text(label), matching: find.byType(InkWell))
            .first)
        .onTap;
    // Another class's: the tap is the row's, which opens the child.
    expect(tapOf(AppStrings.giftNotReceived(true)), isNull);
    expect(tapOf(notYet), isNotNull);
    await tester.tap(find.text(notYet));
    await settle(tester);
    expect(writes, hasLength(1));
  });

  testWidgets('«أعياد ميلاد كل الفصول» marks another class', (tester) async {
    await open(tester, all: true, permissions: {
      ServantPermission.viewAllClasses,
      ServantPermission.birthdaysAll,
    });
    // Her class comes last.
    await tester.tap(find.text(notYet).last);
    await settle(tester);
    expect(jsonDecode(writes.single.body), {'child_id': 'k3', 'year_id': 'y'});
    expect(find.text(AppStrings.giftReceived(true)), findsOneWidget);
  });

  testWidgets('a general servant marks any class', (tester) async {
    await open(tester, role: AppRole.generalServant);
    // Her class comes last.
    await tester.tap(find.text(notYet).last);
    await settle(tester);
    expect(jsonDecode(writes.single.body), {'child_id': 'k3', 'year_id': 'y'});
  });

  test('the switch brings «كل الفصول», and goes with it', () {
    final on = togglePermission({}, ServantPermission.birthdaysAll, true);
    expect(on, {
      ServantPermission.viewAllClasses,
      ServantPermission.birthdaysAll,
    });
    expect(
        togglePermission(on, ServantPermission.viewAllClasses, false), isEmpty);
  });

  testWidgets('marks that cannot be read do not hide the birthdays',
      (tester) async {
    readStatus = 500;
    await open(tester);
    expect(find.text('مينا عادل'), findsOneWidget);
    expect(find.text(notYet), findsNothing);
  });

  testWidgets('servants have no gift mark', (tester) async {
    await open(tester);
    await tester.tap(find.text(AppStrings.servantBirthdaysShort));
    await settle(tester);
    expect(find.text(gotIt), findsNothing);
    expect(find.text(notYet), findsNothing);
    expect(
        find.textContaining(AppStrings.giftFilterReceived, findRichText: true),
        findsNothing);
  });
}
