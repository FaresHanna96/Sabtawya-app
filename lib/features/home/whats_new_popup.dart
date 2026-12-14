import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import '../../core/config/app_version.dart';
import '../../core/config/whats_new.dart';
import '../../core/l10n/app_strings.dart';

/// Remembers, on this phone, the newest build whose popup was already shown.
class WhatsNewStore {
  WhatsNewStore({Future<Box<dynamic>> Function()? open})
      : _open = open ?? (() => Hive.openBox<dynamic>(_boxName)),
        _memory = null;

  /// Kept in memory only, for tests.
  WhatsNewStore.memory([int? seen])
      : _open = null,
        _memory = {if (seen != null) _key: seen};

  static const _boxName = 'whats_new';
  static const _key = 'seen_build';

  static final WhatsNewStore instance = WhatsNewStore();

  final Future<Box<dynamic>> Function()? _open;
  final Map<String, int>? _memory;

  Future<int> seen() async {
    if (_memory != null) return _memory[_key] ?? 0;
    try {
      final v = (await _open!()).get(_key);
      return v is int ? v : 0;
    } catch (_) {
      return -1; // unreadable: show nothing rather than repeat it every start
    }
  }

  Future<void> markSeen(int build) async {
    if (_memory != null) {
      _memory[_key] = build;
      return;
    }
    try {
      await (await _open!()).put(_key, build);
    } catch (_) {}
  }
}

/// Shows the "what's new" popup once after an update, with the notes of every
/// release since the last one this phone saw, newest first. A phone with no
/// record gets this build's notes only. Nothing appears when there are none.
class WhatsNewPopup {
  const WhatsNewPopup._();

  /// True while one call is reading and recording what this phone has seen.
  static bool _checking = false;

  static Future<void> maybeShow(
    BuildContext context, {
    int build = kAppBuild,
    Map<int, List<WhatsNewItem>> notes = kWhatsNew,
    WhatsNewStore? store,
  }) async {
    // The home screen can be built twice while the profile loads; a second
    // call arriving while the first is still checking would see "not shown
    // yet" too and stack a second popup.
    if (_checking) return;
    _checking = true;
    final List<List<WhatsNewItem>> releases;
    try {
      final s = store ?? WhatsNewStore.instance;
      final seen = await s.seen();
      if (seen < 0 || seen >= build) return;
      releases = missed(seen: seen, build: build, notes: notes);
      await s.markSeen(build);
    } finally {
      _checking = false;
    }
    if (releases.isEmpty || !context.mounted) return;
    await _dialog(context, releases);
  }

  /// The notes of each build after [seen] up to [build], newest first; with
  /// nothing [seen] (0), only [build]'s.
  static List<List<WhatsNewItem>> missed({
    required int seen,
    required int build,
    Map<int, List<WhatsNewItem>> notes = kWhatsNew,
  }) {
    final builds = [
      for (final b in notes.keys)
        if (b <= build && (seen > 0 ? b > seen : b == build)) b,
    ]..sort((a, b) => b.compareTo(a));
    return [
      for (final b in builds)
        if (notes[b]!.isNotEmpty) notes[b]!,
    ];
  }

  /// Shows [build]'s notes on demand (المزيد's «جديد في سبتاوية»), whether or
  /// not they were seen. Returns false when that build has no notes.
  static Future<bool> show(
    BuildContext context, {
    int build = kAppBuild,
    Map<int, List<WhatsNewItem>> notes = kWhatsNew,
  }) async {
    final items = notes[build];
    if (items == null || items.isEmpty) return false;
    await _dialog(context, [items]);
    return true;
  }

  /// The newest build that has notes, at or below [build].
  static int? latestWithNotes({
    int build = kAppBuild,
    Map<int, List<WhatsNewItem>> notes = kWhatsNew,
  }) {
    int? best;
    for (final b in notes.keys) {
      if (b <= build && notes[b]!.isNotEmpty && (best == null || b > best)) {
        best = b;
      }
    }
    return best;
  }

  static Future<void> _dialog(
    BuildContext context,
    List<List<WhatsNewItem>> releases,
  ) async {
    // Older releases wait behind their line until tapped, so the newest
    // one is not buried under everything that was missed.
    var showOlder = false;
    Widget item(BuildContext ctx, WhatsNewItem i) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(i.icon, color: Theme.of(ctx).colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(i.body),
                  ],
                ),
              ),
            ],
          ),
        );
    final older = [for (final r in releases.skip(1)) ...r];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('جديد في سبتاوية'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final i in releases.first) item(ctx, i),
                if (older.isNotEmpty)
                  InkWell(
                    key: const ValueKey('olderUpdates'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => setState(() => showOlder = !showOlder),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12, top: 4),
                      child: Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              AppStrings.olderUpdates,
                              style: Theme.of(ctx).textTheme.labelMedium,
                            ),
                          ),
                          Icon(
                            showOlder ? Icons.expand_less : Icons.expand_more,
                            size: 18,
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                    ),
                  ),
                if (showOlder)
                  for (final i in older) item(ctx, i),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('تمام'),
            ),
          ],
        ),
      ),
    );
  }
}
