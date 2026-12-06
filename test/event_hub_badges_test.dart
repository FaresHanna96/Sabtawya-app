import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/config/whats_new.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/features/events/event_hub_badges.dart';

final _event = Event(
  id: 'e1',
  title: 'رحلة الدير',
  eventDate: DateTime(2026, 12, 18),
  cost: 10,
  createdBy: 'a',
  createdAt: DateTime(2026, 12, 1),
);

Future<void> _pump(WidgetTester t, Widget child, {double scale = 1}) async {
  t.view.physicalSize = const Size(320, 700);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(body: child),
  ));
  await t.pump();
}

void main() {
  group('EventHubBadges', () {
    testWidgets('shows jobs and preps progress', (t) async {
      await _pump(
        t,
        const EventHubBadges(
          summary: EventHubSummary(
              jobsDone: 3, jobsTotal: 6, prepsAccepted: 2, prepsTotal: 5),
        ),
        scale: 1.5,
      );
      expect(find.text('3/6'), findsOneWidget);
      expect(find.text('2/5'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('a missing or empty summary draws nothing', (t) async {
      await _pump(t, const EventHubBadges(summary: null));
      expect(find.byType(Text), findsNothing);
      await _pump(t, const EventHubBadges(summary: EventHubSummary()));
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('only the part that exists is shown', (t) async {
      await _pump(
        t,
        const EventHubBadges(
            summary: EventHubSummary(jobsDone: 1, jobsTotal: 2)),
      );
      expect(find.text('1/2'), findsOneWidget);
      expect(find.byIcon(Icons.auto_stories_outlined), findsNothing);
    });
  });

  group('EventDutiesCard', () {
    testWidgets('names the activity a servant has something open in',
        (t) async {
      Event? opened;
      await _pump(
        t,
        EventDutiesCard(
          events: [_event],
          summaries: const {
            'e1': EventHubSummary(myOpenJobs: 2, myPrepsTodo: 1),
          },
          onOpen: (e) => opened = e,
        ),
      );
      expect(find.text(AppStrings.eventDutiesTitle('رحلة الدير')),
          findsOneWidget);
      await t.tap(find.text(AppStrings.eventDutiesTitle('رحلة الدير')));
      expect(opened?.id, 'e1');
    });

    testWidgets('nothing at all when nothing is open', (t) async {
      await _pump(
        t,
        EventDutiesCard(
          events: [_event],
          summaries: const {'e1': EventHubSummary(jobsTotal: 3, jobsDone: 3)},
          onOpen: (_) {},
        ),
      );
      expect(find.byType(Text), findsNothing);
    });
  });

  test('the release notes tell about the event hub', () {
    final items = kWhatsNew[79];
    expect(items, isNotNull);
    expect(items!.any((i) => i.title.contains('النشاط')), isTrue);
  });
}
