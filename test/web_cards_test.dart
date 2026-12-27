import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/push_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/home/web_cards.dart';
import 'package:sabtawya/features/settings/notifications_tile.dart';
import 'package:sabtawya/features/settings/push_diagnostics_screen.dart';

class _Store implements InstallCardStore {
  _Store([this.isClosed = false]);

  bool isClosed;

  @override
  Future<bool> closed() async => isClosed;

  @override
  Future<void> close() async => isClosed = true;
}

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Column(children: [child])),
      ),
    );

void main() {
  test('a phone does not zoom in by itself when a field is opened', () {
    final page = File('web/index.html').readAsStringSync();
    // After Flutter has written its own tag, which allows a zoom of 5.
    expect(
      page,
      matches(RegExp(r"addEventListener\('flutter-first-frame'[^}]*"
          r'meta\[name="viewport"\][^}]*maximum-scale=1\.0')),
    );
  });

  group('an iPhone in a Safari tab', () {
    testWidgets('is told how to add the app, not offered notifications',
        (tester) async {
      await tester.pumpWidget(_app(WebCards(
        web: true,
        ios: true,
        installed: false,
        store: _Store(),
        permission: ValueNotifier(PushPermission.notAsked),
      )));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.installTitle), findsOneWidget);
      expect(find.text(AppStrings.enableNotifications), findsNothing);
    });

    testWidgets('closing the card is remembered', (tester) async {
      final store = _Store();
      await tester.pumpWidget(_app(
          WebCards(web: true, ios: true, installed: false, store: store)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppStrings.close));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.installTitle), findsNothing);
      expect(store.isClosed, isTrue);
    });

    testWidgets('a closed card stays closed', (tester) async {
      await tester.pumpWidget(_app(WebCards(
          web: true, ios: true, installed: false, store: _Store(true))));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.installTitle), findsNothing);
    });
  });

  group('notifications on the website', () {
    testWidgets('the tap asks, and the card leaves once allowed',
        (tester) async {
      final permission = ValueNotifier(PushPermission.notAsked);
      var asked = 0;
      await tester.pumpWidget(_app(WebCards(
        web: true,
        ios: true,
        installed: true,
        permission: permission,
        enable: () async {
          asked++;
          permission.value = PushPermission.granted;
        },
      )));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.installTitle), findsNothing);
      expect(asked, 0);
      await tester.tap(
          find.widgetWithText(FilledButton, AppStrings.enableNotifications));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.text(AppStrings.notificationsOn), findsOneWidget);
    });

    testWidgets('no card when allowed, refused or unsupported', (tester) async {
      for (final state in [
        PushPermission.granted,
        PushPermission.denied,
        PushPermission.unknown,
      ]) {
        await tester.pumpWidget(_app(WebCards(
          key: ValueKey(state),
          web: true,
          ios: false,
          installed: false,
          store: _Store(),
          permission: ValueNotifier(state),
        )));
        await tester.pumpAndSettle();
        expect(find.byType(FilledButton), findsNothing, reason: '$state');
      }
    });

    testWidgets('the phone app shows neither card nor row', (tester) async {
      await tester.pumpWidget(_app(Column(children: [
        WebCards(
            web: false,
            permission: ValueNotifier(PushPermission.notAsked)),
        NotificationsTile(
            web: false,
            permission: ValueNotifier(PushPermission.notAsked)),
      ])));
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('the settings row says the state', (tester) async {
      final permission = ValueNotifier(PushPermission.granted);
      await tester.pumpWidget(
          _app(NotificationsTile(web: true, permission: permission)));
      expect(find.text(AppStrings.notificationsPillOn), findsOneWidget);
      permission.value = PushPermission.denied;
      await tester.pump();
      expect(find.text(AppStrings.notificationsPillOff), findsOneWidget);
      permission.value = PushPermission.unknown;
      await tester.pump();
      expect(find.text(AppStrings.notificationsPillNone), findsOneWidget);
    });

    testWidgets('the diagnostics open from the notifications sheet',
        (tester) async {
      await tester.pumpWidget(_app(NotificationsTile(
          web: true, permission: ValueNotifier(PushPermission.granted))));
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.notificationsOn), findsOneWidget);
      await tester.tap(find.text(AppStrings.notificationsDiagnostics));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PushDiagnosticsScreen), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('the settings row asks only while not asked, then explains',
        (tester) async {
      final permission = ValueNotifier(PushPermission.notAsked);
      var asked = 0;
      await tester.pumpWidget(_app(NotificationsTile(
        web: true,
        permission: permission,
        enable: () async {
          asked++;
          permission.value = PushPermission.denied;
        },
      )));
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.text(AppStrings.notificationsBlockedTitle), findsOneWidget);
      for (final step in AppStrings.notificationsStepsBrowser) {
        expect(find.text(step), findsOneWidget);
      }
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.notificationsBlockedTitle), findsNothing);
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(asked, 1);
      expect(find.text(AppStrings.notificationsBlockedTitle), findsOneWidget);
    });
  });

  group('offline opening', () {
    String read(String path) => File(path).readAsStringSync();

    test('the page registers our worker, and not Flutter\'s', () {
      expect(read('web/index.html'), contains("register('app-sw.js')"));
      expect(read('web/flutter_bootstrap.js'),
          isNot(contains('serviceWorkerSettings')));
    });

    test('the worker never saves the update check or the downloads', () {
      final live = RegExp(r'(version\.json|\.apk|apk\.html|stats\.html)$');
      expect(read('web/app-sw.js'), contains(live.pattern));
      for (final path in [
        '/version.json',
        '/sabtawya.apk',
        '/apk.html',
        '/stats.html'
      ]) {
        expect(live.hasMatch(path), isTrue, reason: path);
      }
      expect(live.hasMatch('/main.dart.js'), isFalse);
    });

    test('both builds take the drawing engine from our site', () {
      for (final script in ['build_web.ps1', 'build_dev.ps1']) {
        expect(read(script), contains('--no-web-resources-cdn'));
      }
    });

    test('leaving the stats page keeps the admin signed in to the app', () {
      final page = read('web/stats.html');
      final calls = RegExp(r'signOut\([^)]*\)').allMatches(page);
      expect(calls.map((m) => m[0]), ["signOut({scope: 'local'})"]);
      expect(page, contains('integrity="sha256-'));
    });

    test('the download page counts a phone once for each version', () {
      final page = read('web/apk.html');
      expect(page, contains("if (first('apk_page')) log('apk_page');"));
      expect(page, contains("if (!first('apk_download')) return false;"));
      expect(RegExp(r"log\('apk_").allMatches(page), hasLength(2));
    });
  });
}
