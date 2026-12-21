import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/birth_date_picker.dart';

DateTime? _result;
bool _closed = false;

Future<void> _open(WidgetTester tester,
    {DateTime? initial, DateTime? last}) async {
  _result = null;
  _closed = false;
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) =>
        Directionality(textDirection: TextDirection.rtl, child: child!),
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          _result = await pickBirthDate(
            context: context,
            initialDate: initial,
            suggestedYear: 2016,
            firstDate: DateTime(1950),
            lastDate: last ?? DateTime(2026, 12, 20),
          );
          _closed = true;
        },
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('year, then month, then day picks the date', (tester) async {
    await _open(tester);
    expect(find.text(AppStrings.birthPickYear), findsOneWidget);
    expect(find.byKey(const ValueKey('birth-year-2016')), findsOneWidget,
        reason: 'opened near the suggested year');
    await _tap(tester, 'birth-year-2014');
    expect(find.text(AppStrings.birthPickMonth), findsOneWidget);
    await _tap(tester, 'birth-month-3');
    expect(find.text(AppStrings.birthPickDay), findsOneWidget);
    expect(find.byKey(const ValueKey('birth-day-31')), findsOneWidget);
    await _tap(tester, 'birth-day-17');
    expect(_closed, isTrue);
    expect(_result, DateTime(2014, 3, 17));
  });

  testWidgets('February shows its own days', (tester) async {
    await _open(tester);
    await _tap(tester, 'birth-year-2015');
    await _tap(tester, 'birth-month-2');
    expect(find.byKey(const ValueKey('birth-day-28')), findsOneWidget);
    expect(find.byKey(const ValueKey('birth-day-29')), findsNothing);
  });

  testWidgets('a set date can change its year alone with «تمام»',
      (tester) async {
    await _open(tester, initial: DateTime(2012, 5, 9));
    expect(find.textContaining(AppStrings.birthDone), findsOneWidget);
    await _tap(tester, 'birth-year-2013');
    await tester.tap(find.byKey(const ValueKey('birth-done')));
    await tester.pumpAndSettle();
    expect(_result, DateTime(2013, 5, 9));
  });

  testWidgets('the header goes back to a step', (tester) async {
    await _open(tester);
    await _tap(tester, 'birth-year-2014');
    await _tap(tester, 'birth-month-3');
    await tester.tap(find.byKey(const ValueKey('birth-part-year')));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.birthPickYear), findsOneWidget);
  });

  testWidgets('days after the last date cannot be picked', (tester) async {
    await _open(tester);
    await _tap(tester, 'birth-year-2026');
    await _tap(tester, 'birth-month-12');
    await tester.tap(find.byKey(const ValueKey('birth-day-25')));
    await tester.pumpAndSettle();
    expect(_closed, isFalse, reason: 'the 25th is after today');
    await _tap(tester, 'birth-day-20');
    expect(_result, DateTime(2026, 12, 20));
  });

  testWidgets('the X closes without a date', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip(AppStrings.close));
    await tester.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_result, isNull);
  });
}
