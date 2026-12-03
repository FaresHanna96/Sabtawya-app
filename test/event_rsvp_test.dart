import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/events/event_rsvp_card.dart';

/// A narrow phone with large text.
Future<void> _pump(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(320, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: const TextScaler.linear(1.3)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(body: Column(children: [child])),
  ));
  await t.pumpAndSettle();
}

EventRsvp _rsvp({int? mine, bool closed = false}) => EventRsvp(
      mine: mine,
      closed: closed,
      counts: [for (var i = 0; i < 3; i++) mine == i ? 1 : 0],
      classmates: const [
        RsvpPerson(fullName: 'مينا', choice: 0),
        RsvpPerson(fullName: 'مريم'),
      ],
    );

void main() {
  test('reads the database answer', () {
    final r = EventRsvp.fromMap({
      'mine': null,
      'closed': false,
      'counts': [2, 1, 0],
      'class': [
        {'full_name': 'مينا', 'choice': 1},
      ],
    });
    expect(r.mine, isNull);
    expect(r.counts, [2, 1, 0]);
    expect(r.classmates.single.choice, 1);
  });

  testWidgets('a servant answers with one tap and sees his class', (t) async {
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
    expect(find.text(AppStrings.rsvpAsk), findsNothing);
    await t.tap(find.text('جاي'));
    await t.pumpAndSettle();
    expect(sent, 0);
    expect(find.text('1'), findsOneWidget);

    await t.tap(find.text(AppStrings.rsvpWho));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.rsvpMyClass), findsOneWidget);
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text('${AppStrings.rsvpNoAnswer} (1)'), findsOneWidget);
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
        everyone: () async => const [],
        ask: () async => 1,
      ),
    );
    await t.tap(find.text('جاي'));
    await t.pumpAndSettle();
    expect(answered, isFalse);
    expect(find.text(AppStrings.rsvpClosedTitle), findsOneWidget);
    expect(find.text(AppStrings.rsvpAsk), findsNothing);
  });

  testWidgets('a finished day nobody answered shows no zeros', (t) async {
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(closed: true),
        answer: (c) async => _rsvp(),
        everyone: () async => const [],
      ),
    );
    expect(find.text(AppStrings.rsvpClosedTitle), findsOneWidget);
    expect(find.text('جاي'), findsNothing);
    expect(find.text(AppStrings.rsvpWho), findsOneWidget);
  });

  testWidgets('the admin sees everyone and can ask', (t) async {
    var asked = false;
    await _pump(
      t,
      EventRsvpCard(
        load: () async => _rsvp(),
        answer: (c) async => _rsvp(mine: c),
        everyone: () async =>
            const [RsvpPerson(fullName: 'جورج', choice: 1)],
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
    expect(find.text('جورج'), findsOneWidget);
  });
}
