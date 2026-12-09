import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/features/dashboard/home_status_card.dart';

Future<void> _pump(WidgetTester t, Widget card, {double width = 360}) =>
    t.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(child: SizedBox(width: width, child: card)),
        ),
      ),
    ));

const _totals = [
  HomeTotal(value: 79, label: 'المخدومين'),
  HomeTotal(value: 8, label: 'الفصول'),
];

void main() {
  testWidgets('the top card offers «أضف مخدوم جديد» and opens on tap',
      (t) async {
    var taps = 0;
    await _pump(
        t, HomeStatusCard(name: 'أمين', totals: _totals, onAddChild: () => taps++));
    expect(find.textContaining(AppStrings.addChildHome, findRichText: true),
        findsOneWidget);
    await t.tap(find.byKey(const ValueKey('homeAddChild')));
    expect(taps, 1);
  });

  testWidgets('with one class it names it', (t) async {
    await _pump(
        t,
        HomeStatusCard(
            name: 'أمين',
            onAddChild: () {},
            addChildClass: '5 ولاد'));
    expect(
        find.textContaining(AppStrings.addChildHomeSubClass('5 ولاد'),
            findRichText: true),
        findsOneWidget);
  });

  testWidgets('no button for someone who may not add', (t) async {
    await _pump(t, const HomeStatusCard(name: 'أمين', totals: _totals));
    expect(find.byKey(const ValueKey('homeAddChild')), findsNothing);
  });

  testWidgets('fits a small phone at text size 1.5', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(
        t,
        HomeStatusCard(
            name: 'أمين',
            totals: _totals,
            onAddChild: () {},
            addChildClass: 'تالتة ورابعة بنات'),
        width: 300);
    expect(t.takeException(), isNull);
  });
}
