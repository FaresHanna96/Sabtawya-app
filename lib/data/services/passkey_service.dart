// Supabase marks its passkey API experimental; it is used on purpose, and only
// in this file.
// ignore_for_file: experimental_member_use

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/passkey_reply.dart';
import '../../core/services/web_device_stub.dart'
    if (dart.library.js_interop) '../../core/services/web_device_web.dart';
import '../../core/services/web_pwa_stub.dart'
    if (dart.library.js_interop) '../../core/services/web_pwa_web.dart';
import '../../core/utils/app_failure.dart';
import '../../features/auth/biometric_widgets.dart';
import '../../features/lock/app_lock.dart';
import '../supabase/db.dart';

/// A sign-in passkey this phone knows about. Nothing here is secret: the key
/// itself stays in the phone's own keeping.
class PasskeyEnrolment {
  const PasskeyEnrolment({
    required this.passkeyId,
    required this.credentialId,
    this.name = '',
  });

  /// The server's id, used to remove it. Empty when not known.
  final String passkeyId;

  /// The browser's id (base64url). Empty until it has been seen.
  final String credentialId;

  /// The first name the login screen greets. Empty until known.
  final String name;

  PasskeyEnrolment copyWith({String? credentialId, String? name}) =>
      PasskeyEnrolment(
        passkeyId: passkeyId,
        credentialId: credentialId ?? this.credentialId,
        name: name ?? this.name,
      );
}

/// Which accounts added a fingerprint on this phone, and which were asked.
/// Kept through signing out: that is when the login button is needed.
class PasskeyStore {
  const PasskeyStore();

  static const _boxName = 'passkey_signin';
  static const _user = 'u:';
  static const _asked = 'asked:';

  Future<Box<dynamic>> _box() => Hive.openBox<dynamic>(_boxName);

  /// By user id.
  Future<Map<String, PasskeyEnrolment>> all() async {
    try {
      final box = await _box();
      final result = <String, PasskeyEnrolment>{};
      for (final key in box.keys) {
        if (key is! String || !key.startsWith(_user)) continue;
        final value = box.get(key);
        if (value is! Map) continue;
        result[key.substring(_user.length)] = PasskeyEnrolment(
          passkeyId: value['passkey'] as String? ?? '',
          credentialId: value['credential'] as String? ?? '',
          name: value['name'] as String? ?? '',
        );
      }
      return result;
    } catch (_) {
      return const <String, PasskeyEnrolment>{};
    }
  }

  Future<void> save(String userId, PasskeyEnrolment e) async =>
      (await _box()).put('$_user$userId', <String, String>{
        'passkey': e.passkeyId,
        'credential': e.credentialId,
        'name': e.name,
      });

  Future<void> remove(String userId) async =>
      (await _box()).delete('$_user$userId');

  Future<bool> asked(String userId) async {
    try {
      return (await _box()).get('$_asked$userId') == true;
    } catch (_) {
      // Unreadable: better not to ask than to ask every time.
      return true;
    }
  }

  Future<void> markAsked(String userId) async =>
      (await _box()).put('$_asked$userId', true);
}

/// A one-time challenge from the server, with the options for the prompt.
class PasskeyChallenge {
  const PasskeyChallenge(this.id, this.options);

  final String id;
  final Map<String, dynamic> options;
}

/// The server half of passkeys.
abstract class PasskeyServer {
  Future<PasskeyChallenge> startRegistration();

  /// The new passkey's server id.
  Future<String> verifyRegistration(
      String challengeId, Map<String, dynamic> credential);

  Future<PasskeyChallenge> startSignIn();

  /// Signs in, and returns the user id.
  Future<String?> verifySignIn(
      String challengeId, Map<String, dynamic> credential);

  /// The signed-in user's passkey ids.
  Future<List<String>> list();

  Future<void> delete(String passkeyId);
}

class SupabasePasskeyServer implements PasskeyServer {
  const SupabasePasskeyServer();

  GoTruePasskeyApi get _api => Db.client.auth.passkey;

  @override
  Future<PasskeyChallenge> startRegistration() async {
    final r = await _api.startRegistration();
    return PasskeyChallenge(r.challengeId, r.options);
  }

  @override
  Future<String> verifyRegistration(
      String challengeId, Map<String, dynamic> credential) async {
    final key = await _api.verifyRegistration(
        challengeId: challengeId, credential: credential);
    return key.id;
  }

  @override
  Future<PasskeyChallenge> startSignIn() async {
    final r = await _api.startAuthentication();
    return PasskeyChallenge(r.challengeId, r.options);
  }

  @override
  Future<String?> verifySignIn(
      String challengeId, Map<String, dynamic> credential) async {
    final r = await _api.verifyAuthentication(
        challengeId: challengeId, credential: credential);
    return r.user?.id;
  }

  @override
  Future<List<String>> list() async =>
      [for (final key in await _api.list()) key.id];

  @override
  Future<void> delete(String passkeyId) => _api.delete(passkeyId: passkeyId);
}

enum PasskeyResult {
  done,
  cancelled,

  /// The server no longer has this phone's passkey: it was forgotten here.
  gone,

  /// Another passkey of this site was picked, such as the screen lock's.
  notThisOne,
  failed,
}

/// Fingerprint / Face ID sign-in on the website.
///
/// Safari opens its prompt only straight from a tap, so each challenge is
/// fetched before the button is pressed.
class PasskeyService {
  PasskeyService({
    bool? ios,
    this.store = const PasskeyStore(),
    this.server = const SupabasePasskeyServer(),
    this.lockStore = const AppLockStore(),
    this.web = kIsWeb,
    this.supportedByBrowser = passkeySupported,
    this.register = registerPasskey,
    this.assert_ = assertPasskey,
    this.now = DateTime.now,
  }) : look = BiometricLook(ios: ios ?? isIosBrowser);

  /// How this device's biometrics are named and drawn.
  final BiometricLook look;

  static final PasskeyService instance = PasskeyService();

  final PasskeyStore store;
  final PasskeyServer server;
  final AppLockStore lockStore;
  final bool web;
  final Future<bool> Function() supportedByBrowser;
  final Future<PasskeyReply> Function(Map<String, dynamic> options) register;
  final Future<PasskeyReply> Function(Map<String, dynamic> options) assert_;
  final DateTime Function() now;

  /// The server forgets a challenge after five minutes.
  static const _fresh = Duration(minutes: 4);

  PasskeyChallenge? _signIn;
  DateTime? _signInAt;

  Future<bool> supported() async => web && await supportedByBrowser();

  Future<PasskeyEnrolment?> enrolment(String userId) async =>
      (await store.all())[userId];

  // ── the greeting ────────────────────────────────────────────────────────

  /// Names whose first word means nothing alone.
  static const _joined = {'عبد', 'ابو', 'أبو', 'ماري', 'مار', 'ام', 'أم'};

  static String firstName(String fullName) {
    final words = fullName.trim().split(RegExp(r'\s+'));
    return words.length > 1 && _joined.contains(words.first)
        ? '${words[0]} ${words[1]}'
        : words.first;
  }

  /// Keeps the name of someone who added a fingerprint here. Never throws: it
  /// is only a greeting.
  Future<void> rememberName(String userId, String fullName) async {
    try {
      final known = (await store.all())[userId];
      final name = firstName(fullName);
      if (known == null || name.isEmpty || known.name == name) return;
      await store.save(userId, known.copyWith(name: name));
    } catch (_) {}
  }

  /// Who the login screen greets: null where no fingerprint was added (or the
  /// browser cannot use one), and empty when it is not one known person.
  /// Answers from this phone alone, so the screen need not wait for the
  /// server.
  Future<String?> greeting() async {
    if (!await supported()) return null;
    final all = await store.all();
    if (all.isEmpty) return null;
    return all.length == 1 ? all.values.single.name : '';
  }

  // ── signing in ──────────────────────────────────────────────────────────

  /// Whether to show the login button, getting its challenge ready.
  Future<bool> prepareSignIn() async {
    if (!await supported() || (await store.all()).isEmpty) return false;
    try {
      await _challenge();
    } on AuthException catch (e) {
      if (_isDisabled(e)) return false;
    } catch (_) {
      // Offline or a passing fault: the tap tries again and says why.
    }
    return true;
  }

  void forgetChallenge() => _signIn = null;

  bool get _stale => _signIn == null || now().difference(_signInAt!) >= _fresh;

  Future<PasskeyChallenge> _challenge() async {
    if (!_stale) return _signIn!;
    final next = await server.startSignIn();
    _signInAt = now();
    return _signIn = next;
  }

  /// Signing in reaches the app through the auth listener.
  Future<PasskeyResult> signIn() async {
    try {
      final challenge = _stale ? await _challenge() : _signIn!;
      final reply = await assert_(challenge.options);
      if (reply.problem == PasskeyProblem.cancelled) {
        return PasskeyResult.cancelled;
      }
      final credential = reply.credential;
      if (credential == null) return PasskeyResult.failed;
      // A challenge is good for one answer.
      _signIn = null;
      final credentialId = credential['id'] as String? ?? '';
      try {
        final userId = await server.verifySignIn(challenge.id, credential);
        if (userId != null) await _learn(userId, credentialId);
        return PasskeyResult.done;
      } on AuthException catch (e) {
        if (e.code != 'webauthn_credential_not_found') rethrow;
        return await _forget(credentialId)
            ? PasskeyResult.gone
            : PasskeyResult.notThisOne;
      }
    } catch (e) {
      throw _failure(e);
    }
  }

  /// A synced passkey can open an account this phone did not add it for.
  Future<void> _learn(String userId, String credentialId) async {
    try {
      final known = (await store.all())[userId];
      await store.save(
        userId,
        PasskeyEnrolment(
          passkeyId: known?.passkeyId ?? '',
          credentialId: credentialId,
          name: known?.name ?? '',
        ),
      );
    } catch (_) {
      // Signed in already: only the switch in Settings would miss it.
    }
  }

  Future<bool> _forget(String credentialId) async {
    var found = false;
    for (final entry in (await store.all()).entries) {
      if (entry.value.credentialId == credentialId) {
        await store.remove(entry.key);
        found = true;
      }
    }
    return found;
  }

  // ── adding and removing ─────────────────────────────────────────────────

  /// The challenge for adding a fingerprint, or null where passkeys are not
  /// available (the browser, or the setting on the server).
  Future<PasskeyTicket?> prepareEnrol() async {
    if (!await supported()) return null;
    try {
      return PasskeyTicket(await server.startRegistration(), now());
    } on AuthException catch (e) {
      if (_isDisabled(e)) return null;
      throw _failure(e);
    } catch (e) {
      throw _failure(e);
    }
  }

  Future<PasskeyResult> enrol(String userId, PasskeyTicket ticket) async {
    try {
      var challenge = ticket.challenge;
      if (now().difference(ticket.at) >= _fresh) {
        challenge = await server.startRegistration();
      }
      final reply = await register(challenge.options);
      switch (reply.problem) {
        case PasskeyProblem.cancelled:
          return PasskeyResult.cancelled;
        case PasskeyProblem.failed:
          return PasskeyResult.failed;
        case PasskeyProblem.exists:
          // The browser lost its notes but the phone kept the passkey. Which
          // one it is can only be known when there is just one.
          final ids = await server.list();
          await store.save(
            userId,
            PasskeyEnrolment(
              passkeyId: ids.length == 1 ? ids.single : '',
              credentialId: '',
            ),
          );
          return PasskeyResult.done;
        case null:
          final credential = reply.credential!;
          final passkeyId =
              await server.verifyRegistration(challenge.id, credential);
          final credentialId = credential['id'] as String? ?? '';
          await store.save(
            userId,
            PasskeyEnrolment(
              passkeyId: passkeyId,
              credentialId: credentialId,
            ),
          );
          await _moveLock(credentialId);
          return PasskeyResult.done;
      }
    } catch (e) {
      throw _failure(e);
    }
  }

  /// Removes it from the server, then from this phone's notes.
  Future<void> remove(String userId) async {
    try {
      final id = (await store.all())[userId]?.passkeyId ?? '';
      if (id.isNotEmpty) {
        try {
          await server.delete(id);
        } on AuthException catch (e) {
          if (e.statusCode != '404') rethrow; // already removed
        }
      }
      await store.remove(userId);
    } catch (e) {
      throw _failure(e);
    }
  }

  // ── the screen lock ─────────────────────────────────────────────────────

  /// The sign-in passkey in the form the screen lock keeps, so the phone holds
  /// one passkey for both.
  Future<String?> lockCredential(String userId) async {
    final id = (await store.all())[userId]?.credentialId ?? '';
    return id.isEmpty ? null : _standardBase64(id);
  }

  Future<void> _moveLock(String credentialId) async {
    try {
      if (credentialId.isEmpty || await lockStore.passkey() == null) return;
      await lockStore.save(_standardBase64(credentialId));
    } catch (_) {
      // The lock keeps its own passkey, which still opens it.
    }
  }

  static String _standardBase64(String url) =>
      base64.encode(base64Url.decode(base64Url.normalize(url)));

  static bool _isDisabled(AuthException e) => e.code == 'passkey_disabled';

  static AppFailure _failure(Object e) {
    if (e is AuthRetryableFetchException) {
      return AppFailure(AppStrings.needsConnection);
    }
    if (e is AuthException) {
      return AppFailure(
        e.code == 'too_many_passkeys'
            ? AppStrings.passkeyTooMany
            : AppStrings.passkeyFailed,
        code: e.code,
        cause: e,
      );
    }
    return AppFailure.from(e);
  }
}

/// A registration challenge and when it was fetched.
class PasskeyTicket {
  const PasskeyTicket(this.challenge, this.at);

  final PasskeyChallenge challenge;
  final DateTime at;
}
