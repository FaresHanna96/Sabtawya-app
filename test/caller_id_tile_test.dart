import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/features/settings/caller_id_tile.dart';

void main() {
  const channel = MethodChannel('sabtawya/caller_id');

  Future<List<String>> show(
    WidgetTester tester, {
    required bool on,
    required bool Function() onScreen,
  }) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'isEnabled' => on,
        'canShowOnScreen' => onScreen(),
        _ => null,
      };
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CallerIdTile())),
    );
    await tester.pumpAndSettle();
    return calls;
  }

  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('on without the permission: asks, and rechecks on return',
      (tester) async {
    var allowed = false;
    final calls = await show(tester, on: true, onScreen: () => allowed);

    await tester.tap(find.text(AppStrings.callerIdScreenAllow));
    expect(calls, contains('openOverlaySettings'));

    allowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.callerIdScreenAllow), findsNothing);
  }, variant: android);

  testWidgets('a tap on the row explains it and leaves the switch alone',
      (tester) async {
    final calls = await show(tester, on: false, onScreen: () => true);
    await tester.tap(find.text(AppStrings.callerIdSwitch));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.callerIdBody), findsOneWidget);
    expect(calls, isNot(contains('enable')));
  }, variant: android);

  testWidgets('the website has no switch, and says where it works',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CallerIdTile())),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Switch), findsNothing);
    expect(find.text(AppStrings.callerIdAndroidOnly), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('allowed: no button', (tester) async {
    await show(tester, on: true, onScreen: () => true);
    expect(find.text(AppStrings.callerIdScreenAllow), findsNothing);
  }, variant: android);

  testWidgets('switched off: no button', (tester) async {
    await show(tester, on: false, onScreen: () => false);
    expect(find.text(AppStrings.callerIdScreenAllow), findsNothing);
  }, variant: android);
}
