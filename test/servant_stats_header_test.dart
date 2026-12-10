// The admin's servants header: «قيد المراجعة» looks and works like a button.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/servant_activities/servant_stats_header.dart';

Future<List<String>> _pump(WidgetTester tester, {required int pending}) async {
  final taps = <String>[];
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: ServantStatsHeader(
          totalServants: 24,
          totalSessions: 9,
          totalPending: pending,
          onPendingTap: () => taps.add('preps'),
        ),
      ),
    ),
  ));
  return taps;
}

void main() {
  testWidgets('waiting preps say «راجعها» and open', (tester) async {
    final taps = await _pump(tester, pending: 3);
    expect(find.text('3'), findsOneWidget);
    expect(find.byIcon(AppIcons.forward), findsOneWidget);
    await tester.tap(find.text(AppStrings.prepsReview));
    await tester.tap(find.text(AppStrings.prepPending));
    expect(taps, ['preps', 'preps']);
  });

  testWidgets('with none waiting it still shows it opens', (tester) async {
    final taps = await _pump(tester, pending: 0);
    expect(find.text(AppStrings.prepsReview), findsNothing);
    expect(find.byIcon(AppIcons.forward), findsOneWidget);
    await tester.tap(find.text(AppStrings.seeAll));
    expect(taps, ['preps']);
  });

  testWidgets('only the preps open anything', (tester) async {
    final semantics = tester.ensureSemantics();
    final taps = await _pump(tester, pending: 3);
    expect(find.byType(InkWell), findsOneWidget);
    await tester.tap(find.text(AppStrings.statServants), warnIfMissed: false);
    expect(taps, isEmpty);
    expect(
      tester.getSemantics(find.text(AppStrings.prepPending)),
      isSemantics(isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });

  for (final pending in [0, 120]) {
    testWidgets('$pending: fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, pending: pending);
      expect(tester.takeException(), isNull);
    });
  }
}
