// The trips and activities list: الجاية / اللي فاتت / بتاعتي, the big card
// for the nearest one, and the search.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/events/event_cards.dart';
import 'package:sabtawya/features/events/event_look.dart' show EventChip;
import 'package:sabtawya/features/events/events_screen.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/permission_session.dart';

final _today = DateTime(2026, 12, 10);

Event _e(String id, String title, DateTime day,
        {EventKind kind = EventKind.trip, String? place}) =>
    Event(
      id: id,
      title: title,
      eventDate: day,
      cost: 100,
      createdBy: 'a',
      createdAt: DateTime(2026, 11, 1),
      kind: kind,
      place: place,
    );

final _events = [
  _e('near', 'رحلة الدير', DateTime(2026, 12, 15), place: 'دير الأنبا بيشوي'),
  _e('far', 'مؤتمر الشتاء', DateTime(2027, 1, 9), kind: EventKind.conference),
  _e('old', 'دوري الكرة', DateTime(2026, 11, 20), kind: EventKind.activity),
];

Future<void> _pump(WidgetTester t,
    {Map<String, EventHubSummary> hub = const {},
    Map<String, EventPaymentSummary> money = const {},
    AppRole role = AppRole.admin,
    Future<Map<String, EventHubSummary>> Function()? hubLoader,
    Size size = const Size(400, 900),
    double scale = 1}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<SessionController>(
    key: ValueKey(role),
    create: (_) => PermissionSession(role: role),
    child: MaterialApp(
      theme: AppTheme.light(),
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
            disableAnimations: true, textScaler: TextScaler.linear(scale)),
        child: Directionality(textDirection: TextDirection.rtl, child: app!),
      ),
      home: EventsScreen(
        today: _today,
        loader: () async => (_events, money, hub),
        hubLoader: hubLoader,
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('«ليّا دور فيها» fits its tab on a small phone with big text',
      (t) async {
    await _pump(t, size: const Size(320, 700), scale: 1.3);
    final label = find.text(AppStrings.eventsMine);
    final tab = find.ancestor(of: label, matching: find.byType(Tab));
    expect(t.getSize(label).width, lessThanOrEqualTo(t.getSize(tab).width));
    final text = t.renderObject<RenderParagraph>(label);
    expect(text.didExceedMaxLines, isFalse);
    expect(text.size.height, lessThan(30), reason: 'one line');
  });

  group('eventsFor', () {
    test('coming ones nearest first, past ones latest first', () {
      expect(
          eventsFor(EventsView.upcoming, _events, today: _today)
              .map((e) => e.id),
          ['near', 'far']);
      expect(
          eventsFor(EventsView.past, _events, today: _today).map((e) => e.id),
          ['old']);
    });

    test('mine: I lead it, I am going, or I have something in it', () {
      final hub = {
        'near': const EventHubSummary(myRsvp: 0),
        'far': const EventHubSummary(myRsvp: 1),
        'old': const EventHubSummary(iLead: true),
      };
      expect(
          eventsFor(EventsView.mine, _events, hub: hub, today: _today)
              .map((e) => e.id),
          ['old', 'near']);
    });

    test('the search looks at the name and the place', () {
      expect(
          eventsFor(EventsView.upcoming, _events, query: 'بيشوي', today: _today)
              .map((e) => e.id),
          ['near']);
    });
  });

  testWidgets('the big card names the type of what is next', (t) async {
    for (final (kind, text) in [
      (EventKind.trip, 'أقرب رحلة'),
      (EventKind.activity, 'أقرب نشاط'),
      (EventKind.conference, 'أقرب مؤتمر'),
      (EventKind.spiritual, 'أقرب يوم روحي'),
    ]) {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: EventHeroCard(
            event: _e('x', 'أي اسم', DateTime(2026, 12, 15), kind: kind),
            today: _today,
            onTap: () {},
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('the big card says what it costs', (t) async {
    for (final (cost, text) in [
      (250.0, AppStrings.costEach('250')),
      (0.0, AppStrings.eventFree),
    ]) {
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: EventHeroCard(
            event:
                _e('x', 'أي اسم', DateTime(2026, 12, 15)).copyWith(cost: cost),
            today: _today,
            onTap: () {},
          ),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('the nearest coming one is the big card with its countdown',
      (t) async {
    await _pump(t);
    expect(find.byType(EventHeroCard), findsOneWidget);
    expect(find.text(AppStrings.eventsUpcoming), findsOneWidget);
    expect(find.text('5'), findsOneWidget, reason: 'five days left');
    expect(find.textContaining('دير الأنبا بيشوي'), findsOneWidget);
    expect(find.text('مؤتمر الشتاء'), findsOneWidget);
    expect(find.text('دوري الكرة'), findsNothing,
        reason: 'past ones are on their own tab');
  });

  group('a calm list', () {
    testWidgets('the big card sums up in one line, no chips', (t) async {
      await _pump(t, hub: {
        'near': const EventHubSummary(booked: 9, jobsTotal: 2)
      }, money: {
        'near': const EventPaymentSummary(
            booked: 9, unpaid: 7, started: 2, expected: 900)
      });
      final hero = find.byType(EventHeroCard);
      expect(find.descendant(of: hero, matching: find.byType(EventChip)),
          findsNothing);
      expect(
          find.descendant(
              of: hero,
              matching: find.textContaining(AppStrings.eventBookedChip(9))),
          findsOneWidget);
      expect(
          find.descendant(
              of: hero,
              matching: find.textContaining(AppStrings.unpaidCount(5))),
          findsOneWidget);
    });

    testWidgets('a row keeps its price once children have booked', (t) async {
      for (final s in const [
        EventPaymentSummary(booked: 9, unpaid: 7, started: 2),
        EventPaymentSummary(booked: 9, unpaid: 2, started: 2),
        EventPaymentSummary(booked: 9),
      ]) {
        await t.pumpWidget(MaterialApp(
          home: Scaffold(
            body: EventRow(
              event: _e('x', 'أي اسم', DateTime(2026, 12, 15)),
              today: _today,
              summary: s,
              onTap: () {},
            ),
          ),
        ));
        await t.pumpAndSettle();
        expect(find.text('100 ج.م'), findsOneWidget);
      }
    });

    testWidgets('a row: no jobs or preps counts, one money marker', (t) async {
      await _pump(t, hub: {
        'far': const EventHubSummary(jobsTotal: 3, jobsDone: 1, prepsTotal: 2)
      });
      final row = find.widgetWithText(EventRow, 'مؤتمر الشتاء');
      expect(
          find.descendant(of: row, matching: find.text('1/3')), findsNothing);
      expect(find.descendant(of: row, matching: find.text('100 ج.م')),
          findsOneWidget);
    });
  });

  testWidgets('the past tab lists what is over, without the big card',
      (t) async {
    await _pump(t);
    await t.tap(find.text(AppStrings.eventsPast));
    await t.pumpAndSettle();
    expect(find.text('دوري الكرة'), findsOneWidget);
    expect(find.byType(EventHeroCard), findsNothing);
  });

  testWidgets('mine with nothing of mine explains what goes there', (t) async {
    await _pump(t);
    await t.tap(find.text(AppStrings.eventsMine));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.eventsNoneMine), findsOneWidget);
  });

  testWidgets('«بتاعتي» waits for its numbers instead of flashing empty',
      (t) async {
    final hub = Completer<Map<String, EventHubSummary>>();
    await _pump(t, hubLoader: () => hub.future);
    await t.tap(find.text(AppStrings.eventsMine));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('mine-loading')), findsOneWidget);
    expect(find.text(AppStrings.eventsNoneMine), findsNothing);

    hub.complete({'far': const EventHubSummary(iLead: true)});
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('mine-loading')), findsNothing);
    expect(find.text('مؤتمر الشتاء'), findsOneWidget);
  });

  testWidgets('«بتاعتي» still explains itself when its numbers fail',
      (t) async {
    await _pump(t, hubLoader: () async => throw Exception('offline'));
    await t.tap(find.text(AppStrings.eventsMine));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.eventsNoneMine), findsOneWidget);
  });

  testWidgets('the add button is for those who may add', (t) async {
    await _pump(t);
    expect(find.text(AppStrings.eventNew), findsOneWidget);
    await _pump(t, role: AppRole.servant);
    expect(find.text(AppStrings.eventNew), findsNothing);
  });

  testWidgets(
      'the big card counts those who paid nothing apart from '
      'those who started', (t) async {
    // 9 booked: 7 paid nothing, 2 paid part of it.
    await _pump(t, money: {
      'near': const EventPaymentSummary(
          booked: 9, unpaid: 9, started: 2, collected: 300, expected: 900),
    });
    // The one-line summary names who paid nothing; part-payers are not
    // counted with them.
    expect(find.textContaining(AppStrings.unpaidCount(7)), findsOneWidget);
    expect(find.textContaining(AppStrings.unpaidCount(9)), findsNothing);
  });

  testWidgets('the admin edits and deletes, the big card included', (t) async {
    await _pump(t);
    expect(find.byKey(const ValueKey('event-menu-near')), findsOneWidget,
        reason: 'the big card has the menu too');
    await t.tap(find.byKey(const ValueKey('event-menu-far')));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.editEvent('المؤتمر')), findsWidgets);
    expect(find.text(AppStrings.deleteEvent('المؤتمر')), findsOneWidget);
  });

  testWidgets('the leader edits their activity only, and never deletes it',
      (t) async {
    await _pump(t,
        role: AppRole.servant,
        hub: {'far': const EventHubSummary(iLead: true)});
    expect(find.byKey(const ValueKey('event-menu-near')), findsNothing,
        reason: 'not their activity');
    await t.tap(find.byKey(const ValueKey('event-menu-far')));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.editEvent('المؤتمر')), findsWidgets);
    expect(find.text(AppStrings.deleteEvent('المؤتمر')), findsNothing);
  });

  test('the edit and delete texts name the type', () {
    expect(
        AppStrings.deleteEvent(EventKind.conference.theLabel), 'حذف المؤتمر');
    expect(AppStrings.editEvent(EventKind.trip.theLabel), 'تعديل الرحلة');
    expect(AppStrings.confirmDeleteEvent(EventKind.conference.theLabel),
        startsWith('تحذف المؤتمر؟'));
  });

  testWidgets('a plain servant has no menu at all', (t) async {
    await _pump(t, role: AppRole.servant);
    expect(find.byKey(const ValueKey('event-menu-far')), findsNothing);
    expect(find.byKey(const ValueKey('event-menu-near')), findsNothing);
  });
}
