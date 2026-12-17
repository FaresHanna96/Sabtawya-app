// What a تحضير file is stored as and downloaded as.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/data/services/photo_service.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/servant_activities/prep_files.dart';
import 'package:sabtawya/features/servant_activities/prep_review_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The characters Supabase storage allows in a key; anything else, Arabic
/// included, is refused as «Invalid key».
final _validKey = RegExp(r"^[A-Za-z0-9_/!\-.*'() &$@=;:+,?]+$");

final _saturday = DateTime(2026, 12, 19);

void main() {
  late SupabaseClient client;
  late Set<String> stored;

  setUp(() {
    stored = {};
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async {
        final path = Uri.decodeComponent(request.url.path);
        http.Response reply(Object body, [int status = 200]) => http.Response(
              jsonEncode(body),
              status,
              headers: {'content-type': 'application/json; charset=utf-8'},
              request: request,
            );
        if (path.contains('/object/sign/')) {
          final key = path.split('/object/sign/').last;
          return reply({'signedURL': '/object/sign/$key?token=t'});
        }
        final key = path.split('/object/servant-submissions/').last;
        if (!_validKey.hasMatch(key)) {
          return reply({
            'statusCode': '400',
            'error': 'InvalidKey',
            'message': 'Invalid key: $key'
          }, 400);
        }
        if (!stored.add(key)) {
          return reply({
            'statusCode': '409',
            'error': 'Duplicate',
            'message': 'The resource already exists',
          }, 409);
        }
        return reply({'Key': 'servant-submissions/$key', 'Id': 'i'});
      }),
    );
    Db.testClient = client;
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  Future<String> upload() => PhotoService.upload(
        bucket: Db.bucketServantSubmissions,
        ownerId: 'p1',
        file: XFile.fromData(
          Uint8List.fromList('%PDF-1.4 x'.codeUnits),
          name: 'scan.pdf',
        ),
        baseName: prepFileKey(_saturday),
      );

  test('storage keeps the dated name, numbered when it is taken', () async {
    expect(await upload(), 'p1/tahdir-2026-12-19.pdf');
    expect(await upload(), 'p1/tahdir-2026-12-19-2.pdf');
  });

  test('an event prep without a due date still gets a valid name', () {
    expect(prepFileKey(null), 'tahdir');
    expect(_validKey.hasMatch(prepFileKey(null)), isTrue);
  });

  test('the download says whose prep it is and for which Saturday', () {
    String name(String servant, {int index = 0, int count = 1}) =>
        prepDownloadName(
          servantName: servant,
          day: _saturday,
          // An older file, stored under a number only.
          storagePath: 'p1/17973498501060.pdf',
          index: index,
          count: count,
        );
    expect(name('مينا جورج'), 'تحضير مينا جورج 2026-12-19.pdf');
    expect(name('Mina George'), 'تحضير Mina George 2026-12-19.pdf');
    expect(name('مينا جورج', index: 1, count: 2),
        'تحضير مينا جورج 2026-12-19 (2).pdf');
    // Nothing a phone or Windows refuses in a file name.
    expect(name(r' مينا / "جورج"\ '), 'تحضير مينا جورج 2026-12-19.pdf');
    expect(name(''), 'تحضير 2026-12-19.pdf');
  });

  test('the link keeps its token and carries the name', () {
    final uri = prepDownloadUri('https://x.co/f.pdf?token=a', 'تحضير & 1.pdf');
    expect(uri.queryParameters, {'token': 'a', 'download': 'تحضير & 1.pdf'});
  });

  testWidgets('reviewing: the PDF opens on a tap and downloads by name',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final opened = <Uri>[];
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel,
        (call) async {
      if (call.method == 'launch') {
        opened.add(Uri.parse((call.arguments as Map)['url'] as String));
      }
      return true;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: PrepReviewSheet(
          prep: LessonPrep(
            id: 'p1',
            servantId: 's1',
            servantName: 'مينا جورج',
            sessionId: 'x',
            sessionDate: _saturday,
            status: 'pending',
            photos: [
              LessonPrepPhoto.fromMap(const {
                'id': 'f1',
                'prep_id': 'p1',
                'storage_path': 'p1/17973498501060.pdf',
              }),
            ],
          ),
          onReview: (_, __) async {},
          loadEvents: (_) async => const [],
          allowShare: false,
        ),
      ),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }

    const name = 'تحضير مينا جورج 2026-12-19.pdf';
    await tester.tap(find.text(name));
    await tester.pump();
    expect(opened.single.queryParameters.containsKey('download'), isFalse);

    await tester.tap(find.byTooltip(AppStrings.downloadFile));
    await tester.pump();
    expect(opened.last.queryParameters['download'], name);
    expect(opened.last.queryParameters['token'], 't');
  });
}
