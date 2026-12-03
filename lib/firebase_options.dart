import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Client identifiers of the Firebase project `sabtawya-a4907`. These are
/// public by design (they ship in every web bundle); the private service key
/// lives only in Supabase secrets.
class DefaultFirebaseOptions {
  const DefaultFirebaseOptions._();

  /// This device's Firebase app, or null where there is none (then push and
  /// crash reports are off).
  static FirebaseOptions? get current =>
      forPlatform(web: kIsWeb, platform: defaultTargetPlatform);

  @visibleForTesting
  static FirebaseOptions? forPlatform({
    required bool web,
    required TargetPlatform platform,
  }) {
    if (web) return DefaultFirebaseOptions.web;
    return switch (platform) {
      TargetPlatform.android => android,
      TargetPlatform.iOS => _iosAppId.isEmpty ? null : ios,
      _ => null,
    };
  }

  static const web = FirebaseOptions(
    apiKey: 'AIzaSyASmWEC8FPkfXLRt1VLX4gj4mcRdOrE114',
    appId: '1:202734221696:web:ca324a1126e9e55d7b6965',
    messagingSenderId: '202734221696',
    projectId: 'sabtawya-a4907',
    authDomain: 'sabtawya-a4907.firebaseapp.com',
    storageBucket: 'sabtawya-a4907.firebasestorage.app',
  );

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyASmWEC8FPkfXLRt1VLX4gj4mcRdOrE114',
    appId: '1:202734221696:android:821a79a906be27eb7b6965',
    messagingSenderId: '202734221696',
    projectId: 'sabtawya-a4907',
    storageBucket: 'sabtawya-a4907.firebasestorage.app',
  );

  /// From the iOS app's GoogleService-Info.plist (Firebase console > Project
  /// settings > Add app > iOS, bundle id com.sabtawya.sabtawya): GOOGLE_APP_ID
  /// and API_KEY. While empty, the iPhone app runs without push and crash
  /// reports.
  static const _iosAppId = '';
  static const _iosApiKey = '';

  static const ios = FirebaseOptions(
    apiKey: _iosApiKey,
    appId: _iosAppId,
    messagingSenderId: '202734221696',
    projectId: 'sabtawya-a4907',
    storageBucket: 'sabtawya-a4907.firebasestorage.app',
    iosBundleId: 'com.sabtawya.sabtawya',
  );

  /// Web push (VAPID) public key.
  static const webVapidKey =
      'BMxJiS1PYBHpB8-kSW3MSo7zJNpILxF7EYzuoq-mrD1SYh6Qg16Mq_uyeIF5EFsJGbFC62mPrZYF40VpE0L3hbU';
}
