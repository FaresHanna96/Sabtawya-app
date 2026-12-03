import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/firebase_options.dart';

void main() {
  FirebaseOptions? pick({bool web = false, required TargetPlatform on}) =>
      DefaultFirebaseOptions.forPlatform(web: web, platform: on);

  test('the website gets the web app', () {
    expect(pick(web: true, on: TargetPlatform.iOS)?.appId, contains(':web:'));
  });

  test('an Android phone gets the Android app', () {
    expect(pick(on: TargetPlatform.android)?.appId, contains(':android:'));
  });

  test('an iPhone never gets the Android app', () {
    final ios = pick(on: TargetPlatform.iOS);
    if (ios == null) return; // not registered in Firebase yet: Firebase is off
    expect(ios.appId, contains(':ios:'));
    expect(ios.iosBundleId, 'com.sabtawya.sabtawya');
  });

  test('other platforms have no Firebase app', () {
    expect(pick(on: TargetPlatform.windows), isNull);
  });
}
