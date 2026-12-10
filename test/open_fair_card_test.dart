// The home's gold card while a معرض is open, and the child's «محفظة الطايو».
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/models/tayio_fair.dart';
import 'package:sabtawya/features/children/profile/tayio_wallet_card.dart';
import 'package:sabtawya/features/tayio_fairs/open_fair_card.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/permission_session.dart';

final _today = DateTime(2026, 12, 12);
final _open = TayioFair(
  id: 'f1',
  yearId: 'y',
  name: 'معرض عيد الميلاد',
  startsOn: DateTime(2026, 12, 1),
  endsOn: DateTime(2026, 12, 10),
  openDays: [DateTime(2026, 12, 12)],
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
  group('home card', () {
    testWidgets('hidden with no open معرض', (tester) async {
      await tester.pumpWidget(_app(
        PermissionSession(role: AppRole.admin),
        OpenFairCard(load: () async => (null, 0), today: _today),
      ));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.homeFairRecord), findsNothing);
    });

    testWidgets('an open معرض: name, today only, record', (tester) async {
      await tester.pumpWidget(_app(
        PermissionSession(role: AppRole.admin),
        OpenFairCard(load: () async => (_open, 7), today: _today),
      ));
      await tester.pumpAndSettle();
      expect(find.text('معرض عيد الميلاد'), findsOneWidget);
      expect(find.textContaining(AppStrings.fairOpenToday), findsOneWidget);
      expect(
          find.textContaining(AppStrings.homeFairRecorded(7)), findsOneWidget);
      expect(find.text(AppStrings.homeFairRecord), findsOneWidget);
    });
  });

  group('wallet', () {
    final spends = [
      FairSpend(
        id: 's1',
        fairId: 'f1',
        childId: 'k1',
        classId: 'c1',
        amount: 30,
        recordedBy: 'u1',
        createdAt: DateTime(2026, 12, 8),
        recorderName: 'خادم',
        fairName: 'معرض عيد الميلاد',
      ),
    ];

    Future<void> pump(WidgetTester tester, SessionController s,
        {required Wallet? wallet,
        TayioFair? open,
        String classId = 'c1',
        bool active = true}) async {
      await tester.pumpWidget(_app(
        s,
        TayioWalletCard(
          childId: 'k1',
          classId: classId,
          active: active,
          today: _today,
          load: () async => (wallet, spends, open),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('earned, spent, can spend, and each spend', (tester) async {
      await pump(tester, PermissionSession(permissions: const {}),
          wallet: const Wallet(earned: 90, spent: 30, available: 60),
          open: _open);
      expect(find.textContaining(AppStrings.walletTitle), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
      expect(find.text('60'), findsOneWidget);
      expect(find.text('−30'), findsOneWidget);
      expect(find.textContaining('معرض عيد الميلاد'), findsWidgets);
      expect(find.text(AppStrings.walletRecordIn('معرض عيد الميلاد')),
          findsOneWidget);
    });

    testWidgets('a year with no معرض: no wallet', (tester) async {
      await pump(tester, PermissionSession(role: AppRole.admin), wallet: null);
      expect(find.textContaining(AppStrings.walletTitle), findsNothing);
    });

    testWidgets('spent more than earned shows 0', (tester) async {
      await pump(tester, PermissionSession(role: AppRole.admin),
          wallet: const Wallet(earned: 20, spent: 30, available: 0));
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('no record button without an open معرض or for another class',
        (tester) async {
      await pump(tester, PermissionSession(permissions: const {}),
          wallet: const Wallet(earned: 90, spent: 30, available: 60));
      expect(find.textContaining('سجّل استخدام'), findsNothing);

      await pump(tester, PermissionSession(permissions: const {}),
          wallet: const Wallet(earned: 90, spent: 30, available: 60),
          open: _open,
          classId: 'c2');
      expect(find.textContaining('سجّل استخدام'), findsNothing);

      // A stopped child isn't on the معرض's list.
      await tester.pumpWidget(const SizedBox());
      await pump(tester, PermissionSession(role: AppRole.admin),
          wallet: const Wallet(earned: 90, spent: 30, available: 60),
          open: _open,
          active: false);
      expect(find.textContaining('سجّل استخدام'), findsNothing);
    });
  });
}
