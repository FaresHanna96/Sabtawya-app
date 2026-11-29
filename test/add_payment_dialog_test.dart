// The add-payment dialog hands back everything typed in it, the note included.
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
        onPressed: () async => results.add(await showDialog<NewPayment>(
          context: context,
          builder: (_) => const AddPaymentDialog(maxAmount: 100),
        )),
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
}
