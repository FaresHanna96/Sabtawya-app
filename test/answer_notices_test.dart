import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/announcement.dart';
import 'package:sabtawya/data/models/app_notification.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/announcements/announcement_card.dart';
import 'package:sabtawya/features/announcements/announcements_screen.dart';
import 'package:sabtawya/features/events/event_detail_screen.dart';
import 'package:sabtawya/features/events/events_screen.dart';
import 'package:sabtawya/features/notifications/notification_router.dart';
import 'package:sabtawya/features/notifications/notifications_screen.dart';

final _event = Event(
  id: 'e',
  title: 'رحلة',
  eventDate: DateTime(2026, 12, 12),
  cost: 10,
  createdBy: 'a',
  createdAt: DateTime(2026, 11, 1),
);

class _Lookups extends NotificationLookups {
  const _Lookups();

  @override
  Future<Event?> event(String id) async => id == 'e' ? _event : null;
}

AppNotification _n(String kind, {String? ref}) => AppNotification(
      id: '1',
      kind: kind,
      title: 'ردّ جديد على سؤالك 🗳️',
      body: 'مينا: «جاي» — رحلة',
      createdAt: DateTime(2026, 12, 5, 18),
      refId: ref,
    );

Future<NotificationTarget> _route(AppNotification n, {bool admin = false}) =>
    notificationTarget(
      n,
      viewer: NotificationViewer(isAdmin: admin),
      lookups: const _Lookups(),
    );

Announcement _withPoll({List<int> counts = const [3, 1, 0]}) => Announcement(
      id: 'a',
      title: 'رحلة الشتا',
      body: 'مين جاي؟',
      audience: AnnouncementAudience.servants,
      classNames: const [],
      createdAt: DateTime.now(),
      recipients: 6,
      readCount: 5,
      pollOptions: AppStrings.rsvpChoices,
      answeredCount: 4,
      pollCounts: counts,
    );

void main() {
  group('a notice about an answer', () {
    test('the admin lands on that announcement in «الإعلانات»', () async {
      final target = await _route(_n('poll_answer', ref: 'a'), admin: true);
      final screen = (target as OpenScreen).screen;
      expect(screen, isA<AnnouncementsScreen>());
      expect((screen as AnnouncementsScreen).openId, 'a');
    });

    test('anyone else (or no id) just reads the text', () async {
      expect(await _route(_n('poll_answer', ref: 'a')), isA<ShowText>());
      expect(await _route(_n('poll_answer'), admin: true), isA<ShowText>());
    });

    test('«مين جاي؟» opens the event, else the list of events', () async {
      final open = await _route(_n('rsvp_answer', ref: 'e'));
      expect(((open as OpenScreen).screen as EventDetailScreen).event.id, 'e');
      final gone = await _route(_n('rsvp_answer', ref: 'gone'));
      expect((gone as OpenScreen).screen, isA<EventsScreen>());
    });

    test('each kind has an icon of its own', () {
      final icons = {
        for (final k in [
          'poll_answer',
          'rsvp_answer',
          'announcement',
          'poll_reminder',
          'event_rsvp',
        ])
          notificationLook(k).$1.codePoint,
      };
      expect(icons.length, 5);
      expect(notificationLook('poll_answer').$1,
          isNot(notificationLook('unknown').$1));
    });
  });

  group('counts of each choice', () {
    test('are read from the admin\'s list', () {
      final a = Announcement.fromMap({
        'id': 'a',
        'title': 't',
        'body': 'b',
        'audience': 'all',
        'created_at': '2026-12-05T10:00:00Z',
        'poll_options': ['جاي', 'مش جاي'],
        'answered_count': 3,
        'poll_counts': [2, 1],
      });
      expect(a.pollCounts, [2, 1]);
    });

    test('are empty from a database that does not send them', () {
      final a = Announcement.fromMap({
        'id': 'a',
        'title': 't',
        'body': 'b',
        'audience': 'all',
        'created_at': '2026-12-05T10:00:00Z',
        'poll_options': ['جاي', 'مش جاي'],
      });
      expect(a.pollCounts, isEmpty);
    });

    Future<void> pump(WidgetTester t, Announcement a) async {
      t.view.physicalSize = const Size(320, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.6)),
          child: Directionality(textDirection: TextDirection.rtl, child: app!),
        ),
        home: Scaffold(
          body: ListView(children: [
            AnnouncementCard(announcement: a, onTap: () {}, onDelete: () {}),
          ]),
        ),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('show on the card under the question', (t) async {
      await pump(t, _withPoll());
      expect(find.text(AppStrings.optionCount('جاي', 3)), findsOneWidget);
      expect(find.text(AppStrings.optionCount('مش جاي', 1)), findsOneWidget);
      expect(find.text(AppStrings.optionCount('لسه مش عارف', 0)),
          findsOneWidget);
      expect(find.text(AppStrings.answeredOf(4, 6)), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('are left out when the database did not send them',
        (t) async {
      await pump(t, _withPoll(counts: const []));
      expect(find.byType(PollCountsRow), findsNothing);
      expect(find.text(AppStrings.answeredOf(4, 6)), findsOneWidget);
    });
  });
}
