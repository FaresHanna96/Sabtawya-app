// The marks page of one competition: it sends only what changed, warns before
// leaving, and never loses what was typed.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/async_section.dart';
import 'package:sabtawya/data/models/competition.dart';
import 'package:sabtawya/data/repositories/competition_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/competitions/competition_detail_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/competition_server.dart' show signedIn;
import 'support/permission_session.dart';

final _paper = Competition(
  id: 'p',
  title: 'لوقا 6',
  weekDate: DateTime(2026, 12, 12),
  maxMark: 10,
  createdBy: 'a',
  createdAt: DateTime(2026, 12, 1),
);

void main() {
  late SupabaseClient client;

  /// The marks on the server: child id to mark.
  late Map<String, int> server;
  late List<http.Request> writes;
  late bool refuse;

  setUp(() async {
    server = {'a': 5, 'b': 6, 'c': 7};
    writes = [];
    refuse = false;
    client = SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient((request) async {
        http.Response answer(Object body, [int status = 200]) =>
            http.Response.bytes(utf8.encode(jsonEncode(body)), status,
                headers: {'content-type': 'application/json; charset=utf-8'},
                request: request);
        if (request.method != 'GET') {
          writes.add(request);
          if (refuse) return answer({'message': 'لأ', 'code': '23514'}, 400);
          if (request.method == 'POST') {
            for (final r in jsonDecode(request.body) as List) {
              server[r['child_id'] as String] = r['mark'] as int;
            }
          } else {
            final ids = request.url.queryParameters['child_id']!;
            server.removeWhere((id, _) => ids.contains(id));
          }
          return answer(<Object>[], 201);
        }
        if (request.url.path.endsWith('/children')) {
          return answer([
            for (final (id, name) in [
              ('a', 'أبانوب'),
              ('b', 'بيشوي'),
              ('c', 'كيرلس'),
              ('d', 'مينا')
            ])
              {'id': id, 'full_name': name, 'class_id': 'c1'},
          ]);
        }
        if (request.url.path.endsWith('/competition_marks')) {
          return answer([
            for (final e in server.entries)
              {
                'id': 'm${e.key}',
                'competition_id': 'p',
                'child_id': e.key,
                'mark': e.value,
              },
          ]);
        }
        return answer(<Object>[]);
      }),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
    await client.auth.setInitialSession(signedIn());
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
      create: (_) => PermissionSession(permissions: const {}),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) =>
                      CompetitionDetailScreen(competition: _paper))),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  /// The mark field in this child's row.
  Finder field(String name) => find.descendant(
      of: find.ancestor(of: find.text(name), matching: find.byType(Row)).first,
      matching: find.byType(TextField));

  String typed(WidgetTester tester, String name) =>
      tester.widget<TextField>(field(name)).controller!.text;

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.save_outlined));
    await tester.pumpAndSettle();
  }

  test('changes go in one request and removals in one more', () async {
    await const CompetitionRepository()
        .saveMarks('p', changed: {'a': 8, 'd': 0}, removed: {'b', 'c'});

    expect(writes.map((w) => w.method), ['POST', 'DELETE']);
    final body = jsonDecode(writes.first.body) as List;
    expect([for (final r in body) (r['child_id'], r['mark'], r['marked_by'])],
        [('a', 8, 'u1'), ('d', 0, 'u1')]);
    expect(writes.first.url.queryParameters['on_conflict'],
        'competition_id,child_id');
    expect(writes.last.url.queryParameters['competition_id'], 'eq.p');
    expect(server, {'a': 8, 'd': 0});
  });

  test('nothing changed sends nothing', () async {
    await const CompetitionRepository()
        .saveMarks('p', changed: const {}, removed: const {});
    expect(writes, isEmpty);
  });

  testWidgets('a child not touched here keeps what someone else saved',
      (tester) async {
    await open(tester);
    server['b'] = 10; // another servant, meanwhile
    await tester.enterText(field('أبانوب'), '8');
    await tester.enterText(field('كيرلس'), '');
    await tester.pump();
    await save(tester);

    final body = jsonDecode(writes.first.body) as List;
    expect([for (final r in body) r['child_id']], ['a']);
    expect(server, {'a': 8, 'b': 10});
    expect(typed(tester, 'بيشوي'), '10');
  });

  testWidgets('the save button counts the changes', (tester) async {
    await open(tester);
    FilledButton button() => tester.widget<FilledButton>(find.ancestor(
        of: find.byIcon(Icons.save_outlined),
        matching: find.bySubtype<FilledButton>()));
    expect(button().onPressed, isNull);

    await tester.enterText(field('أبانوب'), '8');
    await tester.enterText(field('مينا'), '0');
    await tester.pump();
    expect(find.text('حفظ (2)'), findsOneWidget);
    expect(button().onPressed, isNotNull);

    // Back to what was there is not a change.
    await tester.enterText(field('أبانوب'), '5');
    await tester.pump();
    expect(find.text('حفظ (1)'), findsOneWidget);
  });

  testWidgets('leaving with a change asks first', (tester) async {
    await open(tester);
    await tester.enterText(field('أبانوب'), '8');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.unsavedChangesBody), findsOneWidget);
    expect(find.byType(CompetitionDetailScreen), findsOneWidget);
  });

  testWidgets('leaving after saving does not ask', (tester) async {
    await open(tester);
    await tester.enterText(field('أبانوب'), '8');
    await tester.pump();
    await save(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.unsavedChangesBody), findsNothing);
    expect(find.byType(CompetitionDetailScreen), findsNothing);
  });

  testWidgets('a refresh keeps what is typed and brings the rest',
      (tester) async {
    await open(tester);
    await tester.enterText(field('أبانوب'), '8');
    await tester.pump();
    server
      ..['a'] = 6
      ..['b'] = 9;
    await tester
        .state<AsyncSectionState<List<Map<String, dynamic>>>>(
            find.byType(AsyncSection<List<Map<String, dynamic>>>))
        .reload();
    await tester.pumpAndSettle();
    expect(typed(tester, 'أبانوب'), '8');
    expect(typed(tester, 'بيشوي'), '9');
    expect(find.text('حفظ (1)'), findsOneWidget);
  });

  testWidgets('a refused save keeps the typing', (tester) async {
    await open(tester);
    await tester.enterText(field('أبانوب'), '8');
    await tester.pump();
    refuse = true;
    await save(tester);
    expect(find.text('لأ'), findsOneWidget);
    expect(typed(tester, 'أبانوب'), '8');
    expect(find.text('حفظ (1)'), findsOneWidget);
  });

  testWidgets('a mark above the full mark is refused before sending',
      (tester) async {
    await open(tester);
    await tester.enterText(field('أبانوب'), '11');
    await tester.pump();
    await save(tester);
    expect(writes, isEmpty);
    expect(find.textContaining('أبانوب: '), findsOneWidget);
    expect(typed(tester, 'أبانوب'), '11');
  });
}
