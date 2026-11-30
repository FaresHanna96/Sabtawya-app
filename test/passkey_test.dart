// Signing in with a fingerprint / Face ID (a passkey) on the website: the
// login button, the one-time offer, the settings switch and the screen lock.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/passkey_reply.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/services/passkey_service.dart';
import 'package:sabtawya/features/auth/biometric_widgets.dart';
import 'package:sabtawya/features/auth/login_screen.dart';
import 'package:sabtawya/features/auth/passkey_offer.dart';
import 'package:sabtawya/features/lock/app_lock.dart';
import 'package:sabtawya/features/settings/web_app_tiles.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Store implements PasskeyStore {
  final entries = <String, PasskeyEnrolment>{};
  final askedUsers = <String>{};

  @override
  Future<Map<String, PasskeyEnrolment>> all() async => Map.of(entries);
  @override
  Future<void> save(String userId, PasskeyEnrolment e) async =>
      entries[userId] = e;
  @override
  Future<void> remove(String userId) async => entries.remove(userId);
  @override
  Future<bool> asked(String userId) async => askedUsers.contains(userId);
  @override
  Future<void> markAsked(String userId) async => askedUsers.add(userId);
}

class _Server implements PasskeyServer {
  Object? startError;
  Object? verifyError;
  int signInStarts = 0;
  int registrationStarts = 0;
  final verified = <String>[];
  final deleted = <String>[];
  List<String> registered = <String>[];

  @override
  Future<PasskeyChallenge> startRegistration() async {
    if (startError != null) throw startError!;
    registrationStarts++;
    return PasskeyChallenge('r$registrationStarts', {'challenge': 'x'});
  }

  @override
  Future<String> verifyRegistration(
      String challengeId, Map<String, dynamic> credential) async {
    if (verifyError != null) throw verifyError!;
    verified.add(challengeId);
    return 'server-key';
  }

  @override
  Future<PasskeyChallenge> startSignIn() async {
    if (startError != null) throw startError!;
    signInStarts++;
    return PasskeyChallenge('s$signInStarts', {'challenge': 'x'});
  }

  @override
  Future<String?> verifySignIn(
      String challengeId, Map<String, dynamic> credential) async {
    if (verifyError != null) throw verifyError!;
    verified.add(challengeId);
    return 'u1';
  }

  @override
  Future<List<String>> list() async => registered;

  @override
  Future<void> delete(String passkeyId) async => deleted.add(passkeyId);
}

class _Browser {
  bool supported = true;
  PasskeyReply reply = const PasskeyReply.ok({'id': 'cred'});
  int prompts = 0;

  /// While set, the prompt stays open.
  Completer<void>? hold;

  Future<PasskeyReply> prompt(Map<String, dynamic> options) async {
    prompts++;
    await hold?.future;
    return reply;
  }
}

class _LockStore implements AppLockStore {
  String? id;
  @override
  Future<String?> passkey() async => id;
  @override
  Future<void> save(String value) async => id = value;
  @override
  Future<void> clear() async => id = null;
}

class _Session extends ChangeNotifier implements SessionController {
  int passwordSignIns = 0;

  @override
  Profile? get profile => const Profile(
        id: 'u1',
        fullName: 'خادم',
        role: AppRole.servant,
        isActive: true,
      );

  @override
  String get displayName => 'خادم';

  @override
  Future<void> signIn({required String email, required String password}) async {
    passwordSignIns++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// base64url as the browser gives it, and the same bytes as the lock keeps them.
const _credentialUrl = 'ab-_cQ';
const _credentialStandard = 'ab+/cQ==';

void main() {
  late _Store store;
  late _Server server;
  late _Browser browser;
  late _LockStore lock;
  late DateTime now;
  late PasskeyService passkeys;
  late _Session session;

  PasskeyService service({bool ios = false}) => PasskeyService(
        store: store,
        server: server,
        lockStore: lock,
        web: true,
        ios: ios,
        supportedByBrowser: () async => browser.supported,
        register: browser.prompt,
        assert_: browser.prompt,
        now: () => now,
      );

  setUp(() {
    store = _Store();
    server = _Server();
    browser = _Browser();
    lock = _LockStore();
    now = DateTime(2026, 11, 28, 10);
    session = _Session();
    passkeys = service();
  });

  Widget app(Widget child, {double textScale = 1, bool reduceMotion = false}) =>
      ChangeNotifierProvider<SessionController>.value(
        value: session,
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(textScale),
                disableAnimations: reduceMotion),
            child: Directionality(textDirection: TextDirection.rtl, child: c!),
          ),
          home: child,
        ),
      );

  void enrol({String name = ''}) => store.entries['u1'] = PasskeyEnrolment(
      passkeyId: 'server-key', credentialId: 'cred', name: name);

  group('what the browser answers', () {
    test('a credential, a cancel, an existing one, anything else', () {
      expect(PasskeyReply.parse('{"ok":{"id":"a"}}').credential, {'id': 'a'});
      expect(PasskeyReply.parse('{"error":"cancelled"}').problem,
          PasskeyProblem.cancelled);
      expect(PasskeyReply.parse('{"error":"exists"}').problem,
          PasskeyProblem.exists);
      expect(
          PasskeyReply.parse('{"error":"x"}').problem, PasskeyProblem.failed);
      expect(PasskeyReply.parse('').problem, PasskeyProblem.failed);
    });

    test('pwa.js offers both prompts', () {
      final script = File('web/pwa.js').readAsStringSync();
      expect(script, contains('passkeyRegister'));
      expect(script, contains('passkeyAssert'));
    });
  });

  group('signing in', () {
    test('the challenge is fetched before the tap, and renewed when old',
        () async {
      enrol();
      await passkeys.prepareSignIn();
      expect(server.signInStarts, 1);
      now = now.add(const Duration(minutes: 3));
      await passkeys.signIn();
      expect(server.verified, ['s1']);

      await passkeys.prepareSignIn();
      final fetched = server.signInStarts;
      now = now.add(const Duration(minutes: 5));
      await passkeys.signIn();
      expect(server.signInStarts, greaterThan(fetched));
      expect(server.verified.last, 's${fetched + 1}');
    });

    test('a cancel is silent and sends nothing', () async {
      enrol();
      browser.reply = const PasskeyReply.problem(PasskeyProblem.cancelled);
      expect(await passkeys.signIn(), PasskeyResult.cancelled);
      expect(server.verified, isEmpty);
    });

    test('learns which account the credential opened', () async {
      store.entries['u1'] =
          const PasskeyEnrolment(passkeyId: 'server-key', credentialId: '');
      expect(await passkeys.signIn(), PasskeyResult.done);
      expect(store.entries['u1']!.credentialId, 'cred');
      expect(store.entries['u1']!.passkeyId, 'server-key');
    });

    test('a passkey the server dropped is forgotten', () async {
      enrol();
      server.verifyError =
          const AuthApiException('nope', code: 'webauthn_credential_not_found');
      expect(await passkeys.signIn(), PasskeyResult.gone);
      expect(store.entries, isEmpty);
    });

    test('another passkey of this site (the screen lock) changes nothing',
        () async {
      enrol();
      browser.reply = const PasskeyReply.ok({'id': 'lock-key'});
      server.verifyError =
          const AuthApiException('nope', code: 'webauthn_credential_not_found');
      expect(await passkeys.signIn(), PasskeyResult.notThisOne);
      expect(store.entries, hasLength(1));
    });

    test('offline says it needs a connection', () async {
      enrol();
      server.startError = AuthRetryableFetchException();
      await expectLater(
        passkeys.signIn(),
        throwsA(isA<AppFailure>()
            .having((e) => e.message, 'message', AppStrings.needsConnection)),
      );
    });

    test('hidden without a fingerprint added, or support, or the setting',
        () async {
      expect(await passkeys.prepareSignIn(), isFalse);
      enrol();
      expect(await passkeys.prepareSignIn(), isTrue);
      browser.supported = false;
      expect(await passkeys.prepareSignIn(), isFalse);
      browser.supported = true;
      server.startError =
          const AuthApiException('off', code: 'passkey_disabled');
      passkeys.forgetChallenge();
      expect(await passkeys.prepareSignIn(), isFalse);
      // Offline is not a reason to hide it.
      server.startError = AuthRetryableFetchException();
      expect(await passkeys.prepareSignIn(), isTrue);
    });
  });

  group('the login screen', () {
    Finder big() => find.byType(BiometricButton);

    Future<void> open(WidgetTester tester, {double textScale = 1}) async {
      await tester.pumpWidget(
          app(LoginScreen(passkeys: passkeys), textScale: textScale));
      await tester.pumpAndSettle();
    }

    BiometricState state(WidgetTester tester) =>
        tester.widget<BiometricButton>(big()).state;

    testWidgets('the password form on a phone that has not added one',
        (tester) async {
      await open(tester);
      expect(big(), findsNothing);
      expect(find.text(AppStrings.passkeyLogin), findsNothing);
      expect(find.text(AppStrings.login), findsOneWidget);
      expect(find.text(AppStrings.forgotPassword), findsOneWidget);
    });

    testWidgets('where added: a greeting and one button, no form',
        (tester) async {
      enrol(name: 'مينا');
      await open(tester);
      expect(find.text(AppStrings.passkeyHello('مينا')), findsOneWidget);
      expect(big(), findsOneWidget);
      expect(find.text(AppStrings.passkeyLogin), findsOneWidget);
      expect(find.byType(TextFormField), findsNothing);
    });

    testWidgets('no name when two accounts added one', (tester) async {
      enrol(name: 'مينا');
      store.entries['u2'] = const PasskeyEnrolment(
          passkeyId: 'k', credentialId: 'c2', name: 'مارك');
      await open(tester);
      expect(find.text(AppStrings.passkeyHelloNoName), findsOneWidget);
    });

    testWidgets('no name when it is not known', (tester) async {
      enrol();
      await open(tester);
      expect(find.text(AppStrings.passkeyHelloNoName), findsOneWidget);
    });

    testWidgets('the password is one tap away, and the way back signs in',
        (tester) async {
      enrol();
      await open(tester);
      await tester.tap(find.text(AppStrings.passkeyUsePassword));
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNWidgets(2));
      expect(find.text(AppStrings.forgotPassword), findsOneWidget);
      browser.reply = const PasskeyReply.problem(PasskeyProblem.cancelled);
      final back = find.widgetWithText(OutlinedButton, AppStrings.passkeyLogin);
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(browser.prompts, 1);
      expect(big(), findsOneWidget);
      expect(find.text(AppStrings.passkeyCancelled), findsOneWidget);
    });

    testWidgets('shows waiting, then done', (tester) async {
      enrol();
      browser.hold = Completer<void>();
      await open(tester);
      await tester.tap(big());
      await tester.pump();
      expect(state(tester), BiometricState.waiting);
      expect(find.text(AppStrings.passkeyWaiting), findsOneWidget);
      browser.hold!.complete();
      await tester.pumpAndSettle();
      expect(state(tester), BiometricState.done);
      expect(find.text(AppStrings.passkeyDone), findsOneWidget);
      expect(server.verified, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('offline shows the reason under the button', (tester) async {
      enrol();
      server.startError = AuthRetryableFetchException();
      await open(tester);
      await tester.tap(big());
      await tester.pumpAndSettle();
      expect(state(tester), BiometricState.problem);
      expect(find.text(AppStrings.needsConnection), findsOneWidget);
    });

    testWidgets('a dropped passkey opens the password form and says why',
        (tester) async {
      enrol();
      server.verifyError =
          const AuthApiException('nope', code: 'webauthn_credential_not_found');
      await open(tester);
      await tester.tap(big());
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyGone), findsOneWidget);
      expect(big(), findsNothing);
      expect(find.text(AppStrings.passkeyLogin), findsNothing);
      expect(find.byType(TextFormField), findsNWidgets(2));
    });

    testWidgets('passkeys off on the server: the password form',
        (tester) async {
      enrol();
      server.startError =
          const AuthApiException('off', code: 'passkey_disabled');
      await open(tester);
      expect(big(), findsNothing);
      expect(find.byType(TextFormField), findsNWidgets(2));
    });

    testWidgets('an iPhone speaks of the face', (tester) async {
      passkeys = service(ios: true);
      enrol();
      await open(tester);
      expect(find.text(AppStrings.passkeyLoginFace), findsOneWidget);
      expect(find.byIcon(const BiometricLook(ios: true).icon), findsOneWidget);
      expect(find.byIcon(Icons.fingerprint_rounded), findsNothing);
    });

    testWidgets('the password form signs in', (tester) async {
      await open(tester);
      await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
      await tester.enterText(find.byType(TextFormField).last, 'test-only');
      await tester.ensureVisible(find.text(AppStrings.login));
      await tester.tap(find.text(AppStrings.login));
      await tester.pumpAndSettle();
      expect(session.passwordSignIns, 1);
    });

    testWidgets('fits a small phone with large text, both ways',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      enrol(name: 'عبد المسيح');
      browser.reply = const PasskeyReply.problem(PasskeyProblem.cancelled);
      await open(tester, textScale: 1.6);
      await tester.ensureVisible(big());
      await tester.pumpAndSettle();
      await tester.tap(big());
      await tester.pumpAndSettle();
      expect(browser.prompts, 1);
      await tester.ensureVisible(find.text(AppStrings.passkeyUsePassword));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.passkeyUsePassword));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('with reduced motion the button has no rings', (tester) async {
      Finder rings() => find.byKey(BiometricButton.ringsKey);
      enrol();
      await tester.pumpWidget(app(LoginScreen(passkeys: passkeys)));
      await tester.pump();
      await tester.pump();
      expect(rings(), findsOneWidget);
      await tester.pumpAndSettle();
      expect(rings(), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester
          .pumpWidget(app(LoginScreen(passkeys: passkeys), reduceMotion: true));
      await tester.pump();
      await tester.pump();
      expect(big(), findsOneWidget);
      expect(rings(), findsNothing);
    });
  });

  group('the first name kept for the greeting', () {
    test('the first word, or two for a joined name', () {
      expect(PasskeyService.firstName('  مينا  سمير '), 'مينا');
      expect(PasskeyService.firstName('عبد المسيح فوزي'), 'عبد المسيح');
      expect(PasskeyService.firstName('ماري جرجس'), 'ماري جرجس');
      expect(PasskeyService.firstName(''), '');
    });

    test('is saved only where a fingerprint was added', () async {
      await passkeys.rememberName('u1', 'مينا سمير');
      expect(store.entries, isEmpty);
      enrol();
      await passkeys.rememberName('u1', 'مينا سمير');
      expect(store.entries['u1']!.name, 'مينا');
      expect(store.entries['u1']!.passkeyId, 'server-key');
    });

    test('stays after signing in with it', () async {
      enrol(name: 'مينا');
      await passkeys.signIn();
      expect(store.entries['u1']!.name, 'مينا');
    });
  });

  group('the offer sheet', () {
    Future<void> open(WidgetTester tester, {double textScale = 1}) async {
      await tester.pumpWidget(app(
          Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => offerPasskey(context, passkeys: passkeys),
                child: const Text('go'),
              ),
            ),
          ),
          textScale: textScale));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
    }

    testWidgets('someone already signed in is asked once, and never again',
        (tester) async {
      await open(tester);
      expect(find.text(AppStrings.passkeySheetTitle), findsOneWidget);
      expect(find.text(AppStrings.passkeyBenefitNoPassword), findsOneWidget);
      await tester.tap(find.text(AppStrings.passkeyOfferYes));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyAdded), findsOneWidget);
      expect(store.entries['u1']!.passkeyId, 'server-key');
      expect(store.entries['u1']!.name, 'خادم');
      await tester.tap(find.text(AppStrings.passkeySheetClose));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyAdded), findsNothing);

      store.entries.clear();
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeySheetTitle), findsNothing);
    });

    testWidgets('a failure stays in the sheet and can be tried again',
        (tester) async {
      browser.reply = const PasskeyReply.problem(PasskeyProblem.failed);
      await open(tester);
      await tester.tap(find.text(AppStrings.passkeyOfferYes));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyFailed), findsOneWidget);
      browser.reply = const PasskeyReply.ok({'id': 'cred'});
      await tester.tap(find.text(AppStrings.passkeyRetry));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyAdded), findsOneWidget);
      expect(server.registrationStarts, 2);
    });

    testWidgets('«مش دلوقتي» adds nothing', (tester) async {
      await open(tester);
      await tester.tap(find.text(AppStrings.passkeyOfferNo));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeySheetTitle), findsNothing);
      expect(browser.prompts, 0);
      expect(store.entries, isEmpty);
      expect(store.askedUsers, {'u1'});
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await open(tester, textScale: 1.6);
      await tester.ensureVisible(find.text(AppStrings.passkeyOfferNo));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.passkeyOfferNo));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('offline: asked at a later opening instead', (tester) async {
      server.startError = AuthRetryableFetchException();
      await open(tester);
      expect(find.text(AppStrings.passkeySheetTitle), findsNothing);
      expect(store.askedUsers, isEmpty);
      server.startError = null;
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeySheetTitle), findsOneWidget);
    });

    testWidgets('not when passkeys are off on the project', (tester) async {
      server.startError =
          const AuthApiException('off', code: 'passkey_disabled');
      await open(tester);
      expect(find.text(AppStrings.passkeySheetTitle), findsNothing);
      expect(store.askedUsers, isEmpty);
    });

    testWidgets('not when already added, but the name is kept', (tester) async {
      enrol();
      await open(tester);
      expect(find.text(AppStrings.passkeySheetTitle), findsNothing);
      expect(store.entries['u1']!.name, 'خادم');
    });
  });

  group('the security group in Settings', () {
    Future<void> show(WidgetTester tester) async {
      await tester.pumpWidget(app(Scaffold(
        body: SecurityGroup(
          web: true,
          passkeys: passkeys,
          title: const Text(AppStrings.securityGroup),
        ),
      )));
      await tester.pumpAndSettle();
    }

    testWidgets('both rows, each with its own icon', (tester) async {
      await show(tester);
      expect(find.text(AppStrings.securityGroup), findsOneWidget);
      expect(find.byType(SwitchListTile), findsNWidgets(2));
      expect(find.byIcon(Icons.fingerprint_rounded), findsOneWidget);
      expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    });

    testWidgets('nothing at all where the browser has no fingerprint',
        (tester) async {
      browser.supported = false;
      await show(tester);
      expect(find.text(AppStrings.securityGroup), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
    });

    testWidgets('an added fingerprint says so', (tester) async {
      await tester.pumpWidget(
          app(Scaffold(body: PasskeySignInTile(passkeys: passkeys))));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyOn), findsNothing);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.passkeyOn), findsOneWidget);
      expect(store.entries['u1']!.name, 'خادم');
    });
  });

  group('the settings switch', () {
    Future<void> show(WidgetTester tester) async {
      await tester.pumpWidget(
          app(Scaffold(body: PasskeySignInTile(passkeys: passkeys))));
      await tester.pumpAndSettle();
    }

    bool isOn(WidgetTester tester) =>
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value;

    testWidgets('adds the fingerprint and removes it from the server',
        (tester) async {
      await show(tester);
      expect(isOn(tester), isFalse);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
      expect(store.entries['u1']!.credentialId, 'cred');
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(isOn(tester), isFalse);
      expect(server.deleted, ['server-key']);
      expect(store.entries, isEmpty);
    });

    testWidgets('a cancel leaves it off', (tester) async {
      browser.reply = const PasskeyReply.problem(PasskeyProblem.cancelled);
      await show(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(isOn(tester), isFalse);
      expect(find.text(AppStrings.appLockNotChanged), findsOneWidget);
    });

    testWidgets('one the phone already has counts as added', (tester) async {
      browser.reply = const PasskeyReply.problem(PasskeyProblem.exists);
      server.registered = ['old-key'];
      await show(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(isOn(tester), isTrue);
      expect(store.entries['u1']!.passkeyId, 'old-key');
    });

    testWidgets('with several on the server, removing deletes none of them',
        (tester) async {
      browser.reply = const PasskeyReply.problem(PasskeyProblem.exists);
      server.registered = ['phone', 'laptop'];
      await show(tester);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(server.deleted, isEmpty);
      expect(store.entries, isEmpty);
    });

    testWidgets('no row when passkeys are off or unsupported', (tester) async {
      server.startError =
          const AuthApiException('off', code: 'passkey_disabled');
      await show(tester);
      expect(find.byType(SwitchListTile), findsNothing);

      server.startError = null;
      browser.supported = false;
      await tester.pumpWidget(const SizedBox());
      await show(tester);
      expect(find.byType(SwitchListTile), findsNothing);
    });
  });

  group('with the screen lock', () {
    test('a lock already on moves to the sign-in passkey', () async {
      lock.id = 'old-lock';
      browser.reply = const PasskeyReply.ok({'id': _credentialUrl});
      final ticket = await passkeys.prepareEnrol();
      await passkeys.enrol('u1', ticket!);
      expect(lock.id, _credentialStandard);
    });

    test('a lock that is off stays off', () async {
      final ticket = await passkeys.prepareEnrol();
      await passkeys.enrol('u1', ticket!);
      expect(lock.id, isNull);
    });

    Future<List<String>> turnLockOn(WidgetTester tester) async {
      final created = <String>[];
      await tester.pumpWidget(app(Scaffold(
        body: AppLockTile(
          web: true,
          store: lock,
          passkeys: passkeys,
          supported: () async => true,
          create: (name) async {
            created.add(name);
            return 'new';
          },
          check: (_) async => true,
        ),
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      return created;
    }

    testWidgets('turning it on reuses the sign-in passkey', (tester) async {
      store.entries['u1'] = const PasskeyEnrolment(
          passkeyId: 'server-key', credentialId: _credentialUrl);
      final created = await turnLockOn(tester);
      expect(created, isEmpty);
      expect(lock.id, _credentialStandard);
    });

    testWidgets('without one, its own passkey is named as the lock\'s',
        (tester) async {
      final created = await turnLockOn(tester);
      expect(created.single, contains(AppStrings.appLockPasskeyName));
      expect(lock.id, 'new');
    });
  });
}
