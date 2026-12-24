// A connection that accepts a request and then goes quiet: reads fall back to
// the kept copy and writes go to the queue, instead of spinning forever.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/core/services/offline_http_client.dart';
import 'package:sabtawya/core/services/offline_store.dart';
import 'package:sabtawya/core/services/sync_service.dart';

const _base = 'https://example.supabase.co/rest/v1';
const _short = Duration(milliseconds: 60);

/// The headers came, then nothing.
http.StreamedResponse _headersOnly() =>
    http.StreamedResponse(StreamController<List<int>>().stream, 200,
        headers: {'content-type': 'application/json'});

void main() {
  late Directory dir;
  late Future<http.StreamedResponse> Function(http.BaseRequest request) answer;

  OfflineHttpClient makeClient() => OfflineHttpClient(
        MockClient.streaming((request, _) => answer(request)),
        const OfflineTimeouts(
            read: _short, firstRead: _short, write: _short, upload: _short),
      );

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('stall_test');
    Hive.init(dir.path);
    await OfflineStore.init();
  });

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  http.StreamedResponse rows() =>
      http.StreamedResponse(Stream.value(utf8.encode('[{"id":"a"}]')), 200,
          headers: {'content-type': 'application/json'});

  test('a read whose body never comes shows the kept copy', () async {
    final client = makeClient();
    answer = (_) async => rows();
    await client.get(Uri.parse('$_base/children'));

    answer = (_) async => _headersOnly();
    final kept = await client
        .get(Uri.parse('$_base/children'))
        .timeout(const Duration(seconds: 2));
    expect(kept.body, '[{"id":"a"}]');
  });

  test('a slow body that keeps coming is read to the end', () async {
    final client = makeClient();
    answer = (_) async => http.StreamedResponse(
        Stream.periodic(const Duration(milliseconds: 30), (i) => i).take(5).map(
            (i) => utf8.encode(i == 0 ? '[$i' : (i == 4 ? ',$i]' : ',$i'))),
        200);
    final r = await client.get(Uri.parse('$_base/children'));
    expect(r.body, '[0,1,2,3,4]');
  });

  for (final (name, quiet) in [
    (
      'no answer',
      (http.BaseRequest _) => Completer<http.StreamedResponse>().future
    ),
    ('an answer cut short', (http.BaseRequest _) async => _headersOnly()),
  ]) {
    test('a save with $name goes to the queue', () async {
      answer = quiet;
      final r = await makeClient()
          .post(Uri.parse('$_base/event_payments'),
              headers: {'content-type': 'application/json'},
              body: jsonEncode({'amount': 5}))
          .timeout(const Duration(seconds: 2));
      expect(r.statusCode, 201);
      expect(OfflineStore.pendingWrites().single.label, 'event_payments');
    });
  }

  test('a save given up on is called off, so it cannot land later', () async {
    Future<void>? calledOff;
    answer = (request) {
      calledOff = (request as http.Abortable).abortTrigger;
      return Completer<http.StreamedResponse>().future;
    };
    await makeClient().patch(Uri.parse('$_base/children?id=eq.a'), body: '{}');
    await calledOff!.timeout(const Duration(seconds: 1));
  });

  test('every plain insert carries an id, so sending it twice saves it once',
      () async {
    final sent = <Map<String, dynamic>>[];
    answer = (request) async {
      sent.add(
          jsonDecode((request as http.Request).body) as Map<String, dynamic>);
      return http.StreamedResponse(const Stream.empty(), 201);
    };
    for (final table in [
      'event_responsibility_items',
      'event_prep_photos',
      'event_prep_aids',
    ]) {
      await makeClient().post(Uri.parse('$_base/$table'),
          headers: {'content-type': 'application/json'}, body: '{"a":1}');
    }
    expect(sent.map((r) => r['id']), everyElement(isNotNull));
  });

  test('sending the queue gives up on a quiet connection too', () async {
    await OfflineStore.enqueue(QueuedRequest(
      id: OfflineStore.nextId(),
      method: 'POST',
      url: '$_base/children',
      headers: const {},
      bodyBase64: '',
      label: 'children',
      createdAt: DateTime.now(),
    ));
    final sync = SyncService(
      client: MockClient.streaming((_, __) async => _headersOnly()),
      userId: () => 'u',
      accessToken: () => 't',
      autoStart: false,
      timeouts: const OfflineTimeouts(write: _short, upload: _short),
    );
    await sync.flush().timeout(const Duration(seconds: 2));
    expect(sync.syncing, isFalse);
    expect(OfflineStore.pendingCount(), 1);
  });
}
