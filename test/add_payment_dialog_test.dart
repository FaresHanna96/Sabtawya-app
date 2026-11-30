// The add-payment sheet hands back everything typed in it, the note included,
// and its one-tap amounts fill the field.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/events/event_detail_screen.dart';

Future<List<NewPayment?>> _open(WidgetTester tester) async {
  final results = <NewPayment?>[];
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async =>
            results.add(await showAddPaymentSheet(context, maxAmount: 100)),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return results;
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);

void main() {
  testWidgets('returns the amount, method and trimmed note', (tester) async {
    final results = await _open(tester);
    await tester.enterText(_field(AppStrings.paymentAmount), '40');
    await tester.enterText(_field(AppStrings.paymentNotes), '  من أخوها  ');
    await tester.tap(find.text(AppStrings.paymentMethodTayo));
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(results, [(amount: 40.0, method: 'tayo', notes: 'من أخوها')]);
  });

  testWidgets('the note may be left empty', (tester) async {
    final results = await _open(tester);
    await tester.enterText(_field(AppStrings.paymentAmount), '10');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(results.single!.notes, isEmpty);
  });

  testWidgets('one tap pays everything left, or half', (tester) async {
    final results = await _open(tester);
    await tester.tap(find.text(AppStrings.payHalf('50')));
    await tester.pump();
    expect(find.text('50'), findsOneWidget);
    await tester.tap(find.text(AppStrings.payAllLeft('100')));
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(results.single!.amount, 100);
    expect(results.single!.method, 'cash');
  });

  testWidgets('refuses more than is left', (tester) async {
    final results = await _open(tester);
    await tester.enterText(_field(AppStrings.paymentAmount), '120');
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.paymentAmountExceeds), findsOneWidget);
    expect(results, isEmpty);
  });
}
