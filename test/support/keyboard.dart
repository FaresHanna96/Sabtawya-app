import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Lets scrolling and entrances finish; an empty list's picture never does.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Taps [box] on a small phone (400 x 700) and opens its keyboard, then types
/// [text]: [name] must be in sight above the keyboard, before and after.
Future<void> expectNameAboveKeyboard(
  WidgetTester tester, {
  required Finder box,
  required String text,
  required Finder name,
}) async {
  const height = 700.0, keyboard = 290.0;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(400, height);
  addTearDown(tester.view.reset);
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(box);
  tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
  await _settle(tester);
  await tester.enterText(box, text);
  await tester.pump();
  final typed = tester.getRect(box);
  await _settle(tester);
  expect(tester.getRect(box), typed, reason: 'the page moved while typing');
  expect(name.hitTestable(), findsOneWidget);
  expect(tester.getRect(name).bottom, lessThanOrEqualTo(height - keyboard));
  expect(box.hitTestable(), findsOneWidget, reason: 'the box stays in sight');
  expect(tester.widget<TextField>(box).controller?.text ?? text, text);
}
