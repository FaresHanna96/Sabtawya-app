// Trips and competitions for a خادم who was given extra rights.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/app_notification.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/models/event_hub.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/data/supabase/db.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';
import 'package:sabtawya/features/classes/classes_screen.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/features/events/events_screen.dart';
import 'package:sabtawya/features/events/event_detail_screen.dart';
import 'package:sabtawya/features/home/more_entries.dart';
import 'package:sabtawya/features/notifications/notification_router.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/permission_session.dart';

List<String> _ids(Iterable<MoreEntry> entries) => [
      for (final e in entries) e.id,
    ];

Map<String, dynamic> _balance(String child, String name, String classId) => {
      'event_id': 'e',
      'child_id': child,
      'child_name': name,
      'class_id': classId,
      'cost': 10,
      'total_paid': 0,
      'remaining': 10,
    };

void main() {
  group('المزيد', () {
    test('a class or the switch adds المسابقة for a خادم', () {
      expect(
        _ids(MoreCatalog.entriesFor(MoreRole.servant, competitions: true)),
        contains('competitions'),
      );
      expect(
        _ids(MoreCatalog.topFor(MoreRole.servant, competitions: true)),
        isNot(contains('competitions')),
      );
      expect(
        [
          for (final (_, rows) in MoreCatalog.groupsFor(MoreRole.servant,
              competitions: true))
            ..._ids(rows)
        ],
        contains('competitions'),
      );
    });

    test('without either a خادم does not see it', () {
      expect(_ids(MoreCatalog.entriesFor(MoreRole.servant)),
          isNot(contains('competitions')));
    });
  });

  group('a new competition notice', () {
    Future<NotificationTarget> route(bool can) => notificationTarget(
          AppNotification(
            id: 'n',
            kind: 'competition_added',
            title: 't',
            body: 'b',
            createdAt: DateTime(2026, 12, 1),
          ),
          viewer: NotificationViewer(canManageCompetitions: can),
        );

    test('opens the competitions with the switch', () async {
      final target = await route(true);
      expect(target, isA<OpenScreen>());
      expect((target as OpenScreen).screen, isA<CompetitionsScreen>());
    });

    test('is only text without it', () async {
      expect(await route(false), isA<ShowText>());
    });
  });

  group('a notice about a new permission', () {
    Future<NotificationTarget> route(String kind,
            [NotificationViewer viewer = const NotificationViewer(
                canManageCompetitions: true)]) =>
        notificationTarget(
          AppNotification(
            id: 'n',
            kind: kind,
            title: 't',
            body: 'b',
            createdAt: DateTime(2026, 12, 1),
          ),
          viewer: viewer,
        );

    for (final (kind, screen) in <(String, TypeMatcher<Object>)>[
      ('permission_view_all_classes', isA<ClassesScreen>()),
      ('permission_attendance_all', isA<AttendanceScreen>()),
      ('permission_competitions', isA<CompetitionsScreen>()),
      ('permission_events_all', isA<EventsScreen>()),
      ('permission_events_create', isA<EventsScreen>()),
    ]) {
      test('$kind opens its page', () async {
        final target = await route(kind);
        expect(target, isA<OpenScreen>());
        expect((target as OpenScreen).screen, screen);
      });
    }

    test('a competitions notice after the right was taken back is only text',
        () async {
      expect(
        await route('permission_competitions', const NotificationViewer()),
        isA<ShowText>(),
      );
    });
  });

  group('a trip', () {
    late SupabaseClient client;

    setUp(() {
      client = SupabaseClient(
        'https://example.supabase.co',
        'key',
        httpClient: MockClient((request) async {
          final body = request.url.path.endsWith('/v_child_event_balances')
              ? [
                  _balance('k1', 'مينا عادل', 'c1'),
                  _balance('k2', 'مارك سامي', 'c2'),
                ]
              : <Object>[];
          return http.Response.bytes(
            utf8.encode(jsonEncode(body)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
            request: request,
          );
        }),
        postgrestOptions: const PostgrestClientOptions(retryEnabled: false),
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      Db.testClient = client;
    });

    tearDown(() async {
      Db.testClient = null;
      await client.dispose();
    });

    Future<void> open(
        WidgetTester tester, Set<ServantPermission> permissions) async {
      tester.view.physicalSize = const Size(800, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
        create: (_) => PermissionSession(permissions: permissions),
        child: MaterialApp(
          theme: AppTheme.light(),
          builder: (context, app) =>
              Directionality(textDirection: TextDirection.rtl, child: app!),
          home: EventDetailScreen(
            initialTab: EventHubTab.payments,
            event: Event(
              id: 'e',
              title: 'رحلة',
              eventDate: DateTime(2026, 12, 5),
              cost: 10,
              createdBy: 'a',
              createdAt: DateTime(2026, 11, 1),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Future<void> openList(
        WidgetTester tester, PermissionSession session) async {
      await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
        create: (_) => session,
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const EventsScreen(),
        ),
      ));
      // Not pumpAndSettle: the empty page keeps moving.
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('the switch offers «إضافة نشاط», and no edit or delete',
        (tester) async {
      await openList(tester,
          PermissionSession(permissions: {ServantPermission.eventsCreate}));
      expect(find.text(AppStrings.eventNew), findsOneWidget);
      expect(find.byType(PopupMenuButton), findsNothing);
    });

    testWidgets('a خادم عام is offered it too', (tester) async {
      await openList(
          tester, PermissionSession(role: AppRole.generalServant));
      expect(find.text(AppStrings.eventNew), findsOneWidget);
    });

    testWidgets('a plain خادم is not', (tester) async {
      await openList(tester, PermissionSession(permissions: const {}));
      expect(find.text(AppStrings.eventNew), findsNothing);
    });

    testWidgets('«كل الفصول» alone does not list other classes as unpaid',
        (tester) async {
      await open(tester, {ServantPermission.viewAllClasses});
      expect(find.text('مينا عادل'), findsOneWidget);
      expect(find.text('مارك سامي'), findsNothing);
    });

    testWidgets('«رحلات كل الفصول» lists them', (tester) async {
      await open(tester, {
        ServantPermission.viewAllClasses,
        ServantPermission.eventsAll,
      });
      expect(find.text('مينا عادل'), findsOneWidget);
      expect(find.text('مارك سامي'), findsOneWidget);
    });
  });
}
