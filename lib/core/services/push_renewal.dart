import 'package:hive/hive.dart';

/// How a token save on the server ended.
enum SaveOutcome { saved, dead, failed }

/// The build this browser last took a fresh push subscription for.
class PushRenewalStore {
  PushRenewalStore({Future<Box<dynamic>> Function()? open})
      : _open = open ?? (() => Hive.openBox<dynamic>(_boxName)),
        _memory = null;

  /// Kept in memory only, for tests.
  PushRenewalStore.memory([int? renewedFor])
      : _open = null,
        _memory = {if (renewedFor != null) _key: renewedFor};

  static const _boxName = 'push';
  static const _key = 'renewed_build';

  static final PushRenewalStore instance = PushRenewalStore();

  final Future<Box<dynamic>> Function()? _open;
  final Map<String, int>? _memory;

  /// 0 when never renewed; null when the box cannot be read (then nothing is
  /// renewed, so an unreadable box never makes it renew on every start).
  Future<int?> renewedFor() async {
    if (_memory != null) return _memory[_key] ?? 0;
    try {
      final v = (await _open!()).get(_key);
      return v is int ? v : 0;
    } catch (_) {
      return null;
    }
  }

  Future<void> markRenewed(int build) async {
    if (_memory != null) {
      _memory[_key] = build;
      return;
    }
    try {
      await (await _open!()).put(_key, build);
    } catch (_) {}
  }
}

/// A website's push subscription can die without anyone being told: FCM keeps
/// accepting pushes for its token and the browser never gets them (an iPhone
/// after a release, 2026-12-02). So once per new build the website drops its
/// token and subscription, subscribes afresh and saves the new token in place
/// of the old one.
class PushRenewal {
  const PushRenewal({
    required this.store,
    required this.build,
    required this.getToken,
    required this.deleteToken,
    required this.save,
  });

  final PushRenewalStore store;
  final int build;
  final Future<String?> Function() getToken;
  final Future<void> Function() deleteToken;
  final Future<SaveOutcome> Function(String token, {String? replaces}) save;

  static bool renewForBuild({required int renewedFor, required int build}) =>
      renewedFor < build;

  /// True when this build already has (or now has) a fresh subscription that
  /// the server holds. Throws what a step threw; the build is then left
  /// unrecorded, so the next start tries again.
  Future<bool> runIfDue() async {
    final renewedFor = await store.renewedFor();
    if (renewedFor == null) return false;
    if (!renewForBuild(renewedFor: renewedFor, build: build)) return true;
    final old = await getToken();
    await deleteToken();
    final token = await getToken();
    if (token == null) return false;
    final outcome =
        await save(token, replaces: old == null || old == token ? null : old);
    if (outcome != SaveOutcome.saved) return false;
    await store.markRenewed(build);
    return true;
  }
}
