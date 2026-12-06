import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/features/events/event_detail_screen.dart';
import 'package:sabtawya/features/events/event_overview_tab.dart';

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
    builder: (context, app) =>
        Directionality(textDirection: TextDirection.rtl, child: app!),
    home: home,
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the hub has the overview, jobs and payments tabs, on the one asked',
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
        leaderLoader: (_) async => false,
      ),
    );
    expect(find.text(AppStrings.eventTabOverview), findsOneWidget);
    expect(find.text(AppStrings.eventTabResponsibilities), findsOneWidget);
    expect(find.text(AppStrings.eventTabPreps), findsOneWidget);
    expect(find.text(AppStrings.eventTabPayments), findsOneWidget);
    expect(find.text('PAYMENTS-BODY'), findsOneWidget);
    expect(find.text('OVERVIEW-BODY'), findsNothing);

    await t.tap(find.text(AppStrings.eventTabOverview));
    await t.pumpAndSettle();
    expect(find.text('OVERVIEW-BODY'), findsOneWidget);

    await t.tap(find.text(AppStrings.eventTabPreps));
    await t.pumpAndSettle();
    expect(find.text('PREPS-BODY'), findsOneWidget);
  });

  testWidgets('without a summary the overview shows no jobs or preps cards',
      (t) async {
    await _pump(
      t,
      Scaffold(
        body: EventOverviewTab(
          event: _event,
          summary: null,
          payment: const EventPaymentSummary(
              booked: 15, unpaid: 9, collected: 980, expected: 2850),
          onOpen: (_) {},
        ),
      ),
    );
    expect(find.text('يوم في الدير'), findsOneWidget);
    expect(find.text(AppStrings.eventTabResponsibilities), findsNothing);
    expect(find.text(AppStrings.eventTabPreps), findsNothing);
    expect(find.text(AppStrings.eventTabPayments), findsOneWidget);
  });

  testWidgets('tapping the money card opens the payments tab', (t) async {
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
    await t.tap(find.text(AppStrings.eventTabPayments));
    expect(opened, EventHubTab.payments);
  });

  testWidgets('with a summary the overview shows jobs and preps progress',
      (t) async {
    await _pump(
      t,
      Scaffold(
        body: EventOverviewTab(
          event: _event,
          summary: const EventHubSummary(
            jobsDone: 3,
            jobsTotal: 6,
            prepsAccepted: 2,
            prepsTotal: 5,
          ),
          payment: null,
          onOpen: (_) {},
        ),
      ),
    );
    expect(find.text('3 / 6'), findsOneWidget);
    expect(find.text('2 / 5'), findsOneWidget);
  });

  testWidgets('the overview names the leader, and only the admin can change it',
      (t) async {
    var picked = 0;
    Widget overview({required bool admin, String? leader}) => Scaffold(
          body: EventOverviewTab(
            event: _event,
            summary: EventHubSummary(leaderId: leader == null ? null : 'l1', leaderName: leader),
            payment: null,
            isAdmin: admin,
            onOpen: (_) {},
            onPickLeader: () => picked++,
          ),
        );

    await _pump(t, overview(admin: false, leader: 'مينا القائد'));
    expect(find.text('مينا القائد'), findsOneWidget);
    expect(find.text(AppStrings.eventLeader), findsOneWidget);
    await t.tap(find.text('مينا القائد'));
    expect(picked, 0, reason: 'a servant cannot change the leader');

    await _pump(t, overview(admin: true));
    expect(find.text(AppStrings.eventNoLeader), findsOneWidget);
    await t.tap(find.text(AppStrings.eventNoLeader));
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

  group('what waits for the viewer', () {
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
      expect(find.text('• ${AppStrings.myPrepsTodo(1)}'), findsOneWidget);
      expect(find.text('• ${AppStrings.myPrepsReturned(1)}'), findsOneWidget);
      await t.tap(find.text('• ${AppStrings.myPrepsTodo(1)}'));
      expect(opened, EventHubTab.preps);
    });

    testWidgets('the admin and the leader see how many preps wait',
        (t) async {
      await _pump(t, overview(const EventHubSummary(prepsPending: 2), admin: true));
      expect(find.text('• ${AppStrings.prepsToReview(2)}'), findsOneWidget);
      await _pump(t, overview(const EventHubSummary(prepsPending: 2, iLead: true)));
      expect(find.text('• ${AppStrings.prepsToReview(2)}'), findsOneWidget);
      await _pump(t, overview(const EventHubSummary(prepsPending: 2)));
      expect(find.text('• ${AppStrings.prepsToReview(2)}'), findsNothing);
    });
  });

  group('the payment deadline', () {
    Widget overview(Event e, {int unpaid = 3}) => Scaffold(
          body: EventOverviewTab(
            event: e,
            summary: null,
            payment: EventPaymentSummary(
                booked: 10, unpaid: unpaid, collected: 100, expected: 200),
            onOpen: (_) {},
          ),
        );

    test('is read from the database and kept by copyWith', () {
      final e = Event.fromMap({
        'id': 'e1',
        'title': 'رحلة',
        'event_date': '2026-12-18',
        'cost': 10,
        'created_by': 'a',
        'created_at': '2026-12-01T00:00:00Z',
        'payment_deadline': '2026-12-10',
      });
      expect(e.paymentDeadline, DateTime(2026, 12, 10));
      expect(e.copyWith(title: 'x').paymentDeadline, DateTime(2026, 12, 10));
    });

    testWidgets('the overview shows the day, and no row without one',
        (t) async {
      await _pump(t, overview(_event));
      expect(find.textContaining(AppStrings.paymentDeadline), findsNothing);
      await _pump(
          t, overview(_event.copyWith(paymentDeadline: DateTime(2099, 1, 1))));
      expect(find.textContaining(AppStrings.paymentDeadline), findsOneWidget);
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
    });
    expect(s.jobsTotal, 6);
    expect(s.jobsUnassigned, 1);
    expect(s.prepsPending, 2);
    expect(s.myPrepsTodo, 1);
    expect(s.needsAdmin, isTrue);
    expect(s.needsMe, isTrue);
  });
}
