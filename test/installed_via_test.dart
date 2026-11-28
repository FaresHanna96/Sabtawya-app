import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/data/services/access_log.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('sabtawya/install');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('the website says web', () async {
    expect(await AccessLog.installedVia(web: true), 'web');
  });

  test('Android answers from the phone, and null when it cannot', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(channel, (_) async => 'inapp');
    expect(await AccessLog.installedVia(web: false), 'inapp');
    messenger.setMockMethodCallHandler(channel, null);
    expect(await AccessLog.installedVia(web: false), isNull);
  });

  test('other phones say nothing', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await AccessLog.installedVia(web: false), isNull);
  });
}
