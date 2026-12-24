// Saves made offline that could not be read back are told to the servant.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/offline_store.dart';
import 'package:sabtawya/core/services/sync_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/sync/sync_screen.dart';

void main() {
  testWidgets('the sync page says so until it is dismissed', (tester) async {
    final dir = Directory.systemTemp.createTempSync('sync_unreadable');
    await tester.runAsync(() async {
      Hive.init(dir.path);
      // A folder where the queue's file should be: it cannot be opened.
      Directory('${dir.path}/write_queue_v2.hive').createSync();
      final done = Completer<void>();
      runZonedGuarded(() async {
        await OfflineStore.init(cipherProvider: () async => null);
        done.complete();
      }, (_, __) {});
      await done.future;
    });
    final sync = SyncService(
        userId: () => 'u', accessToken: () => null, autoStart: false);
    expect(sync.failedCount, 1, reason: 'the badge that leads here');

    await tester.pumpWidget(ChangeNotifierProvider<SyncService>.value(
      value: sync,
      child: MaterialApp(theme: AppTheme.light(), home: const SyncScreen()),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AppStrings.syncUnreadable), findsOneWidget);
    expect(find.text(AppStrings.syncNothing), findsNothing);

    await tester.runAsync(sync.discardUnreadable);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AppStrings.syncUnreadable), findsNothing);
    expect(sync.failedCount, 0);

    await tester.runAsync(Hive.close);
    dir.deleteSync(recursive: true);
  });
}
