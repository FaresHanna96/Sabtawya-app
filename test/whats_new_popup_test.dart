import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/config/whats_new.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/features/home/whats_new_popup.dart';

const _notes = {
  7: [WhatsNewItem(Icons.star, 'ميزة جديدة', 'شرح الميزة')],
};

Future<void> _open(WidgetTester t, WhatsNewStore store, int build) async {
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (c) => TextButton(
        onPressed: () => WhatsNewPopup.maybeShow(c,
            build: build, notes: _notes, store: store),
        child: const Text('go'),
      ),
    ),
  ));
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('shows once after an update, then never again', (t) async {
    final store = WhatsNewStore.memory(6);
    await _open(t, store, 7);
    expect(find.text('ميزة جديدة'), findsOneWidget);
    await t.tap(find.text('تمام'));
    await t.pumpAndSettle();
    expect(await store.seen(), 7);
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('ميزة جديدة'), findsNothing);
  });

  testWidgets('a phone that never saw one gets this build\'s notes', (t) async {
    await _open(t, WhatsNewStore.memory(), 7);
    expect(find.text('جديد في سبتاوية'), findsOneWidget);
  });

  testWidgets('a build with no notes shows nothing but is remembered',
      (t) async {
    final store = WhatsNewStore.memory(7);
    await _open(t, store, 8);
    expect(find.text('جديد في سبتاوية'), findsNothing);
    expect(await store.seen(), 8);
  });

  testWidgets('already seen build is not shown again', (t) async {
    await _open(t, WhatsNewStore.memory(7), 7);
    expect(find.text('جديد في سبتاوية'), findsNothing);
  });

  testWidgets('show opens a build\'s notes on demand, even if seen', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => WhatsNewPopup.show(c, build: 7, notes: _notes),
          child: const Text('again'),
        ),
      ),
    ));
    await t.tap(find.text('again'));
    await t.pumpAndSettle();
    expect(find.text('ميزة جديدة'), findsOneWidget);
  });

  const history = {
    3: [WhatsNewItem(Icons.star, 'تالت', 'ش')],
    5: [WhatsNewItem(Icons.star, 'خامس', 'ش')],
    7: [WhatsNewItem(Icons.star, 'سابع', 'ش')],
    9: [WhatsNewItem(Icons.star, 'تاسع', 'ش')],
  };

  List<String> titles(int seen, int build) => [
        for (final release
            in WhatsNewPopup.missed(seen: seen, build: build, notes: history))
          release.single.title,
      ];

  test('an update from an old release lists every missed one, newest first',
      () {
    expect(titles(3, 7), ['سابع', 'خامس']);
    expect(titles(1, 9), ['تاسع', 'سابع', 'خامس', 'تالت']);
    // A build with no notes of its own still tells what was missed.
    expect(titles(3, 8), ['سابع', 'خامس']);
    // No record of an earlier one: this build's only.
    expect(titles(0, 7), ['سابع']);
    expect(titles(0, 8), isEmpty);
    expect(titles(7, 7), isEmpty);
  });

  testWidgets('the popup shows the missed releases under a line', (t) async {
    final store = WhatsNewStore.memory(3);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => WhatsNewPopup.maybeShow(c,
              build: 7, notes: history, store: store),
          child: const Text('go'),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.text('سابع'), findsOneWidget);
    expect(find.text(AppStrings.olderUpdates), findsOneWidget);
    // The missed ones wait behind their line until it is tapped.
    expect(find.text('خامس'), findsNothing);
    await t.tap(find.text(AppStrings.olderUpdates));
    await t.pumpAndSettle();
    expect(find.text('خامس'), findsOneWidget);
    expect(find.text('تالت'), findsNothing);
    expect(t.getTopLeft(find.text('سابع')).dy,
        lessThan(t.getTopLeft(find.text('خامس')).dy));
    expect(await store.seen(), 7);
  });

  test('latestWithNotes picks the newest build with notes, not above it', () {
    const notes = {
      3: [WhatsNewItem(Icons.star, 'a', 'b')],
      5: [WhatsNewItem(Icons.star, 'c', 'd')],
      9: [WhatsNewItem(Icons.star, 'e', 'f')],
    };
    expect(WhatsNewPopup.latestWithNotes(build: 6, notes: notes), 5);
    expect(WhatsNewPopup.latestWithNotes(build: 9, notes: notes), 9);
    expect(WhatsNewPopup.latestWithNotes(build: 2, notes: notes), isNull);
  });
}
