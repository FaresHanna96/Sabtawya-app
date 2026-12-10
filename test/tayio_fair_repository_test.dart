// معارض الطايو: the server's refusals reach the servant word for word, and a
// spend without a connection says so (recording is never queued offline).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/tayio_fair.dart';
import 'package:sabtawya/data/repositories/tayio_fair_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

http.Response _refuse(http.Request request, String code, String message) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(
          {'code': code, 'message': message, 'details': null, 'hint': null})),
      400,
      request: request,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  late List<http.Request> sent;
  late http.Response Function(http.Request) answer;

  setUp(() {
    sent = [];
    Db.testClient = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        sent.add(request);
        return answer(request);
      }),
    );
  });

  tearDown(() => Db.testClient = null);

  const repo = TayioFairRepository();

  test('recordSpend sends the fair, child and amount', () async {
    answer = (r) => http.Response(jsonEncode('s1'), 200,
        request: r, headers: {'content-type': 'application/json'});
    final id = await repo.recordSpend('f1', 'k1', 20, id: 'mine');
    expect(id, 's1');
    expect(sent.single.url.path, endsWith('/rpc/record_fair_spend'));
    expect(jsonDecode(sent.single.body),
        {'p_fair': 'f1', 'p_child': 'k1', 'p_amount': 20, 'p_id': 'mine'});
  });

  test('who came is counted past the server\'s 1000 rows', () async {
    answer = (r) {
      final from = int.parse(r.url.queryParameters['offset'] ?? '0');
      final size = int.parse(r.url.queryParameters['limit'] ?? '1000');
      final body = [
        for (var i = from; i < 1500 && i < from + size; i++)
          {'fair_id': 'f1', 'child_id': 'k$i'},
      ];
      return http.Response(jsonEncode(body), 200,
          request: r, headers: {'content-type': 'application/json'});
    };
    expect(await repo.cameCounts(yearId: 'y'), {'f1': 1500});
    expect(sent.every((r) => r.url.path.endsWith('/tayio_spends')), isTrue);
  });

  for (final message in [
    'معاه 0 بس',
    'المعرض مش مفتوح',
    'اكتب رقم أكبر من صفر',
    'الفترة دي داخلة في «معرض الصيف» (2026-07-01 ← 2026-07-10)',
  ]) {
    test('shows «$message» as it is', () async {
      answer = (r) => _refuse(r, 'P0001', message);
      await expectLater(
        repo.recordSpend('f1', 'k1', 5, id: 'mine'),
        throwsA(isA<AppFailure>().having((f) => f.message, 'message', message)),
      );
    });
  }

  test('another class: no permission', () async {
    answer = (r) => _refuse(r, '42501', 'مالكش صلاحية تعمل ده');
    await expectLater(
      repo.recordSpend('f1', 'k1', 5, id: 'mine'),
      throwsA(isA<AppFailure>()
          .having((f) => f.message, 'message', AppStrings.noPermission)),
    );
  });

  test('no connection: says recording needs one', () async {
    answer = (_) => throw const SocketException('offline');
    await expectLater(
      repo.recordSpend('f1', 'k1', 5, id: 'mine'),
      throwsA(isA<AppFailure>()
          .having((f) => f.message, 'message', AppStrings.fairNeedsConnection)),
    );
  });

  test('wallet reads the first row', () async {
    answer = (r) => http.Response(
        jsonEncode([
          {'earned': 60, 'spent': 30, 'available': 30}
        ]),
        200,
        request: r,
        headers: {'content-type': 'application/json'});
    final w = await repo.wallet(yearId: 'y', childId: 'k1');
    expect(w?.available, 30);
    expect(jsonDecode(sent.single.body), {'p_year': 'y', 'p_child': 'k1'});
  });

  test('a year with no معرض has no wallet', () async {
    answer = (r) => http.Response('[]', 200,
        request: r, headers: {'content-type': 'application/json'});
    expect(await repo.wallet(yearId: 'y', childId: 'k1'), isNull);
  });

  group('opened again', () {
    final fair = TayioFair(
      id: 'f1',
      yearId: 'y',
      name: 'معرض',
      startsOn: DateTime(2026, 10, 1),
      endsOn: DateTime(2026, 12, 12),
      openDays: [DateTime(2026, 12, 12)],
    );

    Future<Map> reopen(DateTime day, DateTime today) async {
      answer = (r) => http.Response('', 204, request: r);
      await repo.reopenFair(fair, day, today: today);
      return jsonDecode(sent.single.body) as Map;
    }

    test('on another Saturday: the day is added, the period stays', () async {
      expect(await reopen(DateTime(2026, 12, 26), DateTime(2026, 12, 14)), {
        'open_days': ['2026-12-12', '2026-12-26'],
      });
    });

    test('the same day after an early close: the close is cleared', () async {
      expect(await reopen(DateTime(2026, 12, 12), DateTime(2026, 12, 12, 15)), {
        'open_days': ['2026-12-12'],
        'closed_at': null,
      });
    });
  });
}
