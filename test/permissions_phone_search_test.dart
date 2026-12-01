// A خادم who sees every class still keeps only their own class's families on
// the phone and in the top search, and «الملتزمين» starts on their class.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/data/services/caller_id_service.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/badges/champions_entry_screen.dart';
import 'package:sabtawya/features/search/app_search.dart';
import 'package:sabtawya/features/search/recent_children.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

Map<String, dynamic> _child(String id, String name, String classId, String m) =>
    {
      'id': id,
      'class_id': classId,
      'full_name': name,
      'gender': 'boy',
      'is_active': true,
      'mother_mobile': m,
    };

ChildStreak _streak(String id, String name, String classId) => ChildStreak(
      childId: id,
      childName: name,
      classId: classId,
      className: classId,
      absentStreak: 0,
      presentStreak: 4,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SupabaseClient client;

  setUp(() {
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final body = request.url.path.endsWith('/children')
            ? [
                _child('k1', 'مينا عادل', 'c1', '01011111111'),
                _child('k2', 'مينا سامي', 'c2', '01022222222'),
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
    CallerIdService.classScope = null;
    Db.testClient = null;
    await client.dispose();
  });

  test('the caller names are the own class only', () async {
    Map<Object?, Object?>? saved;
    const channel = MethodChannel('sabtawya/caller_id');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setNumbers') saved = call.arguments as Map;
      return call.method == 'isEnabled' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    CallerIdService.classScope = {'c1'};
    await CallerIdService.refresh();
    expect(saved!.keys, ['201011111111']);

    CallerIdService.classScope = null;
    await CallerIdService.refresh();
    expect(saved!.length, 2);
  });

  Future<void> search(WidgetTester tester, Set<String>? scope) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showSearch<void>(
              context: context,
              delegate: AppSearchDelegate(
                classes: const [],
                isAdmin: false,
                childScope: scope,
                recent: RecentChildren.memory(),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'مينا');
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('search finds the own class only', (tester) async {
    await search(tester, {'c1'});
    expect(find.text('مينا عادل'), findsOneWidget);
    expect(find.text('مينا سامي'), findsNothing);
  });

  testWidgets('without a limit search finds everyone', (tester) async {
    await search(tester, null);
    expect(find.text('مينا سامي'), findsOneWidget);
  });

  testWidgets('«الملتزمين» opens on the own class', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
      create: (_) => PermissionSession(),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: ChampionsEntryScreen(
          load: () async => ChampionsData(
            classes: [testClass('c1'), testClass('c2')],
            streaks: [
              _streak('k1', 'مينا عادل', 'c1'),
              _streak('k2', 'مينا سامي', 'c2'),
            ],
          ),
        ),
      ),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // A card names the class beside the child.
    expect(find.textContaining('مينا عادل'), findsWidgets);
    expect(find.textContaining('مينا سامي'), findsNothing);
  });
}
