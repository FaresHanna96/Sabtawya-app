import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/features/events/event_detail_screen.dart';
import 'package:sabtawya/features/events/event_look.dart';
import 'package:sabtawya/features/events/event_overview_tab.dart';
import 'package:sabtawya/features/events/events_screen.dart';

final _event = Event(
  id: 'e1',
  title: 'رحلة الدير',
  description: 'يوم في الدير',
  eventDate: DateTime(2026, 12, 18),
  cost: 190,
  createdBy: 'a',
  createdAt: DateTime(2026, 12, 1),
);

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(360, 760);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    // Still pictures: the pulsing step and button never settle otherwise.
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: home,
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the hub has the four tabs, on the one asked', (t) async {
    await _pump(
      t,
      EventDetailScreen(
        event: _event,
        initialTab: EventHubTab.payments,
        overviewBuilder: (_) => const Text('OVERVIEW-BODY'),
        paymentsBuilder: (_, __) => const Text('PAYMENTS-BODY'),
        responsibilitiesBuilder: (_) => const Text('JOBS-BODY'),
        prepsBuilder: (_, __) => const Text('PREPS-BODY'),
        summaryLoader: (_) async => const EventHubSummary(),
        paymentLoader: (_) async => null,
      ),
    );
    // Each label is on its tab and under its ring.
    expect(find.text(AppStrings.eventTabOverview), findsOneWidget);
    expect(find.text(AppStrings.eventTabResponsibilities), findsNWidgets(2));
    expect(find.text(AppStrings.eventTabPreps), findsNWidgets(2));
    expect(find.text(AppStrings.eventTabPayments), findsNWidgets(2));
    expect(find.text('PAYMENTS-BODY'), findsOneWidget);
    expect(find.text('OVERVIEW-BODY'), findsNothing);

    await t.tap(find.text(AppStrings.eventTabOverview));
    await t.pumpAndSettle();
    expect(find.text('OVERVIEW-BODY'), findsOneWidget);

    await t.tap(find.text(AppStrings.eventTabPreps).last);
    await t.pumpAndSettle();
    expect(find.text('PREPS-BODY'), findsOneWidget);
  });

  testWidgets('scrolling down shrinks the header, scrolling up brings it back',
      (t) async {
    await _pump(
      t,
      EventDetailScreen(
        event: _event,
        // The rings show on every tab but «الملخص».
        initialTab: EventHubTab.responsibilities,
        overviewBuilder: (_) => const Text('OVERVIEW-BODY'),
        paymentsBuilder: (_, __) => const Text('PAYMENTS-BODY'),
        responsibilitiesBuilder: (_) => ListView(
          key: const Key('long-list'),
          children: [
            for (var i = 0; i < 40; i++)
              SizedBox(height: 60, child: Text('row $i')),
          ],
        ),
        prepsBuilder: (_, __) => const Text('PREPS-BODY'),
        summaryLoader: (_) async =>
            const EventHubSummary(jobsDone: 3, jobsTotal: 6),
        paymentLoader: (_) async => null,
      ),
    );
    final full = t.getSize(find.byType(AppBar)).height;
    expect(find.byKey(const ValueKey('ring-responsibilities')), findsOneWidget);
    expect(
        find.byKey(const ValueKey('mini-ring-responsibilities')), findsNothing);

    await t.drag(find.byKey(const Key('long-list')), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(AppBar)).height, lessThan(full - 40));
    expect(find.byKey(const ValueKey('ring-responsibilities')), findsNothing);
    expect(find.text('3/6'), findsOneWidget, reason: 'the small ring keeps it');
    // The small rings still open their tab.
    await t.tap(find.byKey(const ValueKey('mini-ring-payments')));
    await t.pumpAndSettle();
    expect(find.text('PAYMENTS-BODY'), findsOneWidget);
    await t.tap(find.byIcon(Icons.checklist_rounded));
    await t.pumpAndSettle();

    await t.drag(find.byKey(const Key('long-list')), const Offset(0, 200));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(AppBar)).height, full);
    expect(find.byKey(const ValueKey('ring-responsibilities')), findsOneWidget);
  });

  testWidgets('the money ring counts those who started paying, as the tab',
      (t) async {
    await _pump(
      t,
      EventDetailScreen(
        event: _event,
        initialTab: EventHubTab.payments,
        overviewBuilder: (_) => const Text('OVERVIEW-BODY'),
        paymentsBuilder: (_, __) => const Text('PAYMENTS-BODY'),
        responsibilitiesBuilder: (_) => const Text('JOBS-BODY'),
        prepsBuilder: (_, __) => const Text('PREPS-BODY'),
        summaryLoader: (_) async => const EventHubSummary(),
        // 9 booked, nobody paid in full, 2 paid part of it.
        paymentLoader: (_) async => const EventPaymentSummary(
            booked: 9, unpaid: 9, started: 2, collected: 300, expected: 1800),
      ),
    );
    expect(find.text('2/9'), findsOneWidget);
    expect(find.text('0/9'), findsNothing);
  });

  group('the leader runs the activity', () {
    Widget hub(EventHubSummary s) => EventDetailScreen(
          key: UniqueKey(),
          event: _event,
          overviewBuilder: (_) => const Text('OVERVIEW-BODY'),
          paymentsBuilder: (_, __) => const Text('PAYMENTS-BODY'),
          responsibilitiesBuilder: (_) => const Text('JOBS-BODY'),
          prepsBuilder: (_, __) => const Text('PREPS-BODY'),
          summaryLoader: (_) async => s,
          paymentLoader: (_) async => null,
        );

    testWidgets('the leader has the edit pencil, a servant not', (t) async {
      await _pump(t, hub(const EventHubSummary(iLead: true)));
      expect(find.byKey(const Key('event-edit')), findsOneWidget);
      await _pump(t, hub(const EventHubSummary()));
      expect(find.byKey(const Key('event-edit')), findsNothing);
    });

    Widget overview(EventHubSummary s, {EventPaymentSummary? p}) => Scaffold(
          body: EventOverviewTab(
            event: _event.copyWith(paymentDeadline: DateTime(2026, 12, 1)),
            summary: s,
            payment: p,
            onOpen: (_) {},
            today: DateTime(2026, 12, 5),
          ),
        );

    testWidgets('the leader sees jobs with nobody on them, and late payers',
        (t) async {
      const late = EventPaymentSummary(
          booked: 3, unpaid: 2, collected: 100, expected: 570);
      await _pump(
          t,
          overview(const EventHubSummary(jobsUnassigned: 2, iLead: true),
              p: late));
      expect(find.text(AppStrings.jobsUnassigned(2)), findsOneWidget);
      final overdue =
          '${AppStrings.paymentOverdue}: ${AppStrings.stillOweCount(2)}';
      expect(find.text(overdue), findsOneWidget);

      await _pump(
          t, overview(const EventHubSummary(jobsUnassigned: 2), p: late));
      expect(find.text(AppStrings.jobsUnassigned(2)), findsNothing);
      expect(find.text(overdue), findsNothing);
    });
  });

  test('payment summary: paid in full, started, paid something', () {
    final s = EventPaymentSummary.of([
      for (final (paid, cost) in [(0.0, 100.0), (40.0, 100.0), (100.0, 100.0)])
        ChildEventBalance.fromMap({
          'child_id': 'c$paid',
          'event_id': 'e1',
          'reserved': true,
          'total_paid': paid,
          'cost': cost,
          'remaining': cost - paid,
        }),
    ]);
    expect(s.booked, 3);
    expect(s.paidInFull, 1);
    expect(s.started, 1);
    expect(s.paidSomething, 2);
  });

  testWidgets('the header rings show the numbers and open their tab',
      (t) async {
    await _pump(
      t,
      EventDetailScreen(
        event: _event,
        initialTab: EventHubTab.preps,
        overviewBuilder: (_) => const Text('OVERVIEW-BODY'),
        paymentsBuilder: (_, __) => const Text('PAYMENTS-BODY'),
        responsibilitiesBuilder: (_) => const Text('JOBS-BODY'),
        prepsBuilder: (_, __) => const Text('PREPS-BODY'),
        summaryLoader: (_) async => const EventHubSummary(
            jobsDone: 3, jobsTotal: 6, prepsAccepted: 2, prepsTotal: 5),
        paymentLoader: (_) async => const EventPaymentSummary(
            booked: 10, unpaid: 4, collected: 100, expected: 200),
      ),
    );
    expect(find.text('3/6'), findsOneWidget);
    expect(find.text('2/5'), findsOneWidget);
    expect(find.text('6/10'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ring-payments')));
    await t.pumpAndSettle();
    expect(find.text('PAYMENTS-BODY'), findsOneWidget);
  });

  testWidgets('«الملخص» has no header rings: its checklist has the numbers',
      (t) async {
    await _pump(
      t,
      EventDetailScreen(
        event: _event,
        overviewBuilder: (_) => const Text('OVERVIEW-BODY'),
        paymentsBuilder: (_, __) => const Text('PAYMENTS-BODY'),
        responsibilitiesBuilder: (_) => const Text('JOBS-BODY'),
        prepsBuilder: (_, __) => const Text('PREPS-BODY'),
        summaryLoader: (_) async =>
            const EventHubSummary(jobsDone: 3, jobsTotal: 6),
        paymentLoader: (_) async => null,
      ),
    );
    final summaryHeight = t.getSize(find.byType(AppBar)).height;
    expect(find.byKey(const ValueKey('ring-responsibilities')), findsNothing);
    expect(find.text('3/6'), findsNothing);

    await t.tap(find.byIcon(Icons.checklist_rounded));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('ring-responsibilities')), findsOneWidget);
    expect(t.getSize(find.byType(AppBar)).height, greaterThan(summaryHeight));
  });

  testWidgets('the overview shows the steps, the done ones ticked', (t) async {
    await _pump(
      t,
      Scaffold(
        body: EventOverviewTab(
          event: _event,
          summary: const EventHubSummary(
              leaderId: 'l1',
              leaderName: 'مينا',
              jobsDone: 3,
              jobsTotal: 6,
              prepsAccepted: 2,
              prepsTotal: 5),
          payment: const EventPaymentSummary(
              booked: 15, unpaid: 9, collected: 980, expected: 2850),
          onOpen: (_) {},
          today: DateTime(2026, 12, 10),
        ),
      ),
    );
    expect(find.text(AppStrings.eventStepsTitle), findsOneWidget);
    expect(find.text(AppStrings.eventStepLeader), findsOneWidget);
    expect(find.text(AppStrings.eventStepCount(3, 6)), findsOneWidget);
    expect(find.text(AppStrings.eventStepCount(2, 5)), findsOneWidget);
    expect(find.text(AppStrings.eventStepCount(6, 15)), findsOneWidget);
    // The description sits at the bottom, under the facts.
    await t.scrollUntilVisible(find.text('يوم في الدير'), 200);
    expect(find.text('يوم في الدير'), findsOneWidget);
  });

  test('prepSteps: each item stands on its own, as a checklist', () {
    final steps = prepSteps(
      _event,
      const EventHubSummary(
          leaderId: 'l', jobsDone: 2, jobsTotal: 2, prepsTotal: 0),
      const EventPaymentSummary(booked: 4, unpaid: 1),
      today: DateTime(2026, 12, 10),
    );
    expect(steps.map((s) => s.state).toList(), [
      PrepStepState.done,
      PrepStepState.done,
      PrepStepState.skipped,
      PrepStepState.started,
      // An activity with no buses needs no boarding step.
      PrepStepState.skipped,
    ]);
    // Nothing paid yet and no leader: not started, whatever comes first.
    final fresh = prepSteps(
      _event,
      const EventHubSummary(jobsDone: 1, jobsTotal: 4),
      const EventPaymentSummary(booked: 4, unpaid: 4),
      today: DateTime(2026, 12, 10),
    );
    expect(fresh.map((s) => s.state).toList(), [
      PrepStepState.todo,
      PrepStepState.started,
      PrepStepState.skipped,
      PrepStepState.todo,
      PrepStepState.skipped,
    ]);
  });

  testWidgets('tapping a step opens its tab', (t) async {
    EventHubTab? opened;
    await _pump(
      t,
      Scaffold(
        body: EventOverviewTab(
          event: _event,
          summary: null,
          payment: const EventPaymentSummary(
              booked: 15, unpaid: 9, collected: 980, expected: 2850),
          onOpen: (tab) => opened = tab,
        ),
      ),
    );
    await t.tap(find.text(AppStrings.eventStepMoney));
    expect(opened, EventHubTab.payments);
  });

  testWidgets('the overview names the leader, and only the admin can change it',
      (t) async {
    var picked = 0;
    Widget overview({required bool admin, String? leader}) => Scaffold(
          body: EventOverviewTab(
            event: _event,
            summary: EventHubSummary(
                leaderId: leader == null ? null : 'l1', leaderName: leader),
            payment: null,
            isAdmin: admin,
            onOpen: (_) {},
            onPickLeader: () => picked++,
          ),
        );

    await _pump(t, overview(admin: false, leader: 'مينا القائد'));
    expect(find.text(AppStrings.eventLeader), findsOneWidget);
    await t.tap(find.text('مينا القائد').last);
    expect(picked, 0, reason: 'a servant cannot change the leader');

    await _pump(t, overview(admin: true));
    // The current step's hint says it too; the leader is in the head card,
    // above the steps.
    final row = find.text(AppStrings.eventNoLeader).first;
    await t.scrollUntilVisible(row, 100);
    await t.tap(row);
    expect(picked, 1);
  });

  testWidgets('no leader and not an admin: no leader row at all', (t) async {
    await _pump(
      t,
      Scaffold(
        body: EventOverviewTab(
          event: _event,
          summary: const EventHubSummary(),
          payment: null,
          onOpen: (_) {},
        ),
      ),
    );
    expect(find.text(AppStrings.eventLeader), findsNothing);
  });

  group('«مستني منك»', () {
    Widget overview(EventHubSummary s,
            {bool admin = false, void Function(EventHubTab)? open}) =>
        Scaffold(
          body: EventOverviewTab(
            event: _event,
            summary: s,
            payment: null,
            isAdmin: admin,
            onOpen: open ?? (_) {},
          ),
        );

    testWidgets('a servant sees the prep asked of them and opens the preps tab',
        (t) async {
      EventHubTab? opened;
      await _pump(
        t,
        overview(const EventHubSummary(myPrepsTodo: 1, myPrepsReturned: 1),
            open: (tab) => opened = tab),
      );
      expect(find.text(AppStrings.waitingOnYou), findsOneWidget);
      expect(find.text(AppStrings.myPrepsTodo(1)), findsOneWidget);
      expect(find.text(AppStrings.myPrepsReturned(1)), findsOneWidget);
      await t.tap(find.text(AppStrings.myPrepsTodo(1)));
      expect(opened, EventHubTab.preps);
    });

    testWidgets('the admin and the leader see how many preps wait', (t) async {
      await _pump(
          t, overview(const EventHubSummary(prepsPending: 2), admin: true));
      expect(find.text(AppStrings.prepsToReview(2)), findsOneWidget);
      await _pump(
          t, overview(const EventHubSummary(prepsPending: 2, iLead: true)));
      expect(find.text(AppStrings.prepsToReview(2)), findsOneWidget);
      await _pump(t, overview(const EventHubSummary(prepsPending: 2)));
      expect(find.text(AppStrings.prepsToReview(2)), findsNothing);
      expect(find.text(AppStrings.waitingOnYou), findsNothing);
    });
  });

  group('trip facts', () {
    Widget overview(Event e, {int unpaid = 3, VoidCallback? onTripDay}) =>
        Scaffold(
          body: EventOverviewTab(
            event: e,
            summary: null,
            payment: EventPaymentSummary(
                booked: 10, unpaid: unpaid, collected: 100, expected: 200),
            onOpen: (_) {},
            onTripDay: onTripDay,
          ),
        );

    test('are read from the database and kept by copyWith', () {
      final e = Event.fromMap({
        'id': 'e1',
        'title': 'رحلة',
        'event_date': '2026-12-18',
        'cost': 10,
        'created_by': 'a',
        'created_at': '2026-12-01T00:00:00Z',
        'payment_deadline': '2026-12-10',
        'kind': 'trip',
        'place': 'الدير',
        'map_url': 'https://maps.app.goo.gl/x',
        'meet_time': '07:30:00',
        'return_time': '18:00:00',
        'capacity': 40,
      });
      expect(e.paymentDeadline, DateTime(2026, 12, 10));
      expect(e.kind, EventKind.trip);
      expect(e.place, 'الدير');
      expect(e.meetTime, '07:30');
      expect(e.returnTime, '18:00');
      expect(e.capacity, 40);
      final c = e.copyWith(title: 'x');
      expect(c.paymentDeadline, DateTime(2026, 12, 10));
      expect(c.place, 'الدير');
      expect(c.capacity, 40);
      expect(Event.fromMap({'kind': 'party'}).kind, EventKind.activity);
    });

    testWidgets('place, times and seats show when set', (t) async {
      final e = Event.fromMap({
        'id': 'e1',
        'title': 'رحلة',
        'event_date': '2026-12-18',
        'cost': 10,
        'created_by': 'a',
        'created_at': '2026-12-01T00:00:00Z',
        'kind': 'trip',
        'place': 'دير الأنبا بيشوي',
        'meet_time': '07:30',
        'return_time': '18:00',
        'capacity': 12,
      });
      await _pump(t, overview(e));
      expect(find.text('دير الأنبا بيشوي'), findsOneWidget);
      expect(find.textContaining('7:30 ص'), findsOneWidget);
      expect(find.textContaining('6:00 م'), findsOneWidget);
      expect(find.text(AppStrings.eventSeatsOf(10, 12)), findsOneWidget);
      expect(find.text(AppStrings.eventSeatsLeft(2)), findsOneWidget);
    });

    testWidgets('the payment deadline row, and no row without one', (t) async {
      await _pump(t, overview(_event));
      expect(find.text(AppStrings.paymentDeadline), findsNothing);
      await _pump(
          t, overview(_event.copyWith(paymentDeadline: DateTime(2099, 1, 1))));
      expect(find.text(AppStrings.paymentDeadline), findsOneWidget);
      expect(find.text(AppStrings.paymentOverdue), findsNothing);
    });

    testWidgets('a passed day with people still unpaid is marked overdue',
        (t) async {
      final late = _event.copyWith(paymentDeadline: DateTime(2020, 1, 1));
      await _pump(t, overview(late));
      expect(find.text(AppStrings.paymentOverdue), findsOneWidget);
      await _pump(t, overview(late, unpaid: 0));
      expect(find.text(AppStrings.paymentOverdue), findsNothing);
    });

    testWidgets('the trip day button shows only when given', (t) async {
      var opened = 0;
      await _pump(t, overview(_event));
      expect(find.byKey(const ValueKey('trip-day')), findsNothing);
      await _pump(t, overview(_event, onTripDay: () => opened++));
      await t.tap(find.byKey(const ValueKey('trip-day')));
      expect(opened, 1);
    });
  });

  group('countdown and readiness', () {
    final today = DateTime(2026, 12, 10);
    test('labels', () {
      expect(countdownLabel(DateTime(2026, 12, 10), today: today),
          AppStrings.eventToday);
      expect(countdownLabel(DateTime(2026, 12, 11), today: today),
          AppStrings.eventTomorrow);
      expect(countdownLabel(DateTime(2026, 12, 15), today: today),
          AppStrings.eventDaysLeft(5));
      expect(countdownLabel(DateTime(2026, 12, 9), today: today),
          AppStrings.eventDaysAgo(1));
      expect(isTripDayWindow(DateTime(2026, 12, 11), today: today), isTrue);
      expect(isTripDayWindow(DateTime(2026, 12, 12), today: today), isFalse);
      expect(formatTime('07:05'), '7:05 ص');
      expect(formatTime('12:00'), '12:00 م');
      expect(formatTime('00:30'), '12:30 ص');
    });

    test('readiness averages the parts that exist', () {
      expect(readiness(null, null), isNull);
      expect(readiness(const EventHubSummary(jobsDone: 1, jobsTotal: 2), null),
          0.5);
      expect(
          readiness(
            const EventHubSummary(
                jobsDone: 1, jobsTotal: 2, prepsAccepted: 1, prepsTotal: 1),
            const EventPaymentSummary(booked: 4, unpaid: 4),
          ),
          0.5);
    });
  });

  test('EventHubSummary reads the database answer', () {
    final s = EventHubSummary.fromMap({
      'jobs_done': 3,
      'jobs_total': 6,
      'jobs_unassigned': 1,
      'preps_accepted': 2,
      'preps_total': 5,
      'preps_pending': 2,
      'my_open_jobs': 1,
      'my_preps_todo': 1,
      'my_preps_returned': 0,
      'my_rsvp': 0,
      'can_check_in': true,
      'checked_in': 7,
      'booked': 20,
    });
    expect(s.jobsTotal, 6);
    expect(s.jobsUnassigned, 1);
    expect(s.prepsPending, 2);
    expect(s.myPrepsTodo, 1);
    expect(s.needsAdmin, isTrue);
    expect(s.needsMe, isTrue);
    expect(s.myRsvp, 0);
    expect(s.involvesMe, isTrue);
    expect(s.canCheckIn, isTrue);
    expect(s.checkedIn, 7);
    expect(s.booked, 20);
    expect(EventHubSummary.fromMap(const {}).involvesMe, isFalse);
  });

  group('a conference that stays over', () {
    Widget overview(Event e) => Scaffold(
          body: EventOverviewTab(
            event: e,
            summary: null,
            payment: null,
            onOpen: (_) {},
            today: DateTime(2026, 12, 20),
          ),
        );

    Event conf({String? back}) => Event.fromMap({
          'id': 'c1',
          'title': 'مؤتمر الشتاء',
          'event_date': '2027-01-07',
          'cost': 300,
          'created_by': 'a',
          'created_at': '2026-12-01T00:00:00Z',
          'kind': 'conference',
          if (back != null) 'return_date': back,
        });

    test('reads the return day; none means the same day', () {
      final e = conf(back: '2027-01-09');
      expect(e.returnDate, DateTime(2027, 1, 9));
      expect(e.endDate, DateTime(2027, 1, 9));
      expect(e.isMultiDay, isTrue);
      expect(e.copyWith(title: 'x').returnDate, DateTime(2027, 1, 9));
      expect(conf().isMultiDay, isFalse);
      expect(conf().endDate, DateTime(2027, 1, 7));
    });

    test('the date reads as a range', () {
      expect(eventDateText(conf(back: '2027-01-09')), '7 ← 9 يناير 2027');
      expect(eventDateText(conf()), '7 يناير 2027');
    });

    test('on its second day it is ongoing, then counted from the return', () {
      final e = conf(back: '2027-01-09');
      expect(eventCountdown(e, today: DateTime(2027, 1, 5)),
          AppStrings.eventDaysLeft(2));
      expect(eventCountdown(e, today: DateTime(2027, 1, 8)),
          AppStrings.eventOngoing);
      expect(eventCountdown(e, today: DateTime(2027, 1, 12)),
          AppStrings.eventDaysAgo(3));
      expect(isOngoing(e, today: DateTime(2027, 1, 7)), isFalse,
          reason: 'the first day is «النهارده»');
    });

    test('the bus list stays open until the day after the return', () {
      final e = conf(back: '2027-01-09');
      bool open(DateTime d) =>
          isTripDayWindow(e.eventDate, until: e.endDate, today: d);
      expect(open(DateTime(2027, 1, 5)), isFalse);
      expect(open(DateTime(2027, 1, 6)), isTrue);
      expect(open(DateTime(2027, 1, 8)), isTrue);
      expect(open(DateTime(2027, 1, 10)), isTrue);
      expect(open(DateTime(2027, 1, 11)), isFalse);
    });

    test('it stays with the coming ones while it is on', () {
      final e = conf(back: '2027-01-09');
      expect(eventsFor(EventsView.upcoming, [e], today: DateTime(2027, 1, 8)),
          [e]);
      expect(
          eventsFor(EventsView.past, [e], today: DateTime(2027, 1, 10)), [e]);
    });

    testWidgets('the facts card shows the return day and how many days',
        (t) async {
      await _pump(t, overview(conf(back: '2027-01-09')));
      expect(find.text(AppStrings.eventReturnDayLabel), findsOneWidget);
      expect(find.textContaining(AppStrings.eventDaysCount(3)), findsOneWidget);
    });
  });

  test('the spiritual day is a kind of its own', () {
    expect(EventKind.of('spiritual'), EventKind.spiritual);
    expect(EventKind.spiritual.label, 'يوم روحي');
  });
}
