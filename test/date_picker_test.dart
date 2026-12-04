import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/core/widgets/date_picker.dart';

Future<void> _open(
  WidgetTester tester,
  void Function(DateTime?) onResult, {
  DatePickerMode mode = DatePickerMode.day,
}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async => onResult(await pickDate(
          context: context,
          initialDate: DateTime(2026, 11, 24),
          firstDate: DateTime(2020),
          lastDate: DateTime(2030),
          initialDatePickerMode: mode,
        )),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tapping a day picks it at once, no OK button', (tester) async {
    DateTime? result;
    var done = false;
    await _open(tester, (d) {
      result = d;
      done = true;
    });
    expect(find.text('OK'), findsNothing);
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(result, DateTime(2026, 11, 10));
  });

  testWidgets('the close button picks nothing', (tester) async {
    DateTime? result = DateTime(1999);
    var done = false;
    await _open(tester, (d) {
      result = d;
      done = true;
    });
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(result, isNull);
  });

  testWidgets('starting on years: the year is a step, the day is the answer',
      (tester) async {
    DateTime? result;
    var done = false;
    await _open(tester, (d) {
      result = d;
      done = true;
    }, mode: DatePickerMode.year);
    await tester.tap(find.text('2024'));
    await tester.pumpAndSettle();
    expect(done, isFalse, reason: 'picking a year must not close the dialog');
    await tester.tap(find.text('15'));
    await tester.pumpAndSettle();
    expect(done, isTrue);
    expect(result, DateTime(2024, 11, 15));
  });

  testWidgets('the selected day (even when it is today) is readable',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Material(
        child: CalendarDatePicker(
          initialDate: DateTime.now(),
          firstDate: DateTime(2020),
          lastDate: DateTime(2100),
          onDateChanged: (_) {},
        ),
      ),
    ));
    final today = DateTime.now().day.toString();
    final text = tester.widget<Text>(find.text(today).first);
    final style = DefaultTextStyle.of(tester.element(find.text(today).first));
    final color = text.style?.color ?? style.style.color;
    expect(color, Colors.white);
  });

  Future<void> openWith(
    WidgetTester tester,
    void Function(DateTime?) onResult, {
    required DateTime first,
    required DateTime last,
  }) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => onResult(await pickDate(
            context: context,
            initialDate: first,
            firstDate: first,
            lastDate: last,
          )),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  final today = DateUtils.dateOnly(DateTime.now());
  DateTime shift(int days) =>
      DateTime(today.year, today.month, today.day + days);
  // The one button in the footer, whatever its label says.
  final button = find.bySubtype<FilledButton>();

  testWidgets('النهارده picks today from any month', (tester) async {
    DateTime? result;
    await openWith(tester, (d) => result = d,
        first: shift(-400), last: shift(400));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(result, today);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('النهارده works when today is the last day, whatever the hour',
      (tester) async {
    DateTime? result;
    await openWith(tester, (d) => result = d, first: shift(-30), last: today);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(result, today);
  });

  for (final range in {
    'before': (shift(1), shift(30)),
    'after': (shift(-30), shift(-1)),
  }.entries) {
    testWidgets('النهارده is off when today is ${range.key} the allowed dates',
        (tester) async {
      await openWith(tester, (_) {},
          first: range.value.$1, last: range.value.$2);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(find.text(AppStrings.pickDateTodayOutside), findsOneWidget);
    });
  }

  testWidgets('the header shows the tapped day before the dialog closes',
      (tester) async {
    DateTime? result;
    await _open(tester, (d) => result = d);
    await tester.tap(find.text('10'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(AppDateUtils.formatDayDate(DateTime(2026, 11, 10))),
        findsOneWidget);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(result, DateTime(2026, 11, 10));
  });

  testWidgets('closing while the choice settles picks nothing', (tester) async {
    DateTime? result = DateTime(1999);
    await _open(tester, (d) => result = d);
    await tester.tap(find.text('10'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.text('open'), findsOneWidget);
  });
}
