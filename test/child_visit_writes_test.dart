// What reaches the server when a child is edited or followed up: an edit never
// touches the last visits, a follow-up never touches anything else, and a
// note written by hand is not lost to an automatic one.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/repositories/child_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/children/follow_up_call.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _child = Child(
  id: 'k1',
  classId: 'c1',
  fullName: 'مينا عادل',
  gender: Gender.boy,
  isActive: true,
  motherMobile: '01000000000',
);

void main() {
  late SupabaseClient client;

  /// The columns of each PATCH, by table.
  late List<(String, Map<String, dynamic>)> patches;
  late List<Map<String, dynamic>> inserts;

  /// The caller's entry for today, when there is one.
  Map<String, dynamic>? entry;

  setUp(() async {
    patches = [];
    inserts = [];
    entry = null;
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final table = request.url.pathSegments.last;
        final one = (request.headers['Accept'] ?? '').contains('object');
        Object? body = <Object>[];
        if (request.method == 'PATCH') {
          final sent = jsonDecode(request.body) as Map<String, dynamic>;
          patches.add((table, sent));
          body = [
            {
              'id': 'k1',
              'class_id': 'c1',
              'full_name': 'مينا عادل',
              'gender': 'boy',
              'is_active': true,
            },
          ];
        } else if (request.method == 'POST') {
          inserts.add(jsonDecode(request.body) as Map<String, dynamic>);
        } else if (table == 'child_visit_logs' && entry != null) {
          body = [entry];
        }
        if (one) body = (body as List).isEmpty ? null : body.first;
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request);
      }),
      postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
    await client.auth.recoverSession(_signedIn());
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  Map<String, dynamic> todays(String? notes) {
    final d = DateTime.now();
    return {
      'id': 'v1',
      'child_id': 'k1',
      'visit_type': 'phone',
      'visit_date': '${d.year}-${'${d.month}'.padLeft(2, '0')}-'
          '${'${d.day}'.padLeft(2, '0')}',
      'notes': notes,
      'recorded_by': 'u1',
      'created_at': d.toIso8601String(),
    };
  }

  test('editing a child leaves the last call and visit alone', () async {
    await const ChildRepository().update(_child);
    final (table, sent) = patches.single;
    expect(table, 'children');
    expect(sent, containsPair('mother_mobile', '01000000000'));
    expect(sent.keys.where((k) => k.startsWith('last_')), isEmpty);
  });

  test('a follow-up writes only its own two columns', () async {
    await const ChildRepository().setLastVisit(
      childId: 'k1',
      remote: true,
      date: DateTime(2026, 12, 5),
      notes: 'رد بابا',
    );
    await const ChildRepository()
        .setLastVisit(childId: 'k1', remote: false, date: null, notes: null);
    expect(patches[0].$2, {
      'last_phone_visit_date': '2026-12-05',
      'last_phone_visit_notes': 'رد بابا',
    });
    expect(patches[1].$2,
        {'last_home_visit_date': null, 'last_home_visit_notes': null});
  });

  group('a second follow-up on the same day', () {
    Future<String?> record(String? notes, {bool automatic = false}) =>
        const ChildRepository().recordVisitLog(
          childId: 'k1',
          visitType: 'phone',
          visitDate: DateTime.now(),
          notes: notes,
          automatic: automatic,
        );

    test('without a note keeps the first note', () async {
      entry = todays('الولد كان تعبان');
      expect(await record(null), 'الولد كان تعبان');
      expect(patches, isEmpty);
      expect(inserts, isEmpty);
    });

    test('with an automatic note keeps the first note', () async {
      entry = todays('الولد كان تعبان');
      expect(await record('افتقاد', automatic: true), 'الولد كان تعبان');
      expect(patches, isEmpty);
    });

    test('with a written note corrects it', () async {
      entry = todays('افتقاد');
      expect(await record('الولد كان تعبان'), 'الولد كان تعبان');
      expect(patches.single.$2, {'notes': 'الولد كان تعبان'});
    });

    test('an entry with no note takes the automatic one', () async {
      entry = todays(null);
      expect(await record('افتقاد', automatic: true), 'افتقاد');
      expect(patches.single.$2, {'notes': 'افتقاد'});
    });
  });

  testWidgets('one tap on «سجّل افتقاد» sends no stale details or note',
      (tester) async {
    entry = todays('الولد كان تعبان');
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                logFollowUp(context, childId: 'k1', childName: 'مينا'),
            child: const Text('log'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('log'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.followUpPhone));
    await tester.pumpAndSettle();

    final (table, sent) = patches.single;
    expect(table, 'children');
    expect(sent.keys, ['last_phone_visit_date', 'last_phone_visit_notes']);
    expect(sent['last_phone_visit_notes'], 'الولد كان تعبان');
    await tester.pump(const Duration(seconds: 60));
  });
}

String _signedIn() {
  final exp =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
          1000;
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return jsonEncode({
    'access_token':
        '${part({'alg': 'HS256', 'typ': 'JWT'})}.${part({'exp': exp})}.c2ln',
    'token_type': 'bearer',
    'expires_in': 3600,
    'refresh_token': 'r',
    'user': {
      'id': 'u1',
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
    },
  });
}
