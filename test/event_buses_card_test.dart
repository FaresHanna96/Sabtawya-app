// «التوزيع» on the bus screen: helpers first, the labelled count, the
// classes left with no bus by name, a status per bus, and who may change
// what.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/repositories/event_hub_repository.dart';
import 'package:sabtawya/features/events/event_buses_card.dart';
import 'package:sabtawya/features/events/event_overview_tab.dart';

class _Repo extends EventHubRepository {
  _Repo(this.plan);
  EventBusPlan plan;
  final counts = <int>[];

  @override
  Future<EventBusPlan> buses(String eventId) async => plan;

  @override
  Future<List<HubServant>> servants() async =>
      const [(id: 's1', name: 'أبونا مينا')];

  @override
  Future<void> setBusCount(String eventId, int count) async {
    counts.add(count);
    plan = EventBusPlan(classes: plan.classes, buses: [
      for (var n = 1; n <= count; n++) EventBus(id: 'b$n', number: n),
    ]);
  }
}

const _classes = [
  BusClass(id: 'a', name: 'أولى', booked: 5),
  BusClass(id: 'b', name: 'تانية', booked: 3),
];

Future<void> _pump(WidgetTester t, _Repo repo, {bool canEdit = true}) async {
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SingleChildScrollView(
          // A new card each time: a second pump loads its own plan.
          child: EventBusesCard(
              key: UniqueKey(), eventId: 'e1', canEdit: canEdit, repo: repo),
        ),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('helpers come first, then the labelled count', (t) async {
    await _pump(t, _Repo(const EventBusPlan(classes: _classes)));
    final helpers = t.getTopLeft(find.text(AppStrings.busesHelpers)).dy;
    final count = t.getTopLeft(find.text(AppStrings.busesCount)).dy;
    expect(helpers, lessThan(count));
    expect(find.text(AppStrings.busesNone), findsOneWidget);
  });

  testWidgets('a new bus says what it lacks and offers both', (t) async {
    final repo = _Repo(const EventBusPlan(classes: _classes));
    await _pump(t, repo);
    await t.tap(find.byKey(const Key('bus-add')));
    await t.pumpAndSettle();
    expect(repo.counts, [1]);
    expect(find.text(AppStrings.busName(1)), findsOneWidget);
    expect(find.text(AppStrings.busNeedsLeader), findsOneWidget);
    expect(find.text(AppStrings.busNeedsClasses), findsOneWidget);
    expect(find.text(AppStrings.busPickLeader), findsOneWidget);
    expect(find.text(AppStrings.busAddClasses), findsOneWidget);
    // The classes on no bus, by name.
    expect(find.text(AppStrings.busesClassesMissing(['أولى', 'تانية'])),
        findsOneWidget);
    // No repeated «من غير مسؤول» line above the buses.
    expect(find.textContaining(AppStrings.busesNoLeader), findsNothing);
  });

  testWidgets('«اختار المسؤول» opens the servant picker', (t) async {
    final repo = _Repo(const EventBusPlan(
        classes: _classes, buses: [EventBus(id: 'b1', number: 1)]));
    await _pump(t, repo);
    await t.tap(find.text(AppStrings.busPickLeader));
    await t.pumpAndSettle();
    expect(find.textContaining(AppStrings.busesPickLeader), findsOneWidget);
    expect(find.text('أبونا مينا'), findsOneWidget);
  });

  const ready = EventBusPlan(classes: _classes, buses: [
    EventBus(
        id: 'b1',
        number: 1,
        leaderId: 's1',
        leaderName: 'أبونا مينا',
        classIds: ['a', 'b']),
  ]);

  testWidgets('a bus with a leader and classes is «جاهز»', (t) async {
    await _pump(t, _Repo(ready));
    expect(find.text(AppStrings.busReady), findsOneWidget);
    expect(find.text('أبونا مينا'), findsOneWidget);
    expect(find.text('أولى'), findsOneWidget);
    expect(find.text('تانية'), findsOneWidget);
    expect(find.text(AppStrings.busesKids(8)), findsOneWidget);
    expect(find.text(AppStrings.busEditClasses), findsOneWidget);
    expect(find.byKey(const Key('buses-missing')), findsNothing);
  });

  testWidgets('read only: the same facts, no buttons', (t) async {
    await _pump(t, _Repo(ready), canEdit: false);
    expect(find.text('أبونا مينا'), findsOneWidget);
    // A reader gets their own bus only, so no count of the trip's buses.
    expect(find.text(AppStrings.busesCount), findsNothing);
    expect(find.byKey(const Key('bus-add')), findsNothing);
    expect(find.text(AppStrings.busEditClasses), findsNothing);

    await _pump(
        t,
        _Repo(const EventBusPlan(
            classes: _classes, buses: [EventBus(id: 'b1', number: 1)])),
        canEdit: false);
    expect(find.text(AppStrings.busPickLeader), findsNothing);
    expect(find.text(AppStrings.busAddClasses), findsNothing);
    // No helpers and no leader: both say «لسه محدش».
    expect(find.text(AppStrings.busNobody), findsNWidgets(2));
    expect(find.text(AppStrings.busNoClassesShort), findsOneWidget);
  });

  testWidgets('a reader with no bus is told about their class', (t) async {
    await _pump(t, _Repo(const EventBusPlan()), canEdit: false);
    expect(find.text(AppStrings.busesNotMine), findsOneWidget);
    expect(find.text(AppStrings.busesNone), findsNothing);
  });

  test('the bus step is done once every class rides a led bus', () {
    final event = Event(
      id: 'e1',
      title: 'رحلة',
      eventDate: DateTime(2026, 12, 18),
      cost: 0,
      createdBy: 'a',
      createdAt: DateTime(2026, 12, 1),
      kind: EventKind.trip,
    );
    PrepStep last(EventHubSummary s) =>
        prepSteps(event, s, null, today: DateTime(2026, 12, 10)).last;

    expect(last(const EventHubSummary()).state, PrepStepState.todo);
    expect(last(const EventHubSummary()).hint, AppStrings.busesNone);
    final half = last(const EventHubSummary(busesTotal: 2, classesNoBus: 1));
    expect(half.state, PrepStepState.started);
    expect(half.hint, AppStrings.busesClassesLeft(1));
    expect(
        last(const EventHubSummary(busesTotal: 2)).state, PrepStepState.done);
    expect(last(const EventHubSummary()).label, 'الأتوبيسات');

    // «هيحتاج أتوبيسات» off: no boarding step at all.
    final noBuses = Event(
      id: 'e2',
      title: 'يوم',
      eventDate: DateTime(2026, 12, 18),
      cost: 0,
      createdBy: 'a',
      createdAt: DateTime(2026, 12, 1),
      kind: EventKind.trip,
      busesNeeded: false,
    );
    expect(
        prepSteps(noBuses, const EventHubSummary(), null).map((s) => s.label),
        isNot(contains(AppStrings.eventStepDay)));
  });
}
