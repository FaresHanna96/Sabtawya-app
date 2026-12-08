// One child's payment sheet: status, money, the actions and the payments.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/app.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/events/payment_sheet_view.dart';

ChildEventBalance _balance(
        {double paid = 0, bool reserved = false, double cost = 100}) =>
    ChildEventBalance(
      eventId: 'e',
      childId: 'c',
      childName: 'إيرينى رأفت عادل تجريبي',
      classId: 'g',
      cost: cost,
      totalPaid: paid,
      remaining: cost - paid,
      reserved: reserved,
    );

EventPayment _payment(double amount, {String? notes, String id = 'p'}) =>
    EventPayment(
      id: id,
      eventId: 'e',
      childId: 'c',
      amount: amount,
      paidBy: 'me',
      paidAt: DateTime(2026, 11, 28),
      notes: notes,
    );

Future<List<String>> _pump(
  WidgetTester tester, {
  required ChildEventBalance balance,
  List<EventPayment> payments = const [],
  bool mine = true,
  Size size = const Size(400, 900),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = <String>[];
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: PaymentSheetView(
          balance: balance,
          payments: payments,
          reserved: balance.reserved,
          canDelete: (_) => mine,
          onAdd: () => calls.add('add'),
          onToggleReservation: () => calls.add('reserve'),
          onDelete: (p) => calls.add('delete ${p.id}'),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  group('a free activity: booking only', () {
    testWidgets('not booked: one button, «احجز», and no money', (t) async {
      final calls = await _pump(t, balance: _balance(cost: 0));
      expect(find.text(AppStrings.tripNotBooked), findsOneWidget);
      expect(find.text(AppStrings.addPayment), findsNothing);
      expect(find.text(AppStrings.reserveWithoutPay), findsNothing);
      expect(find.text(AppStrings.eventPrice), findsNothing);
      expect(find.text(AppStrings.noPayments), findsNothing);
      await t.tap(find.text(AppStrings.bookAction));
      expect(calls, ['reserve']);
    });

    testWidgets('booked: «حاجز», and they can cancel it', (t) async {
      final calls = await _pump(t, balance: _balance(cost: 0, reserved: true));
      expect(find.text(AppStrings.freeBookedPill), findsOneWidget);
      expect(find.text(AppStrings.paidInFull), findsNothing);
      expect(find.text(AppStrings.allPaidCheer), findsNothing);
      await t.tap(find.text(AppStrings.cancelReservation));
      expect(calls, ['reserve']);
    });
  });

  testWidgets('someone not booked can pay or book without paying',
      (tester) async {
    final calls = await _pump(tester, balance: _balance());
    expect(find.text(AppStrings.tripNotBooked), findsOneWidget);
    expect(find.text(AppStrings.noPayments), findsOneWidget);
    await tester.tap(find.text(AppStrings.addPayment));
    await tester.tap(find.text(AppStrings.reserveWithoutPay));
    expect(calls, ['add', 'reserve']);
  });

  testWidgets('a booking without money can be cancelled', (tester) async {
    final calls = await _pump(tester, balance: _balance(reserved: true));
    expect(find.text(AppStrings.bookedNoPay), findsOneWidget);
    expect(find.text(AppStrings.reserveWithoutPay), findsNothing);
    await tester.tap(find.text(AppStrings.cancelReservation));
    expect(calls, ['reserve']);
  });

  testWidgets('shows each payment with its note; no booking once paid',
      (tester) async {
    final calls = await _pump(
      tester,
      balance: _balance(paid: 40),
      payments: [_payment(40, notes: 'من أخوها')],
    );
    expect(find.text(AppStrings.partialPay), findsOneWidget);
    expect(find.text('من أخوها'), findsOneWidget);
    expect(find.text(AppStrings.paymentsCount(1)), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(find.text(AppStrings.reserveWithoutPay), findsNothing);
    await tester.tap(find.byTooltip(AppStrings.delete));
    expect(calls, ['delete p']);
  });

  testWidgets('paid in full offers no new payment; others cannot delete',
      (tester) async {
    await _pump(
      tester,
      balance: _balance(paid: 100),
      payments: [_payment(100)],
      mine: false,
    );
    expect(find.text(AppStrings.paidInFull), findsOneWidget);
    expect(find.text(AppStrings.allPaidCheer), findsOneWidget);
    expect(find.text(AppStrings.addPayment), findsNothing);
    expect(find.byTooltip(AppStrings.delete), findsNothing);
  });

  testWidgets('fits a small phone with large text and many payments',
      (tester) async {
    await _pump(
      tester,
      balance: _balance(paid: 60),
      payments: [
        for (var i = 0; i < 6; i++)
          _payment(10, id: '$i', notes: 'ملاحظة طويلة جدا على الدفعة دي $i'),
      ],
      size: const Size(320, 640),
      scale: kMaxTextScale,
    );
    expect(tester.takeException(), isNull);
    await tester.drag(
        find.byType(SingleChildScrollView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
