// «تعديل» and «إلغاء» on a recorded use: only while its معرض is open, for whoever
// recorded it or a manager; an edited use says «اتعدّل · name».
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
import 'package:sabtawya/data/repositories/tayio_fair_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/children/profile/tayio_wallet_card.dart';
import 'package:sabtawya/features/tayio_fairs/child_uses_sheet.dart';
import 'package:sabtawya/features/tayio_fairs/spend_actions.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

final _today = DateTime(2026, 12, 12);
final _fair = TayioFair(
  id: 'f1',
  yearId: 'y',
  name: 'معرض عيد الميلاد',
  startsOn: DateTime(2026, 12, 1),
  endsOn: DateTime(2026, 12, 10),
  openDays: [DateTime(2026, 12, 12)],
);
final _afterDay = DateTime(2026, 12, 13);

FairSpend _spend({String id = 's1', String by = 'u1', int amount = 30}) =>
    FairSpend(
      id: id,
      fairId: 'f1',
      childId: 'k1',
      classId: 'c1',
      amount: amount,
      recordedBy: by,
      createdAt: DateTime(2026, 12, 12),
      childName: 'مينا',
      recorderName: 'خادم',
      fairName: 'معرض عيد الميلاد',
    );

Widget _app(SessionController s, Widget child) =>
    ChangeNotifierProvider<SessionController>.value(
      value: s,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );

void main() {
  group('who may change a use', () {
    final servant = PermissionSession(permissions: const {});
    final admin = PermissionSession(role: AppRole.admin);

    test('their own, while the معرض is open', () {
      expect(canChangeSpend(servant, _fair, _spend(), _today), isTrue);
    });

    test('not after the معرض\'s day', () {
      expect(canChangeSpend(servant, _fair, _spend(), _afterDay), isFalse);
      expect(canChangeSpend(admin, _fair, _spend(), _afterDay), isFalse);
    });

    test('someone else\'s only for a manager', () {
      expect(canChangeSpend(servant, _fair, _spend(by: 'u2'), _today), isFalse);
      expect(canChangeSpend(admin, _fair, _spend(by: 'u2'), _today), isTrue);
    });

    test('not a use of another معرض, nor with none open', () {
      final other = TayioFair(
        id: 'f2',
        yearId: 'y',
        name: 'تاني',
        startsOn: DateTime(2026, 11, 1),
        endsOn: DateTime(2026, 11, 10),
        openDays: [DateTime(2026, 12, 12)],
      );
      expect(canChangeSpend(admin, other, _spend(), _today), isFalse);
      expect(canChangeSpend(admin, null, _spend(), _today), isFalse);
    });
  });

  group('model', () {
    test('reads who changed it and when', () {
      final s = FairSpend.fromMap({
        'id': 's1',
        'fair_id': 'f1',
        'child_id': 'k1',
        'class_id': 'c1',
        'amount': 12,
        'recorded_by': 'u1',
        'created_at': '2026-12-12T08:00:00Z',
        'edited_at': '2026-12-12T09:00:00Z',
        'editor': {'full_name': 'أمين'},
      });
      expect(s.edited, isTrue);
      expect(s.editorName, 'أمين');
      expect(spendLine(s, 'اليوم'), 'اليوم · ${AppStrings.fairEdited('أمين')}');
    });

    test('never changed: no «اتعدّل»', () {
      final s = FairSpend.fromMap({
        'id': 's1',
        'amount': 12,
        'created_at': '2026-12-12T08:00:00Z',
        'recorder': {'full_name': 'خادم'},
      });
      expect(s.edited, isFalse);
      expect(spendLine(s, 'اليوم'), 'خادم · اليوم');
    });

    test('editedTo keeps the rest', () {
      final e = _spend().editedTo(10, editor: 'خادم');
      expect(e.amount, 10);
      expect(e.id, 's1');
      expect(e.recordedBy, 'u1');
      expect(e.edited, isTrue);
    });
  });

  group('repository', () {
    late List<http.Request> sent;
    setUp(() {
      sent = [];
      Db.testClient = SupabaseClient(
        'https://example.supabase.co',
        'key',
        httpClient: MockClient((r) async {
          sent.add(r);
          return http.Response(
              jsonEncode(r.url.path.contains('rpc') ? null : []), 200,
              request: r, headers: {'content-type': 'application/json'});
        }),
      );
    });
    tearDown(() => Db.testClient = null);

    test('updateSpend sends the use and its new amount', () async {
      await const TayioFairRepository().updateSpend('s1', 7);
      expect(sent.single.url.path, endsWith('/rpc/update_fair_spend'));
      expect(jsonDecode(sent.single.body), {'p_spend': 's1', 'p_amount': 7});
    });

    test('the uses come with who changed them', () async {
      await const TayioFairRepository().spends('f1');
      await const TayioFairRepository().childSpends('k1', yearId: 'y');
      for (final r in sent) {
        expect(r.url.queryParameters['select'], contains('editor(full_name)'));
        expect(r.url.queryParameters['select'],
            contains('recorder:profiles(full_name)'));
      }
    });
  });

  group('a child\'s uses at the معرض', () {
    const child = FairChild(
      childId: 'k1',
      childName: 'مينا',
      classId: 'c1',
      className: 'فصل c1',
      rangeEarned: 50,
      available: 20,
      spentHere: 30,
    );
    Future<void> pump(
        WidgetTester tester, SessionController s, List<FairSpend> spends,
        {DateTime? today}) async {
      await tester.pumpWidget(_app(
        s,
        ChildUsesSheet(
          fair: _fair,
          child: child,
          spends: spends,
          today: today ?? _today,
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('own use while open: «تعديل» and «إلغاء»', (tester) async {
      await pump(tester, PermissionSession(permissions: const {}), [_spend()]);
      expect(find.text(AppStrings.fairEditSpend), findsOneWidget);
      expect(find.text(AppStrings.fairUndoSpend), findsOneWidget);
    });

    testWidgets('after the day: nothing to change', (tester) async {
      await pump(tester, PermissionSession(role: AppRole.admin), [_spend()],
          today: _afterDay);
      expect(find.text(AppStrings.fairEditSpend), findsNothing);
      expect(find.text(AppStrings.fairUndoSpend), findsNothing);
    });

    testWidgets('someone else\'s use, for a servant: nothing', (tester) async {
      await pump(
          tester, PermissionSession(permissions: const {}), [_spend(by: 'u2')]);
      expect(find.text(AppStrings.fairEditSpend), findsNothing);
    });

    testWidgets('the edit dialog: was, most it can be, too much refused',
        (tester) async {
      await pump(tester, PermissionSession(permissions: const {}), [_spend()]);
      await tester.tap(find.text(AppStrings.fairEditSpend));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairEditSpendTitle('مينا')), findsOneWidget);
      // معاه 20 + this use's 30.
      expect(
          find.text(
              '${AppStrings.fairEditWas(30)} · ${AppStrings.fairEditMax(50)}'),
          findsOneWidget);
      await tester.enterText(find.byType(TextField), '51');
      await tester.pump();
      expect(find.text(AppStrings.fairOnlyHas(50)), findsOneWidget);
      final save = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, AppStrings.save));
      expect(save.onPressed, isNull);
      await tester.tap(find.text(AppStrings.fairBack));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairEditSpendTitle('مينا')), findsNothing);
    });
  });

  group('wallet card', () {
    testWidgets('a use at the open معرض can be changed there', (tester) async {
      await tester.pumpWidget(_app(
        PermissionSession(permissions: const {}),
        TayioWalletCard(
          childId: 'k1',
          classId: 'c1',
          today: _today,
          load: () async => (
            const Wallet(earned: 90, spent: 30, available: 60),
            [_spend()],
            _fair,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.fairEditSpend), findsOneWidget);
      expect(find.text(AppStrings.fairUndoSpend), findsOneWidget);
    });

    testWidgets('no open معرض: the uses are only listed', (tester) async {
      await tester.pumpWidget(_app(
        PermissionSession(role: AppRole.admin),
        TayioWalletCard(
          childId: 'k1',
          classId: 'c1',
          today: _today,
          load: () async => (
            const Wallet(earned: 90, spent: 30, available: 60),
            [_spend()],
            null,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('−30'), findsOneWidget);
      expect(find.text(AppStrings.fairEditSpend), findsNothing);
    });
  });
}
