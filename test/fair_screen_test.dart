// A معرض's page: who came and who didn't, its spends, and recording one.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/core/widgets/class_tag.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/tayio_fair.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/children/child_profile_screen.dart';
import 'package:sabtawya/features/tayio_fairs/child_uses_sheet.dart';
import 'package:sabtawya/features/tayio_fairs/fair_screen.dart';
import 'package:sabtawya/features/tayio_fairs/record_spend_sheet.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/keyboard.dart';
import 'support/permission_session.dart';

final _today = DateTime(2026, 12, 12); // a Saturday

Map<String, dynamic> _fairRow(
        {List<String> days = const ['2026-12-12'],
        String? closedAt,
        String by = 'other'}) =>
    {
      'id': 'f1',
      'year_id': 'y',
      'name': 'معرض عيد الميلاد',
      'starts_on': '2026-12-01',
      'ends_on': '2026-12-10',
      'open_days': days,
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
    'spent_here': 5,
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
  var dropReply = false;
  String? refuse;

  setUp(() {
    sent = [];
    fair = _fairRow();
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
              if (cls == null || k['class_id'] == cls) k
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
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(s, FairScreen(fairId: 'f1', today: _today)));
    await tester.pumpAndSettle();
  }

  group('the page', () {
    testWidgets('a searched name shows above the keyboard', (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      await expectNameAboveKeyboard(tester,
          box: find.byType(TextField),
          text: 'بيتر',
          name: find.descendant(
              of: find.byType(SliverList), matching: find.text('بيتر')));
    });

    testWidgets('the bar counts and filters; the list is by طايو الفترة',
        (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      // On the card: who came out of all, and what they used.
      expect(find.text(AppStrings.fairCameOf(2, 3)), findsOneWidget);
      // No total of what they used: only who came.
      expect(find.textContaining('استخدموا'), findsNothing);
      // On the bar: a name and its number, all three the same height.
      final heights = <double>{};
      for (final (name, n) in [
        ('الكل', '3'),
        ('حضروا', '2'),
        ('لسه', '1'),
      ]) {
        final box = find.ancestor(
            of: find.text(n), matching: find.widgetWithText(InkWell, name));
        expect(box, findsOneWidget);
        heights.add(tester.getSize(box).height);
      }
      expect(heights, hasLength(1));
      // One way to record: the button beside each child, nothing to read first.
      expect(find.text('🪙 سجّل استخدام طايو'), findsNothing);
      expect(find.textContaining('صرف'), findsNothing);

      double y(String name) => tester.getTopLeft(find.text(name)).dy;
      expect(y('مارك') < y('مينا') && y('مينا') < y('بيتر'), isTrue);

      expect(find.text(AppStrings.fairSpent(30)), findsOneWidget);
      expect(find.text(AppStrings.fairSpent(5)), findsOneWidget);
      expect(find.text(AppStrings.fairRecord), findsOneWidget);

      await tester.tap(find.text(AppStrings.fairBoxNotYet));
      await tester.pumpAndSettle();
      expect(find.text('مينا'), findsNothing);
      expect(find.text('مارك'), findsOneWidget);

      await tester.tap(find.text(AppStrings.fairBoxAll));
      await tester.pumpAndSettle();
      expect(find.text('مينا'), findsOneWidget);
    });

    testWidgets('admin: a class chip on each row, and the class filter',
        (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      expect(find.byType(ClassTag), findsNWidgets(3));
      tester
          .widget<ClassFilterChips>(find.byType(ClassFilterChips))
          .onChanged({'c2'});
      await tester.pumpAndSettle();
      expect(find.text('بيتر'), findsOneWidget);
      expect(find.text('مينا'), findsNothing);
      // One class: the chip would say the same on every row.
      expect(find.byType(ClassTag), findsNothing);
      expect(find.text(AppStrings.fairCameOf(1, 1)), findsOneWidget);
    });

    testWidgets('the search finds a child, and says when there is none',
        (tester) async {
      await open(tester, PermissionSession(role: AppRole.admin));
      await tester.enterText(find.byType(TextField), 'مار');
      await tester.pumpAndSettle();
      expect(find.text('مارك'), findsOneWidget);
      expect(find.text('مينا'), findsNothing);
      await tester.enterText(find.byType(TextField), 'xyz');
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.noResults), findsOneWidget);
    });

    for (final (state, days) in [
      ('open', ['2026-12-12']),
      ('coming', ['2026-12-19']),
      ('finished', ['2026-11-28', '2026-12-05']),
    ]) {
      testWidgets('$state: fits a small phone with large text', (tester) async {
        fair = _fairRow(days: days);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(PermissionSession(role: AppRole.admin),
            FairScreen(fairId: 'f1', today: _today)));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        // The search stays on screen.
        expect(find.byType(TextField).hitTestable(), findsOneWidget);
      });
    }

    testWidgets('finished: «ما حضرش», no recording, reopen for managers',
        (tester) async {
      fair = _fairRow(days: ['2026-12-05']);
      await open(tester, PermissionSession(role: AppRole.admin));
      expect(find.text(AppStrings.fairBoxDidntCome), findsOneWidget);
      expect(find.text(AppStrings.fairDidntCome), findsOneWidget);
      expect(find.text(AppStrings.fairRecord), findsNothing);
      expect(find.text(AppStrings.fairReopen), findsOneWidget);
      expect(find.text(AppStrings.fairCloseNow), findsNothing);
      expect(find.text(AppStrings.fairEdit), findsNothing);
    });

    testWidgets('opened again on a Saturday that is picked', (tester) async {
      fair = _fairRow(days: ['2026-12-05']);
      await open(tester, PermissionSession(role: AppRole.admin));
      await tester.tap(find.text(AppStrings.fairReopen));
      await tester.pumpAndSettle();
      await tester.tap(find.text('17')); // a Thursday: can't be picked
      await tester.pumpAndSettle();
      expect(sent.where((r) => r.method == 'PATCH'), isEmpty);
      await tester.tap(find.text('19'));
      await tester.pumpAndSettle();
      final patch = sent.singleWhere((r) => r.method == 'PATCH');
      expect(jsonDecode(patch.body), {
        'open_days': ['2026-12-05', '2026-12-19'],
      });
    });

    testWidgets('before its Saturday: no recording', (tester) async {
      fair = _fairRow(days: ['2026-12-19']);
      await open(tester, PermissionSession(role: AppRole.admin));
      expect(find.text('باقي 7 أيام'), findsOneWidget);
      expect(find.text('السبت 19 ديسمبر'), findsOneWidget);
      expect(find.text(AppStrings.fairRecord), findsNothing);
      expect(find.text(AppStrings.fairRecordSpend), findsNothing);
      expect(find.text(AppStrings.fairEdit), findsOneWidget);
      // Says when, and again when a name is tapped, with the child's page.
      const when = 'التسجيل هيفتح يوم السبت 19 ديسمبر';
      expect(find.text(when), findsOneWidget);
      await tester.tap(find.text('مارك'));
      await tester.pumpAndSettle();
      expect(find.text(when), findsNWidgets(2));
      expect(find.byType(ChildProfileScreen), findsNothing);
      await tester.tap(find.text(AppStrings.fairChildPage));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(ChildProfileScreen), findsOneWidget);
    });

    testWidgets('open or finished: no note about opening', (tester) async {
      for (final day in ['2026-12-12', '2026-12-05']) {
        fair = _fairRow(days: [day]);
        await tester.pumpWidget(const SizedBox());
        await open(tester, PermissionSession(role: AppRole.admin));
        expect(find.textContaining('التسجيل هيفتح'), findsNothing);
      }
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

    testWidgets('a plain servant: their class only, no filter, no actions',
        (tester) async {
      await open(tester, PermissionSession(permissions: const {}));
      final asked =
          sent.firstWhere((r) => r.url.path.endsWith('/rpc/fair_children'));
      expect((jsonDecode(asked.body) as Map)['p_class'], 'c1');
      expect(find.text('بيتر'), findsNothing);
      expect(find.byType(ClassFilterChips), findsNothing);
      expect(find.byType(ClassTag), findsNothing);
      expect(find.text(AppStrings.fairCloseNow), findsNothing);
    });

    testWidgets(
        '«إلغاء» in a child\'s uses: own entries only, all for managers',
        (tester) async {
      Finder inSheet(String text) => find.descendant(
          of: find.byType(ChildUsesSheet), matching: find.text(text));
      await open(tester, PermissionSession(permissions: const {}));
      // No second list of every use: each child has their own.
      expect(find.textContaining('مين استخدم كام'), findsNothing);
      await tester.tap(find.text(AppStrings.fairEditSpend));
      await tester.pumpAndSettle();
      expect(inSheet(AppStrings.fairUndoSpend), findsOneWidget);
      await tester.tap(inSheet(AppStrings.fairUndoSpend));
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
      await tester.tap(find.text(AppStrings.fairEditSpend).first);
      await tester.pumpAndSettle();
      expect(inSheet(AppStrings.fairUndoSpend), findsNWidgets(2));
    });
  });

  group('a child who came', () {
    testWidgets('has «تعديل», which opens their uses here', (tester) async {
      await open(tester, PermissionSession(permissions: const {}));
      // مينا came (two uses); مارك didn't.
      expect(find.text(AppStrings.fairEditSpend), findsOneWidget);
      expect(find.text(AppStrings.fairRecord), findsOneWidget);
      await tester.tap(find.text(AppStrings.fairEditSpend));
      await tester.pumpAndSettle();
      expect(find.byType(ChildUsesSheet), findsOneWidget);
      expect(find.text('−30'), findsOneWidget);
      expect(find.text('−5'), findsOneWidget);
      // Only their own use can be changed by a plain servant.
      expect(
          find.descendant(
              of: find.byType(ChildUsesSheet),
              matching: find.text(AppStrings.fairEditSpend)),
          findsOneWidget);
      // Changing only: nothing here to add another use.
      expect(find.textContaining('استخدم كمان'), findsNothing);
    });

    testWidgets('a small phone: the first children show under the card',
        (tester) async {
      tester.view.physicalSize = const Size(375 * 2, 667 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(PermissionSession(role: AppRole.admin),
          FairScreen(fairId: 'f1', today: _today)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.getTopLeft(find.text('مارك')).dy, lessThan(667));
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

    testWidgets('the only way to record is an amount: no «حضر بس»',
        (tester) async {
      await openRecord(tester, childId: 'k2');
      expect(find.text(AppStrings.fairConfirmEmpty), findsOneWidget);
      expect(find.textContaining('حضر بس'), findsNothing);
    });
  });
}
