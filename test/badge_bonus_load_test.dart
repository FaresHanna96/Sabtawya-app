// How many requests the reports make for the badges: one, whatever the number
// of classes. Eight at once ran the database past its time limit.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/data/repositories/badge_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _row(String child, String classId, [String? on]) => {
      'child_id': child,
      'class_id': classId,
      'badge': 'streak4',
      'earned_on': on ?? '2026-11-07',
      'progress': 4,
      'target': 4,
    };

void main() {
  late SupabaseClient client;
  late List<http.Request> asked;

  /// Everything the server has, sent at most 1000 rows at a time.
  late List<Map<String, dynamic>> stored;
  var status = 200;

  setUp(() {
    asked = [];
    stored = [];
    status = 200;
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        asked.add(request);
        final q = request.url.queryParameters;
        final from = int.parse(q['offset'] ?? '0');
        final body = status == 200
            ? stored.skip(from).take(1000).toList()
            : {'code': '57014', 'message': 'statement timeout'};
        return http.Response(jsonEncode(body), status,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request);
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

  test('eight classes: one request, only for the badges earned', () async {
    stored = [for (var i = 0; i < 8; i++) _row('k$i', 'c$i')];
    final bonus = await BadgeBonus.load(
        yearId: 'y', classIds: [for (var i = 0; i < 8; i++) 'c$i']);
    expect(asked, hasLength(1));
    expect(jsonDecode(asked.single.body), {'p_year': 'y'});
    expect(asked.single.url.queryParameters['earned_on'], 'not.is.null');
    expect(bonus.failed, isFalse);
    expect([for (var i = 0; i < 8; i++) bonus.year('k$i')], everyElement(10));
  });

  test('some of the classes: the others add nothing', () async {
    stored = [_row('a', 'c1'), _row('b', 'c2'), _row('x', 'c3')];
    final bonus = await BadgeBonus.load(yearId: 'y', classIds: ['c1', 'c2']);
    expect(asked, hasLength(1));
    expect([bonus.year('a'), bonus.year('b'), bonus.year('x')], [10, 10, 0]);
  });

  test('one class asks for that class only', () async {
    stored = [_row('a', 'c1')];
    final bonus = await BadgeBonus.load(yearId: 'y', classIds: ['c1', 'c1']);
    expect(jsonDecode(asked.single.body), {'p_year': 'y', 'p_class': 'c1'});
    expect(bonus.year('a'), 10);
  });

  test('no class asks for nothing', () async {
    final bonus = await BadgeBonus.load(yearId: 'y', classIds: []);
    expect(asked, isEmpty);
    expect(bonus.failed, isFalse);
  });

  test('more than the server sends at once: all of it is read', () async {
    stored = [for (var i = 0; i < 1500; i++) _row('k$i', 'c${i % 2}')];
    final bonus = await BadgeBonus.load(yearId: 'y', classIds: ['c0', 'c1']);
    expect(asked, hasLength(2));
    expect(bonus.year('k1499'), 10);
  });

  test('a failure is said, not hidden', () async {
    status = 500;
    for (final ids in [
      ['c1'],
      ['c1', 'c2'],
    ]) {
      final bonus = await BadgeBonus.load(yearId: 'y', classIds: ids);
      expect(bonus.failed, isTrue);
      expect(bonus.year('a'), 0);
    }
  });
}
