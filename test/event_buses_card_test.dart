// «توزيع الأتوبيسات» on the «المهام» tab: the count, the leaders, the classes
// left with no bus, and who may change them.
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
        body: EventBusesCard(eventId: 'e1', canEdit: canEdit, repo: repo),
      ),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('adding a bus asks for its leader and classes', (t) async {
    final repo = _Repo(const EventBusPlan(classes: _classes));
    await _pump(t, repo);
    expect(find.text(AppStrings.busesNone), findsOneWidget);

    await t.tap(find.byIcon(Icons.add_circle_outline_rounded));
    await t.pumpAndSettle();
    expect(repo.counts, [1]);
    expect(find.text(AppStrings.busName(1)), findsOneWidget);
    expect(find.text(AppStrings.busesNoLeader), findsOneWidget);
    expect(find.text('• ${AppStrings.busesClassesLeft(2)}'), findsOneWidget);
  });

  testWidgets('a bus shows its leader, classes and children', (t) async {
    final repo = _Repo(const EventBusPlan(classes: _classes, buses: [
      EventBus(
          id: 'b1',
          number: 1,
          leaderId: 's1',
          leaderName: 'أبونا مينا',
          classIds: ['a', 'b']),
    ]));
    await _pump(t, repo, canEdit: false);
    expect(find.text('أبونا مينا'), findsOneWidget);
    expect(find.text('أولى، تانية'), findsOneWidget);
    expect(find.text(AppStrings.busesKids(8)), findsOneWidget);
    // Not the admin or the trip's leader: nothing to change.
    expect(find.byIcon(Icons.add_circle_outline_rounded), findsNothing);
    expect(find.byIcon(Icons.edit_rounded), findsNothing);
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
    expect(last(const EventHubSummary(busesTotal: 2)).state,
        PrepStepState.done);
    expect(last(const EventHubSummary()).label, 'تسجيل الركوب');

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
        prepSteps(noBuses, const EventHubSummary(), null)
            .map((s) => s.label),
        isNot(contains(AppStrings.eventStepDay)));
  });
}
