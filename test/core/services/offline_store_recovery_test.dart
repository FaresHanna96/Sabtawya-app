// A box that cannot be opened: only that box suffers, and unsent saves are
// never deleted because of it.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:sabtawya/core/services/offline_store.dart';

QueuedRequest _write(String label) => QueuedRequest(
      id: OfflineStore.nextId(),
      method: 'POST',
      url: 'https://example.supabase.co/rest/v1/$label',
      headers: const {},
      bodyBase64: '',
      label: label,
      createdAt: DateTime.now(),
    );

void main() {
  late Directory dir;

  /// Hive reports a box it could not open twice: to the caller, who handles
  /// it, and to the zone, which is ignored here.
  Future<void> start() {
    final done = Completer<void>();
    runZonedGuarded(() async {
      await OfflineStore.init(cipherProvider: () async => null);
      done.complete();
    }, (_, __) {});
    return done.future;
  }

  /// A folder where the box's file should be: opening it fails.
  Future<void> breakBox(String name) async {
    final file = File('${dir.path}/$name.hive');
    if (file.existsSync()) file.renameSync('${dir.path}/$name.saved');
    Directory('${dir.path}/$name.hive').createSync();
  }

  void mendBox(String name) {
    Directory('${dir.path}/$name.hive').deleteSync();
    File('${dir.path}/$name.saved').renameSync('${dir.path}/$name.hive');
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('store_recovery');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    dir.deleteSync(recursive: true);
  });

  test('a damaged read cache does not touch the unsent saves', () async {
    await start();
    await OfflineStore.enqueue(_write('attendance_records'));
    final refused = _write('events');
    await OfflineStore.enqueue(refused);
    await OfflineStore.markFailed(refused, '409');
    await Hive.close();
    await breakBox('http_cache_v1');

    await start();
    expect(OfflineStore.pendingWrites().single.label, 'attendance_records');
    expect(OfflineStore.failedWrites().single.label, 'events');
    expect(OfflineStore.queueUnreadable, isFalse);
  });

  test('an unreadable queue is kept, said, and new saves still wait', () async {
    await start();
    await OfflineStore.enqueue(_write('attendance_records'));
    await Hive.close();
    await breakBox('write_queue_v2');

    await start();
    expect(OfflineStore.queueUnreadable, isTrue);
    expect(File('${dir.path}/write_queue_v2.saved').existsSync(), isTrue);
    await OfflineStore.enqueue(_write('event_payments'));
    expect(OfflineStore.pendingWrites().single.label, 'event_payments');
    await Hive.close();

    // Readable again at a later start: both are there.
    mendBox('write_queue_v2');
    await start();
    expect(OfflineStore.queueUnreadable, isFalse);
    expect(OfflineStore.pendingWrites().map((w) => w.label),
        ['attendance_records', 'event_payments']);
    await Hive.close();

    // Moved, not copied: nothing comes back twice.
    await start();
    expect(OfflineStore.pendingCount(), 2);
  });

  test('with no box at all a save fails instead of being lost', () async {
    await start();
    await Hive.close();
    await expectLater(
        OfflineStore.enqueue(_write('children')), throwsA(isA<StateError>()));
  });
}
