import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/services/caller_id_service.dart';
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

  testWidgets('allowed: no button', (tester) async {
    await show(tester, on: true, onScreen: () => true);
    expect(find.text(AppStrings.callerIdScreenAllow), findsNothing);
  }, variant: android);

  test('the iPhone app has no caller name row, and no switch', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(CallerIdService.listed, isFalse);
    expect(CallerIdService.supported, isFalse);
  });

  testWidgets('switched off: no button', (tester) async {
    await show(tester, on: false, onScreen: () => false);
    expect(find.text(AppStrings.callerIdScreenAllow), findsNothing);
  }, variant: android);
}
