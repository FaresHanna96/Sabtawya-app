// A معرض's page: who came and who didn't, its spends, and recording one.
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
import 'package:sabtawya/features/tayio_fairs/fair_screen.dart';
import 'package:sabtawya/features/tayio_fairs/record_spend_sheet.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

final _today = DateTime(2026, 12, 9);

Map<String, dynamic> _fairRow(
        {String? ends, String? closedAt, String by = 'other'}) =>
    {
      'id': 'f1',
      'year_id': 'y',
      'name': 'معرض عيد الميلاد',
      'starts_on': '2026-12-01',
      'ends_on': ends ?? '2026-12-12',
      'closed_at': closedAt,
      'created_by': by,
    };

final _kids = [
  {
    'child_id': 'k1',
    'child_name': 'مينا',
    'class_id': 'c1',
    'class_name': 'فصل c1',
    'range_earned': 40,
    'available': 60,
    'spent_here': 30,
    'came': true,
  },
  {
    'child_id': 'k2',
    'child_name': 'مارك',
    'class_id': 'c1',
    'class_name': 'فصل c1',
    'range_earned': 50,
    'available': 20,
    'spent_here': 0,
    'came': false,
  },
  {
    'child_id': 'k3',
    'child_name': 'بيتر',
    'class_id': 'c2',
    'class_name': 'فصل c2',
    'range_earned': 10,
    'available': 5,
    'spent_here': 0,
    'came': true,
  },
];

final _spends = [
  {
    'id': 's1',
    'fair_id': 'f1',
    'child_id': 'k1',
    'class_id': 'c1',
    'amount': 30,
    'recorded_by': 'u1',
    'created_at': '2026-12-08T10:00:00Z',
    'child': {'full_name': 'مينا'},
    'recorder': {'full_name': 'خادم'},
    'fair': {'name': 'معرض عيد الميلاد'},
  },
  {
    'id': 's2',
    'fair_id': 'f1',
    'child_id': 'k1',
    'class_id': 'c1',
    'amount': 5,
    'recorded_by': 'other',
    'created_at': '2026-12-07T10:00:00Z',
    'child': {'full_name': 'مينا'},
    'recorder': {'full_name': 'غيره'},
    'fair': {'name': 'معرض عيد الميلاد'},
  },
];

Widget _app(SessionController session, Widget child) =>
    ChangeNotifierProvider<SessionController>.value(
      value: session,
      child: MaterialApp(theme: AppTheme.light(), home: child),
    );

void main() {
  late List<http.Request> sent;
  late Map<String, dynamic> fair;
  var markedBy = 'other';
  var dropReply = false;
  String? refuse;

  setUp(() {
    sent = [];
    fair = _fairRow();
    markedBy = 'other';
    dropReply = false;
    refuse = null;
    Db.testClient = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((r) async {
        sent.add(r);
        final path = r.url.path;
        Object body = <Object>[];
        if (path.endsWith('/tayio_fairs')) {
          body = r.headers['accept']?.contains('vnd.pgrst.object') ?? false
              ? fair
              : [fair];
        } else if (path.endsWith('/rpc/fair_children')) {
          final cls = (jsonDecode(r.body) as Map)['p_class'];
          body = [
            for (final k in _kids)
              if (cls == null || k['class_id'] == cls)
                {...k, 'marked_by': k['child_id'] == 'k3' ? markedBy : null}
          ];
        } else if (path.endsWith('/tayio_spends')) {
          body = _spends;
        } else if (path.endsWith('/rpc/record_fair_spend')) {
          if (dropReply) throw http.ClientException('lost');
          if (refuse != null) {
            return http.Response.bytes(
                utf8.encode(jsonEncode({'code': 'P0001', 'message': refuse})),
                400,
                request: r,
                headers: {'content-type': 'application/json; charset=utf-8'});
          }
          body = 's9';
        } else if (path.contains('/rpc/')) {
          body = '';
        }
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200,
            request: r,
            headers: {'content-type': 'application/json; charset=utf-8'});
      }),
    );
  });
  tearDown(() => Db.testClient = null);

  Future<void> open(WidgetTester tester, SessionController s) async {
    await tester.pumpWidget(_app(s, FairScreen(fairId: 'f1', today: _today)));
    await tester.pumpAndSettle();
  }

  group('the page', () {
    testWidgets('boxes count and filter; the list is by طايو الفترة',
        (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      // Each box: a number over its name, all three the same height.
      final heights = <double>{};
      for (final (name, n) in [
        ('كل المخدومين', '3'),
        ('حضروا المعرض', '2'),
        ('لسه ما حضروش', '1'),
      ]) {
        final box =
            find.ancestor(of: find.text(name), matching: find.byType(InkWell));
        expect(
            find.descendant(of: box, matching: find.text(n)), findsOneWidget);
        heights.add(tester.getSize(box).height);
      }
      expect(heights, hasLength(1));
      expect(find.text('🪙 سجّل صرف طايو'), findsOneWidget);

      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('مارك') < y('مينا') && y('مينا') < y('بيتر'), isTrue);

      expect(find.text(AppStrings.fairSpent(30)), findsOneWidget);
      expect(find.text(AppStrings.fairCameOnly), findsOneWidget);
      expect(find.text(AppStrings.fairRecord), findsOneWidget);

      await tester.tap(find.text(AppStrings.fairBoxNotYet));
      await tester.pumpAndSettle();
      expect(find.text('مينا'), findsNothing);
      expect(find.text('مارك'), findsOneWidget);

      await tester.tap(find.text(AppStrings.fairBoxNotYet));
      await tester.pumpAndSettle();
      expect(find.text('مينا'), findsOneWidget);
    });

    testWidgets('finished: «ما حضرش», no recording, reopen for managers',
        (tester) async {
      fair = _fairRow(ends: '2026-12-05');
      await open(tester, PermissionSession(role: AppRole.admin));
      expect(find.text(AppStrings.fairBoxDidntCome), findsOneWidget);
      expect(find.text(AppStrings.fairDidntCome), findsOneWidget);
      expect(find.text(AppStrings.fairRecord), findsNothing);
      expect(find.text(AppStrings.fairReopen), findsOneWidget);
      expect(find.text(AppStrings.fairCloseNow), findsNothing);
      expect(find.text(AppStrings.fairEdit), findsNothing);
    });

    testWidgets('edit and close sit on the page, for admin or who created it',
        (tester) async {
      Future<void> expectActions(
          SessionController s, String by, Matcher matcher) async {
        fair = _fairRow(by: by);
        await tester.pumpWidget(const SizedBox());
        await open(tester, s);
        expect(find.byType(PopupMenuButton<String>), findsNothing);
        expect(find.text(AppStrings.fairEdit), matcher);
        expect(find.text(AppStrings.fairCloseNow), matcher);
      }

      SessionController general() =>
          PermissionSession(role: AppRole.generalServant);
      await expectActions(
          PermissionSession(role: AppRole.admin), 'other', findsOneWidget);
      await expectActions(general(), 'u1', findsOneWidget);
      await expectActions(general(), 'other', findsNothing);
      // Created it, then lost the permission.
      await expectActions(
          PermissionSession(permissions: const {}), 'u1', findsNothing);
    });

    testWidgets('closing asks first, then saves', (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      await tester.tap(find.text(AppStrings.fairCloseNow));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairCloseConfirm), findsOneWidget);
      expect(sent.where((r) => r.method == 'PATCH'), isEmpty);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      final patch = sent.singleWhere((r) => r.method == 'PATCH');
      expect((jsonDecode(patch.body) as Map)['closed_at'], isNotNull);
    });

    testWidgets('a plain servant: their class only, no chips, no actions',
        (tester) async {
      await open(tester, PermissionSession(permissions: const {}));
      final asked =
          sent.firstWhere((r) => r.url.path.endsWith('/rpc/fair_children'));
      expect((jsonDecode(asked.body) as Map)['p_class'], 'c1');
      expect(find.text('بيتر'), findsNothing);
      expect(find.text(AppStrings.allClasses), findsNothing);
      expect(find.text(AppStrings.fairCloseNow), findsNothing);
    });

    testWidgets('«سجل الصرف»: cancel on own entries only, all for managers',
        (tester) async {
      await open(tester, PermissionSession(permissions: const {}));
      await tester.tap(find.text(AppStrings.fairSpendLog(2)));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.cancel), findsOneWidget);
      await tester.tap(find.text(AppStrings.cancel));
      await tester.pumpAndSettle();
      // Asks first: the طايو goes back to the child.
      expect(find.text(AppStrings.fairCancelSpend), findsOneWidget);
      expect(sent.any((r) => r.url.path.endsWith('/rpc/cancel_fair_spend')),
          isFalse);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      final cancel =
          sent.lastWhere((r) => r.url.path.endsWith('/rpc/cancel_fair_spend'));
      expect(jsonDecode(cancel.body), {'p_spend': 's1'});

      await tester.pumpWidget(const SizedBox());
      await open(tester, PermissionSession(role: AppRole.admin));
      await tester.tap(find.text(AppStrings.fairSpendLog(2)));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.cancel), findsNWidgets(2));
    });
  });

  group('undoing «حضر»', () {
    testWidgets('the marker can, after a question', (tester) async {
      markedBy = 'u1';
      await open(tester,
          PermissionSession(permissions: const {}, served: const {'c2'}));
      await tester.tap(find.text(AppStrings.fairUndo));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairUndoCame('بيتر')), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(AlertDialog), matching: find.byType(FilledButton)));
      await tester.pumpAndSettle();
      final undo =
          sent.lastWhere((r) => r.url.path.endsWith('/rpc/unmark_fair_visit'));
      expect(jsonDecode(undo.body), {'p_fair': 'f1', 'p_child': 'k3'});
    });

    testWidgets('someone else\'s mark: no undo, but a manager has it',
        (tester) async {
      await open(tester,
          PermissionSession(permissions: const {}, served: const {'c2'}));
      expect(find.text(AppStrings.fairUndo), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await open(tester, PermissionSession(role: AppRole.admin));
      expect(find.text(AppStrings.fairUndo), findsOneWidget);
    });
  });

  group('recording', () {
    final openFair = TayioFair.fromMap(_fairRow());

    Future<void> openRecord(WidgetTester tester, {String? childId}) async {
      await tester.pumpWidget(_app(
        PermissionSession(role: AppRole.admin),
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showRecordSpend(context, openFair, childId: childId),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('a row opens over the page, ready at once', (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      final lists = sent.where((r) => r.url.path.endsWith('/fair_children'));
      final before = lists.length;
      await tester.ensureVisible(find.text(AppStrings.fairRecord));
      await tester.tap(find.text(AppStrings.fairRecord));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(FairScreen), findsOneWidget);
      expect(find.text(AppStrings.fairAmountLabel), findsOneWidget);
      expect(lists.length, before);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openRecord(tester, childId: 'k2');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refusal shows inside the sheet', (tester) async {
      refuse = 'معاه 5 بس';
      await openRecord(tester, childId: 'k2');
      await tester.tap(find.text('+10'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.fairConfirm(10)));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(BottomSheet), matching: find.text('معاه 5 بس')),
          findsOneWidget);
    });

    testWidgets('chips add up, «كله» is everything, too much is refused',
        (tester) async {
      await openRecord(tester, childId: 'k1');
      await tester.tap(find.text('+10'));
      await tester.tap(find.text('+10'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairConfirm(20)), findsOneWidget);
      expect(find.text(AppStrings.fairLeft(40)), findsOneWidget);

      await tester.tap(find.text(AppStrings.fairAll));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairConfirm(60)), findsOneWidget);

      await tester.tap(find.text('+5'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairOnlyHas(60)), findsOneWidget);
      final over = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, AppStrings.fairConfirm(65)));
      expect(over.onPressed, isNull);

      await tester.tap(find.text(AppStrings.fairClear));
      await tester.pumpAndSettle();
      final empty = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, AppStrings.fairConfirmEmpty));
      expect(empty.onPressed, isNull);
    });

    testWidgets('confirm sends the amount, then «مخدوم تاني» picks again',
        (tester) async {
      await openRecord(tester, childId: 'k2');
      await tester.tap(find.text('+20'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.fairConfirm(20)));
      await tester.pumpAndSettle();
      final call =
          sent.lastWhere((r) => r.url.path.endsWith('/rpc/record_fair_spend'));
      final body = jsonDecode(call.body) as Map;
      expect(body, containsPair('p_child', 'k2'));
      expect(body, containsPair('p_amount', 20));
      expect(find.text(AppStrings.fairAnotherChild), findsOneWidget);

      await tester.tap(find.text(AppStrings.fairAnotherChild));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairPickChild), findsOneWidget);
    });

    testWidgets('a lost reply: the retry sends the same id', (tester) async {
      dropReply = true;
      await openRecord(tester, childId: 'k2');
      await tester.tap(find.text('+10'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        if (i == 1) dropReply = false;
        await tester.tap(find.text(AppStrings.fairConfirm(10)));
        await tester.pump(const Duration(seconds: 10));
        await tester.pumpAndSettle();
      }
      final ids = {
        for (final r in sent)
          if (r.url.path.endsWith('/rpc/record_fair_spend'))
            (jsonDecode(r.body) as Map)['p_id'],
      };
      expect(ids, hasLength(1));
      expect(ids.single, isNotNull);
      expect(find.text(AppStrings.fairAnotherChild), findsOneWidget);
    });

    testWidgets('a child not in the list: never someone else', (tester) async {
      await openRecord(tester, childId: 'gone');
      expect(find.text(AppStrings.fairChildNotHere), findsOneWidget);
      expect(find.text('مينا'), findsNothing);
      await tester.tap(find.text(AppStrings.fairPickChild));
      await tester.pumpAndSettle();
      expect(find.text('مينا'), findsOneWidget);
    });

    testWidgets('«حضر بس» marks a visit and is hidden once they came',
        (tester) async {
      await openRecord(tester, childId: 'k2');
      await tester.ensureVisible(find.text(AppStrings.fairJustCame));
      await tester.tap(find.text(AppStrings.fairJustCame));
      await tester.pumpAndSettle();
      expect(
          sent.any((r) => r.url.path.endsWith('/rpc/mark_fair_visit')), isTrue);

      await tester.pumpWidget(const SizedBox());
      await openRecord(tester, childId: 'k1');
      expect(find.text(AppStrings.fairJustCame), findsNothing);
    });
  });
}
