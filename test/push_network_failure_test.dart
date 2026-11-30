// Which push registration failures are only the phone's connection.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/services/push_service.dart';

void main() {
  test('a dropped connection is told apart from a real fault', () {
    for (final error in [
      '[firebase_messaging/token-update-failed] Messaging: A problem occurred '
          'while updating the user from FCM: TypeError: Load failed',
      'TypeError: Failed to fetch',
      'ClientException: Connection closed',
    ]) {
      expect(PushService.isNetworkFailure(error), isTrue, reason: error);
    }
    for (final error in [
      '[firebase_messaging/permission-blocked] Notifications are blocked',
      'PostgrestException: permission denied for function',
    ]) {
      expect(PushService.isNetworkFailure(error), isFalse, reason: error);
    }
  });
}
