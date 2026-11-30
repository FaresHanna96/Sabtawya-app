import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../../data/supabase/db.dart';

/// The last children this person opened, newest first, shown under the search
/// box. Kept on the device, per user, as ids only: names and classes come from
/// what the person may read now, so a child they can no longer see is simply
/// not listed.
class RecentChildren {
  RecentChildren({
    Future<Box<dynamic>> Function()? open,
    String? Function()? userId,
  })  : _open = open ?? (() => Hive.openBox<dynamic>(_boxName)),
        _userId = userId ?? (() => Db.userId),
        _memory = null;

  /// Kept in memory only, for tests.
  RecentChildren.memory({String? Function()? userId})
      : _open = null,
        _userId = userId ?? (() => 'me'),
        _memory = <String, Object?>{};

  static const _boxName = 'recent_children';

  /// How many are kept.
  static const keep = 5;

  /// The one the app uses.
  static final RecentChildren instance = RecentChildren();

  final Future<Box<dynamic>> Function()? _open;
  final String? Function() _userId;
  final Map<String, Object?>? _memory;
  Box<dynamic>? _box;

  /// Ticks after every change, so an open list reads again.
  final ValueNotifier<int> changes = ValueNotifier(0);

  Future<Box<dynamic>> _ready() async => _box ??= await _open!();

  /// The signed-in person's ids, newest first.
  Future<List<String>> ids() async {
    try {
      final user = _userId();
      if (user == null) return const [];
      final raw = _memory != null ? _memory[user] : (await _ready()).get(user);
      return raw is List ? [for (final id in raw) '$id'] : const [];
    } catch (_) {
      return const []; // without the box there is just no list
    }
  }

  /// [childId] was opened: it goes to the front.
  Future<void> record(String childId) async {
    final before = await ids();
    await _write(
      [childId, ...before.where((id) => id != childId)].take(keep).toList(),
    );
  }

  Future<void> clear() => _write(const []);

  Future<void> _write(List<String> ids) async {
    try {
      final user = _userId();
      if (user == null) return;
      if (_memory != null) {
        _memory[user] = ids;
      } else {
        await (await _ready()).put(user, ids);
      }
      changes.value++;
    } catch (_) {
      // Not kept this time; opening the child matters more.
    }
  }
}
