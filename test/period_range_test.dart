import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/widgets/period_range.dart';

Widget _rtl(Widget child) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('unset: says it covers the start of the year up to today',
      (tester) async {
    await tester.pumpWidget(_rtl(
        PeriodRange(from: null, to: null, onChanged: (_, __) {})));
    expect(find.text(AppStrings.periodFrom), findsOneWidget);
    expect(find.text(AppStrings.periodTo), findsOneWidget);
    expect(find.text(AppStrings.periodYearStart), findsOneWidget);
    expect(find.text(AppStrings.periodToday), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
  });

  testWidgets('set: shows the dates, × clears both', (tester) async {
    DateTime? from = DateTime(2026, 10, 1);
    DateTime? to = DateTime(2026, 11, 30);
    await tester.pumpWidget(_rtl(PeriodRange(
      from: from,
      to: to,
      onChanged: (f, t) {
        from = f;
        to = t;
      },
    )));
    expect(find.text('2026-10-01'), findsOneWidget);
    expect(find.text('2026-11-30'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    expect(from, isNull);
    expect(to, isNull);
  });

  testWidgets('fits a small phone at text size 1.5', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
      child: _rtl(PeriodRange(
          from: DateTime(2026, 10, 1),
          to: DateTime(2026, 11, 30),
          onChanged: (_, __) {})),
    ));
    expect(tester.takeException(), isNull);
  });
}
