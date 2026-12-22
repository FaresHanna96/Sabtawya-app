// The files of an activity's prep go up once, even when telling أمين الخدمة
// about them fails and the servant taps send again.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
// The fake gallery stands where the phone's would.
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/models/servant_activity.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/events/event_preps_tab.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class _Gallery extends ImagePickerPlatform {
  @override
  Future<List<XFile>> getMultiImageWithOptions({
    MultiImagePickerOptions options = const MultiImagePickerOptions(),
  }) async =>
      [XFile.fromData(_png, name: '1.png', path: '1.png')];
}

class _Repo extends EventHubRepository {
  final saved = <String>[];
  int sends = 0;

  @override
  Future<List<EventPrep>> preps(String eventId) async => const [
        EventPrep(
          id: 'p1',
          eventId: 'e1',
          servants: [(id: 's1', name: 'سارة')],
          title: 'كلمة الرحلة',
          status: EventPrepStatus.assigned,
        ),
      ];

  @override
  Future<List<PrepEvent>> prepEvents(String prepId) async => const [];

  @override
  Future<void> addPrepPhotos(String prepId, List<String> storagePaths) async =>
      saved.addAll(storagePaths);

  @override
  Future<void> submitPrep(String id) async {
    if (++sends == 1) throw AppFailure('النت قطع');
  }
}

void main() {
  late SupabaseClient client;

  // Outside the test body: the client's shutdown does not finish on a widget
  // test's fake clock.
  setUp(() {
    client = SupabaseClient(
      'https://example.supabase.co',
      'key',
      httpClient: MockClient((request) async => http.Response(
          jsonEncode({'Key': 'k', 'Id': 'i'}), 200,
          request: request)),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    Db.testClient = client;
  });

  tearDown(() async {
    Db.testClient = null;
    await client.dispose();
  });

  testWidgets('sending again after a failure does not save the files twice',
      (t) async {
    final gallery = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _Gallery();
    addTearDown(() => ImagePickerPlatform.instance = gallery);
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final repo = _Repo();
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (context, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: Scaffold(
        body: EventPrepsTab(
          event: Event(
            id: 'e1',
            title: 'رحلة',
            eventDate: DateTime(2026, 12, 18),
            cost: 10,
            createdBy: 'a',
            createdAt: DateTime(2026, 12, 1),
          ),
          repo: repo,
          myId: 's1',
          isAdmin: false,
          canReview: false,
        ),
      ),
    ));

    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    await t.tap(find.text('كلمة الرحلة'));
    await settle();
    await t.tap(find.text(AppStrings.prepPhotos));
    await settle();
    final send = find.widgetWithText(FilledButton, AppStrings.prepFulfilSend);
    await t.tap(send);
    await settle();
    expect(find.text('النت قطع'), findsOneWidget);
    expect(repo.saved, hasLength(1));

    expect(t.widget<FilledButton>(send).onPressed, isNotNull,
        reason: 'the files are up: only the sending is left');
    await t.tap(send);
    await settle();
    expect(repo.sends, 2);
    expect(repo.saved, hasLength(1), reason: 'not saved again');

    await t.pump(const Duration(seconds: 10));
  });
}
