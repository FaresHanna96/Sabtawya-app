import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/announcements/answer_tile.dart';
import 'package:sabtawya/features/events/event_rsvp_card.dart';

/// A narrow phone with large text.
Future<void> _pump(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(320, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ));
  await t.pumpAndSettle();
}

EventRsvp _rsvp({
  int? mine,
  bool closed = false,
  DateTime? askedAt,
  List<RsvpPerson> classmates = const [
    RsvpPerson(fullName: 'مينا', choice: 0),
    RsvpPerson(fullName: 'مريم'),
  ],
}) =>
    EventRsvp(
      mine: mine,
      closed: closed,
      askedAt: askedAt,
      counts: [for (var i = 0; i < 3; i++) mine == i ? 1 : 0],
      classmates: classmates,
    );

Finder _stat(String label) => find
    .byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

Finder _chip(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(PersonChip));

void main() {
  test('reads the database answer', () {
    final r = EventRsvp.fromMap({
      'mine': null,
      'closed': false,
      'asked_at': '2026-12-05T18:00:00Z',
      'counts': [2, 1, 0],
      'class': [
        {'full_name': 'مينا', 'choice': 1},
      ],
    });
    expect(r.mine, isNull);
    expect(r.counts, [2, 1, 0]);
    expect(r.classmates.single.choice, 1);
    expect(r.askedAt, DateTime.utc(2026, 12, 5, 18).toLocal());
    expect(EventRsvp.fromMap(const {}).askedAt, isNull);
  });

  testWidgets('a servant answers with one tap and reads it back', (t) async {
    int? sent;
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(),
        answer: (c) async {
          sent = c;
          return _rsvp(mine: c);
        },
      ),
    );
    expect(find.text(AppStrings.rsvpPickAnswer), findsOneWidget);
    // It asks the servants, not the children.
    expect(find.text(AppStrings.rsvpForServants), findsOneWidget);
    await t.tap(find.text('جاي'));
    await t.pumpAndSettle();
    expect(sent, 0);
    expect(find.text(AppStrings.rsvpYourAnswer('جاي')), findsOneWidget);
    // My class and me: two coming, one has not answered.
    expect(_stat(AppStrings.rsvpStat('جاي', 2)), findsOneWidget);
    expect(
        _stat(AppStrings.rsvpStat(AppStrings.rsvpNoAnswer, 1)), findsOneWidget);
    expect(t.takeException(), isNull);

    // The names are one tap away.
    expect(_chip('مينا'), findsNothing);
    await t.tap(find.text(AppStrings.rsvpWho));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.rsvpMyClass), findsOneWidget);
    expect(_chip(AppStrings.rsvpMe), findsOneWidget);
    expect(_chip('مينا'), findsOneWidget);
    expect(find.text('${AppStrings.rsvpNoAnswer} (1)'), findsOneWidget);
  });

  testWidgets('a servant asks their class, and then sees when', (t) async {
    var asked = 0;
    DateTime? askedAt;
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(askedAt: askedAt),
        answer: (c) async => _rsvp(mine: c),
        ask: () async {
          asked++;
          askedAt = DateTime.now();
          return 1;
        },
        asksClass: true,
      ),
    );
    expect(find.text(AppStrings.rsvpAsk), findsNothing);
    await t.tap(find.text(AppStrings.rsvpAskClass));
    await t.pumpAndSettle();
    expect(asked, 1);
    expect(find.textContaining('لسه 1 ما ردوش'), findsOneWidget);
    await t.tap(find.text(AppStrings.rsvpAskAgain));
    await t.pumpAndSettle();
    expect(asked, 2);
  });

  testWidgets('a servant with no class has nobody to ask', (t) async {
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(classmates: const []),
        answer: (c) async => _rsvp(mine: c),
        ask: () async => 0,
        asksClass: true,
      ),
    );
    expect(find.text(AppStrings.rsvpAskClass), findsNothing);
    expect(find.text('جاي'), findsOneWidget);
  });

  testWidgets('once everyone answered, the one who asked is told so',
      (t) async {
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(
          mine: 1,
          askedAt: DateTime.now().subtract(const Duration(hours: 2)),
          classmates: const [RsvpPerson(fullName: 'مينا', choice: 0)],
        ),
        answer: (c) async => _rsvp(mine: c),
        ask: () async => 0,
        asksClass: true,
      ),
    );
    expect(find.textContaining('والكل رد'), findsOneWidget);
    expect(find.text(AppStrings.rsvpAskAgain), findsNothing);
  });

  testWidgets('after the day nothing can be chosen or asked', (t) async {
    var answered = false;
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(mine: 1, closed: true),
        answer: (c) async {
          answered = true;
          return _rsvp();
        },
        everyone: () async => const [RsvpPerson(fullName: 'جورج', choice: 1)],
        ask: () async => 1,
      ),
    );
    expect(
        find.byType(InkWell).evaluate().where((e) {
          final w = e.widget as InkWell;
          return w.onTap != null && w.child is ConstrainedBox;
        }),
        isEmpty);
    expect(answered, isFalse);
    expect(find.text(AppStrings.rsvpClosedTitle), findsOneWidget);
    expect(find.text(AppStrings.rsvpClosedNote), findsOneWidget);
    expect(find.text(AppStrings.rsvpAsk), findsNothing);
    expect(_stat(AppStrings.rsvpStat('مش جاي', 1)), findsOneWidget);
  });

  testWidgets('the admin sees everyone and asks everyone', (t) async {
    var asked = false;
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(classmates: const []),
        answer: (c) async => _rsvp(mine: c),
        everyone: () async => const [
          RsvpPerson(fullName: 'جورج', choice: 0),
          RsvpPerson(fullName: 'بيتر'),
        ],
        ask: () async {
          asked = true;
          return 3;
        },
      ),
    );
    await t.tap(find.text(AppStrings.rsvpAsk));
    await t.pumpAndSettle();
    expect(asked, isTrue);
    await t.tap(find.text(AppStrings.rsvpWho));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.rsvpAllServants), findsOneWidget);
    expect(_chip('جورج'), findsOneWidget);
    expect(find.text('بيتر'), findsOneWidget);
  });

  testWidgets('the card stays small, even with large text', (t) async {
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(
            mine: 0, askedAt: DateTime.now().subtract(const Duration(days: 1))),
        answer: (c) async => _rsvp(mine: c),
        ask: () async => 1,
        asksClass: true,
      ),
    );
    // The test font is far wider than Cairo (about 230 there): under 40%
    // of the screen even so.
    expect(t.getSize(find.byType(Card)).height, lessThan(400));
    expect(t.takeException(), isNull);
  });
}
