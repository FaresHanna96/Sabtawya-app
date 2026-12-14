// «أول مرة يحضر، اتصل بأهله» in the bell: its own button writes the follow-up
// down for that child, as the absence alert's does.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/notifications/notifications_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

void main() {
  final logs = <Map<String, dynamic>>[];
  late SupabaseClient client;

  // Outside the test body: the client's own shutdown does not finish on a
  // widget test's fake clock.
  setUp(() {
    logs.clear();
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = request.url.path;
        Object body = <Object>[];
        if (path.endsWith('/notifications') && request.method == 'GET') {
          body = [
            {
              'id': 'n1',
              'kind': 'first_visit',
              'title': 'أول مرة يحضر، اتصل بأهله',
              'body': 'كيرلس سامح (فصل خامسة بنين)',
              'created_at': '2026-11-28T12:00:00Z',
              'ref_id': 'c1',
              'child_id': 'k1',
            },
          ];
        } else if (path.endsWith('/child_visit_logs') &&
            request.method == 'POST') {
          final sent = jsonDecode(request.body);
          logs.add(Map<String, dynamic>.from(
              sent is List ? sent.single as Map : sent as Map));
        }
        // The child itself is read as one row; none is fine here.
        final one = (request.headers['Accept'] ?? '').contains('object');
        return http.Response.bytes(
          utf8.encode(jsonEncode(one ? null : body)),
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

  testWidgets('the button logs a follow-up for that child', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
      create: (_) => SessionController(auth: const _NoAuth()),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: const NotificationsScreen(),
      ),
    ));
    await _settle(tester);

    await tester.tap(find.text(AppStrings.logCall));
    await _settle(tester);
    expect(find.text('${AppStrings.followUpHow} كيرلس سامح'), findsOneWidget);

    await tester.tap(find.text(AppStrings.followUpPhone));
    await _settle(tester);
    expect(logs.single['child_id'], 'k1');
    expect(logs.single['visit_type'], 'phone');
    expect(logs.single['notes'], AppStrings.firstVisitNote);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  });

  testWidgets('a WhatsApp follow-up is logged as WhatsApp', (tester) async {
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
      create: (_) => SessionController(auth: const _NoAuth()),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: const NotificationsScreen(),
      ),
    ));
    await _settle(tester);

    await tester.tap(find.text(AppStrings.logCall));
    await _settle(tester);
    await tester.tap(find.text(AppStrings.followUpWhatsApp));
    await _settle(tester);
    expect(logs.single['child_id'], 'k1');
    expect(logs.single['visit_type'], 'whatsapp');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
