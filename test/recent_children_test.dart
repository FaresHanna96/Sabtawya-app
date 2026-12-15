// The search remembers the last five children opened, per person, and lists
// them while the box is empty.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/search/app_search.dart';
import 'package:sabtawya/features/search/recent_children.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('the list', () {
    test('keeps five, newest first, without repeats', () async {
      final recent = RecentChildren.memory();
      for (final id in ['a', 'b', 'c', 'd', 'e', 'f', 'c']) {
        await recent.record(id);
      }
      expect(await recent.ids(), ['c', 'f', 'e', 'd', 'b']);
    });

    test('each person has their own', () async {
      var user = 'one';
      final recent = RecentChildren.memory(userId: () => user);
      await recent.record('a');
      user = 'two';
      expect(await recent.ids(), isEmpty);
      await recent.record('b');
      await recent.clear();
      user = 'one';
      expect(await recent.ids(), ['a']);
    });

    test('signed out keeps nothing', () async {
      final recent = RecentChildren.memory(userId: () => null);
      await recent.record('a');
      expect(await recent.ids(), isEmpty);
    });
  });

  group('under the search box', () {
    late SupabaseClient client;

    setUp(() {
      client = SupabaseClient(
        'https://example.supabase.co',
        'key',
        httpClient: MockClient((request) async {
          final body = request.url.path.endsWith('/children')
              ? [
                  for (final (id, name) in [
                    ('k1', 'مينا عادل'),
                    ('k2', 'كيرلس سامح'),
                  ])
                    {
                      'id': id,
                      'class_id': 'c1',
                      'full_name': name,
                      'gender': 'boy',
                      'is_active': true,
                    },
                ]
              : <Object>[];
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
        postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      Db.testClient = client;
    });

    tearDown(() async {
      Db.testClient = null;
      await client.dispose();
    });

    Future<void> open(WidgetTester tester, RecentChildren recent) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showSearch<void>(
                context: context,
                delegate: AppSearchDelegate(
                  classes: const [],
                  isAdmin: false,
                  recent: recent,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await _settle(tester);
    }

    testWidgets('newest first, and one no longer visible is left out',
        (tester) async {
      final recent = RecentChildren.memory();
      for (final id in ['k1', 'gone', 'k2']) {
        await recent.record(id);
      }
      await open(tester, recent);

      expect(find.text(AppStrings.recentChildren), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('كيرلس سامح')).dy,
        lessThan(tester.getTopLeft(find.text('مينا عادل')).dy),
      );
      expect(find.byType(ListTile), findsNWidgets(2));

      // Typing leaves the list for the results.
      await tester.enterText(find.byType(TextField), 'مينا');
      await _settle(tester);
      expect(find.text(AppStrings.recentChildren), findsNothing);
      expect(find.byType(ListTile), findsOneWidget);
    });

    testWidgets('مسح empties it', (tester) async {
      final recent = RecentChildren.memory();
      await recent.record('k1');
      await open(tester, recent);

      await tester.tap(find.text(AppStrings.recentChildrenClear));
      await _settle(tester);
      expect(find.text('مينا عادل'), findsNothing);
      expect(find.text(AppStrings.recentChildren), findsNothing);
      expect(find.text(AppStrings.searchQuickPages), findsOneWidget);
      expect(await recent.ids(), isEmpty);
    });

    testWidgets('nothing opened yet shows the quick pages', (tester) async {
      await open(tester, RecentChildren.memory());
      expect(find.text(AppStrings.searchQuickPages), findsOneWidget);
      expect(find.text(AppStrings.birthdaysTitle), findsOneWidget);
      expect(find.text(AppStrings.recentChildren), findsNothing);
    });
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
