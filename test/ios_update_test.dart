import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/update_service.dart';
import 'package:sabtawya/features/home/home_shell.dart';

const _store = 'https://apps.apple.com/app/id123';

/// version.json as build_web.ps1 writes it: Android at the top, the App Store
/// build apart, because Apple approves it days later.
Map<String, Object> _json({Map<String, Object>? ios}) => {
      'version': '1.0.80',
      'build': 80,
      'min_build': 80,
      'apk': {
        'arm64': {'url': 'https://x/a.apk', 'sha256': '0' * 64},
      },
      if (ios != null) 'ios': ios,
    };

Future<UpdateCheck> _check(Object json, {required int current}) =>
    UpdateService.checkNow(
      web: false,
      ios: true,
      current: current,
      client: MockClient((_) async => http.Response(jsonEncode(json), 200)),
    );

void main() {
  const ios = <String, Object>{
    'version': '1.0.78',
    'build': 78,
    'min_build': 0,
    'url': _store,
  };

  test('an iPhone follows the App Store build, not the Android one', () async {
    final r = await _check(_json(ios: ios), current: 78);
    expect(r.status, UpdateStatus.upToDate);
  });

  test('a newer App Store build is offered with its page, never an APK',
      () async {
    final u = (await _check(_json(ios: ios), current: 77)).update!;
    expect(u.build, 78);
    expect(u.storeUrl, _store);
    expect(u.apkUrl, isNull);
    expect(u.canInstallInApp, isFalse);
    expect(u.forced, isFalse); // Android's min_build does not lock iPhones
  });

  test('the App Store entry has its own forced floor', () async {
    final u = (await _check(
      _json(ios: {...ios, 'min_build': 78}),
      current: 77,
    ))
        .update!;
    expect(u.forced, isTrue);
  });

  test('with no App Store entry, an iPhone is told nothing', () async {
    final r = await _check(_json(), current: 1);
    expect(r.status, UpdateStatus.upToDate);
  });

  test('an entry without a store page is ignored', () async {
    final r = await _check(
      _json(ios: {'version': '1.0.78', 'build': 78, 'min_build': 78}),
      current: 77,
    );
    expect(r.status, UpdateStatus.upToDate);
  });

  testWidgets('the forced screen on iPhone only points at the App Store',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: ForcedUpdateScreen(
        web: false,
        update: AppUpdate(
          version: '1.0.78',
          build: 78,
          forced: true,
          storeUrl: _store,
        ),
      ),
    ));
    expect(find.text(AppStrings.updateFromStore), findsOneWidget);
    expect(find.text(AppStrings.updateManual), findsNothing);
    expect(find.text(AppStrings.updateOpenPage), findsNothing);
  });
}
