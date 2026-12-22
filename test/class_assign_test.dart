// Moving a servant to another class is one request: it is done or it is not,
// and never leaves them with no class.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabtawya/data/repositories/class_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('assigning a servant is a single database call', () async {
    final calls = <(String, String, String)>[];
    final client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        calls.add((request.method, request.url.path, request.body));
        return http.Response('', 204, request: request);
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
    addTearDown(() async {
      Db.testClient = null;
      await client.dispose();
    });

    await const ClassRepository().assignServant(classId: 'c2', servantId: 's1');

    final (method, path, body) = calls.single;
    expect(method, 'POST');
    expect(path, endsWith('/rpc/assign_servant'));
    expect(jsonDecode(body), {'p_class_id': 'c2', 'p_servant_id': 's1'});
  });
}
