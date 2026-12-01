import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/services/push_service.dart';

void main() {
  test('only the phone app registers by installation id', () {
    // FCM rejects a website's installation id (404), so iPhones and other
    // browsers would get no pushes at all.
    expect(PushService.usesInstallationId(web: true), isFalse);
    expect(PushService.usesInstallationId(web: false), isTrue);
  });

  group('a token the server calls dead', () {
    test('is replaced once', () {
      expect(PushService.afterSave(dead: true, renewed: false),
          TokenStep.renew);
    });

    test('still dead after replacing: ask for a tap, never loop', () {
      expect(PushService.afterSave(dead: true, renewed: true),
          TokenStep.giveUp);
    });

    test('a live token is kept, replaced or not', () {
      expect(PushService.afterSave(dead: false, renewed: false),
          TokenStep.keep);
      expect(PushService.afterSave(dead: false, renewed: true),
          TokenStep.keep);
    });
  });

  test('a Firebase installation id is told from a registration token', () {
    // 22 characters of base64url.
    expect(PushService.isInstallationId('cE3xK9_aB-1dQ7mZp0LwTg'), isTrue);
    expect(PushService.isInstallationId('A' * 22), isTrue);

    // A registration token: much longer, with a colon.
    expect(
      PushService.isInstallationId(
          'fKx3:APA91bHq7s0example-token-that-is-far-longer-than-an-id'),
      isFalse,
    );
    expect(PushService.isInstallationId('short'), isFalse);
    expect(PushService.isInstallationId('A' * 21), isFalse);
    expect(PushService.isInstallationId('A' * 23), isFalse);
    expect(PushService.isInstallationId('has a space in it xx'), isFalse);
    expect(PushService.isInstallationId(''), isFalse);
  });
}
