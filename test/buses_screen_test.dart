// «الأتوبيسات»: one screen, «التوزيع» and «الركوب», the tab it opens on, and
// the helpers who edit the buses with the admin and the leader.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/data/repositories/event_repository.dart';
import 'package:sabtawya/features/events/buses_screen.dart';
import 'package:sabtawya/features/events/event_buses_card.dart';

Event _trip(DateTime day, {DateTime? back}) => Event(
      id: 'e1',
      title: 'رحلة الدير',
      eventDate: day,
      returnDate: back,
      cost: 100,
      createdBy: 'a',
      createdAt: DateTime(2026, 12, 1),
      kind: EventKind.conference,
      busesNeeded: true,
    );

class _Hub extends EventHubRepository {
  _Hub(this.plan);
  EventBusPlan plan;
  final helperCalls = <List<String>>[];

  @override
  Future<EventBusPlan> buses(String eventId) async => plan;

  @override
  Future<List<HubServant>> servants() async =>
      const [(id: 's1', name: 'مينا'), (id: 's2', name: 'سارة')];

  @override
  Future<void> setBusHelpers(String eventId, List<String> servantIds) async =>
      helperCalls.add(servantIds);
}

class _Trips extends EventRepository {
  @override
  Future<List<TripRider>> checkins(String eventId) async => const [
        TripRider(
            childId: 'c1',
            childName: 'كيرلس',
            classId: 'a',
            className: 'فصل a',
            checked: false),
      ];
}

const _plan = EventBusPlan(
  buses: [EventBus(id: 'b1', number: 1)],
  classes: [BusClass(id: 'a', name: 'أولى', booked: 1)],
  helpers: [(id: 's1', name: 'مينا')],
);

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: home,
  ));
  await t.pumpAndSettle();
}

void main() {
  group('which tabs', () {
    test('only «التوزيع» for whoever cannot tick', () {
      expect(busTabs(canTick: false), [BusTab.plan]);
      expect(busTabs(canTick: true), [BusTab.plan, BusTab.boarding]);
    });

    test('opens on «الركوب» every day of the trip, «التوزيع» otherwise', () {
      final conf = _trip(DateTime(2027, 1, 10), back: DateTime(2027, 1, 12));
      const both = [BusTab.plan, BusTab.boarding];
      expect(openingBusTab(both, conf, today: DateTime(2027, 1, 11)),
          BusTab.boarding);
      expect(openingBusTab(both, conf, today: DateTime(2027, 1, 12)),
          BusTab.boarding);
      expect(
          openingBusTab(both, conf, today: DateTime(2027, 1, 14)), BusTab.plan);
      expect(
          openingBusTab(both, conf, today: DateTime(2027, 1, 1)), BusTab.plan);
      expect(
          openingBusTab(const [BusTab.plan], conf,
              today: DateTime(2027, 1, 11)),
          BusTab.plan);
    });
  });

  group('the screen', () {
    testWidgets('no tab bar for whoever only looks at the plan', (t) async {
      await _pump(
        t,
        BusesScreen(
          event: _trip(DateTime(2027, 1, 10)),
          canEdit: false,
          canTick: false,
          canPickHelpers: false,
          hubRepo: _Hub(_plan),
          repo: _Trips(),
          today: DateTime(2027, 1, 10),
        ),
      );
      expect(find.text(AppStrings.busesScreenTitle), findsOneWidget);
      expect(find.byType(TabBar), findsNothing);
      expect(find.text(AppStrings.busName(1)), findsOneWidget);
    });

    testWidgets('both tabs, on «الركوب» on the day', (t) async {
      await _pump(
        t,
        BusesScreen(
          event: _trip(DateTime(2027, 1, 10)),
          canEdit: true,
          canTick: true,
          canPickHelpers: true,
          hubRepo: _Hub(_plan),
          repo: _Trips(),
          today: DateTime(2027, 1, 10),
        ),
      );
      expect(find.text(AppStrings.busesTabPlan), findsOneWidget);
      expect(find.text(AppStrings.busesTabBoarding), findsOneWidget);
      // The boarding list is showing.
      expect(find.text('كيرلس'), findsOneWidget);

      await t.tap(find.text(AppStrings.busesTabPlan));
      await t.pumpAndSettle();
      expect(find.byType(EventBusesCard), findsOneWidget);
    });
  });

  test('myBusNumber: the bus whose leader I am, else none', () {
    const plan = EventBusPlan(buses: [
      EventBus(id: 'b1', number: 1, leaderId: 's1'),
      EventBus(id: 'b2', number: 2, leaderId: 'me'),
    ]);
    expect(myBusNumber(plan, 'me'), 2);
    expect(myBusNumber(plan, 'someone'), isNull);
    expect(myBusNumber(plan, null), isNull);
    expect(myBusNumber(const EventBusPlan(), 'me'), isNull);
  });

  group('the helpers row', () {
    Future<_Hub> pumpCard(WidgetTester t, {required bool canPick}) async {
      final hub = _Hub(_plan);
      await _pump(
        t,
        Scaffold(
          body: EventBusesCard(
            eventId: 'e1',
            canEdit: true,
            canPickHelpers: canPick,
            repo: hub,
          ),
        ),
      );
      return hub;
    }

    testWidgets('the admin or the leader picks them', (t) async {
      await pumpCard(t, canPick: true);
      expect(find.text(AppStrings.busesHelpers), findsOneWidget);
      expect(find.textContaining('مينا'), findsOneWidget);
      expect(find.text(AppStrings.busesHelpersPick), findsOneWidget);
    });

    testWidgets('a helper sees them, without the picker', (t) async {
      await pumpCard(t, canPick: false);
      expect(find.textContaining('مينا'), findsOneWidget);
      expect(find.text(AppStrings.busesHelpersPick), findsNothing);
    });

    testWidgets('nobody yet says so', (t) async {
      final hub = _Hub(const EventBusPlan());
      await _pump(
        t,
        Scaffold(
          body: EventBusesCard(
              eventId: 'e1', canEdit: true, canPickHelpers: true, repo: hub),
        ),
      );
      expect(find.text(AppStrings.busesHelpersNone), findsOneWidget);
    });
  });
}
