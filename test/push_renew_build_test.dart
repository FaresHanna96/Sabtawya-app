// The website takes a fresh push subscription once per new build.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/services/push_renewal.dart';

/// A browser whose token changes when it is deleted, and a server that
/// records what it was asked to save.
class _Fake {
  _Fake({this.tokens = const ['old', 'new'], this.outcome = SaveOutcome.saved});

  final List<String?> tokens;
  final SaveOutcome outcome;
  bool deleted = false;
  bool deleteFails = false;
  final steps = <String>[];
  final saves = <(String, String?)>[];

  Future<String?> getToken() async {
    steps.add('get');
    return tokens[deleted ? 1 : 0];
  }

  Future<void> deleteToken() async {
    steps.add('delete');
    if (deleteFails) throw Exception('delete failed');
    deleted = true;
  }

  Future<SaveOutcome> save(String token, {String? replaces}) async {
    steps.add('save');
    saves.add((token, replaces));
    return outcome;
  }

  PushRenewal renewal(PushRenewalStore store, {int build = 74}) => PushRenewal(
        store: store,
        build: build,
        getToken: getToken,
        deleteToken: deleteToken,
        save: save,
      );
}

void main() {
  test('an older build renews, the same build keeps', () {
    expect(PushRenewal.renewForBuild(renewedFor: 0, build: 74), isTrue);
    expect(PushRenewal.renewForBuild(renewedFor: 73, build: 74), isTrue);
    expect(PushRenewal.renewForBuild(renewedFor: 74, build: 74), isFalse);
  });

  test('renews once: drops the token, takes a new one, replaces the old row',
      () async {
    final store = PushRenewalStore.memory(73);
    final fake = _Fake();

    expect(await fake.renewal(store).runIfDue(), isTrue);
    expect(fake.steps, ['get', 'delete', 'get', 'save']);
    expect(fake.saves, [('new', 'old')]);
    expect(await store.renewedFor(), 74);

    // Opened again on the same build: nothing is touched.
    fake.steps.clear();
    expect(await fake.renewal(store).runIfDue(), isTrue);
    expect(fake.steps, isEmpty);
  });

  test('a browser that never renewed renews on its first start', () async {
    final store = PushRenewalStore.memory();
    final fake = _Fake();
    await fake.renewal(store).runIfDue();
    expect(fake.saves, [('new', 'old')]);
    expect(await store.renewedFor(), 74);
  });

  test('the same token back is saved without replacing itself', () async {
    final store = PushRenewalStore.memory(73);
    final fake = _Fake(tokens: ['same', 'same']);
    await fake.renewal(store).runIfDue();
    expect(fake.saves, [('same', null)]);
  });

  test('a failed or refused save leaves the build to try again', () async {
    for (final outcome in [SaveOutcome.failed, SaveOutcome.dead]) {
      final store = PushRenewalStore.memory(73);
      final fake = _Fake(outcome: outcome);
      expect(await fake.renewal(store).runIfDue(), isFalse, reason: '$outcome');
      expect(await store.renewedFor(), 73, reason: '$outcome');
    }
  });

  test('a failed delete throws and leaves the build to try again', () async {
    final store = PushRenewalStore.memory(73);
    final fake = _Fake()..deleteFails = true;
    await expectLater(fake.renewal(store).runIfDue(), throwsException);
    expect(fake.saves, isEmpty);
    expect(await store.renewedFor(), 73);
  });

  test('no new token: nothing saved, tried again later', () async {
    final store = PushRenewalStore.memory(73);
    final fake = _Fake(tokens: ['old', null]);
    expect(await fake.renewal(store).runIfDue(), isFalse);
    expect(fake.saves, isEmpty);
    expect(await store.renewedFor(), 73);
  });
}
