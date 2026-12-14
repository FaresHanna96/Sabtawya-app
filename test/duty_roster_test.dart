import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/duty.dart';
import 'package:sabtawya/features/dashboard/next_saturday_prep_card.dart';
import 'package:sabtawya/features/duty/duty_card.dart';
import 'package:sabtawya/features/duty/duty_history_screen.dart';
import 'package:sabtawya/features/duty/duty_screen.dart';
import 'package:sabtawya/features/notifications/notification_router.dart';
import 'package:sabtawya/data/models/app_notification.dart';

final _day = DutyDay.fromMap({
  'date': '2026-12-05',
  'is_break': false,
  'jobs': [
    {
      'role_id': 'r1',
      'role': 'الباب',
      'servant_id': 'me',
      'servant': 'مارك',
      'turn_servant_id': 'me',
      'edited': false,
    },
    {
      'role_id': 'r2',
      'role': 'المنبر',
      'class_name': 'تالتة',
      'servant_id': 'other',
      'servant': 'ساندرا',
      'edited': true,
    },
    {'role_id': 'r3', 'role': 'صلاة'},
  ],
});

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: child),
        ),
      ),
    );

void main() {
  test('a job of one class names it', () {
    expect(_day.jobs[1].title, 'المنبر • تالتة');
    expect(_day.jobs[2].servant, isNull);
  });

  test('a role lists its servants in turn order', () {
    final role = DutyRole.fromMap({
      'id': 'r1',
      'name': 'الباب',
      'duty_role_members': [
        {'servant_id': 'b', 'sort': 2},
        {'servant_id': 'a', 'sort': 1},
      ],
    });
    expect(role.servantIds, ['a', 'b']);
  });

  testWidgets('a servant sees the names and can change nothing', (tester) async {
    await _pump(tester, DutyBoardView(days: [_day]));
    await tester.pumpAndSettle();
    expect(find.text('مارك'), findsOneWidget);
    expect(find.text(AppStrings.dutyNobody), findsOneWidget);
    expect(find.text(AppStrings.dutyEdited), findsOneWidget);
    expect(find.text(AppStrings.dutyFill), findsNothing);
  });

  testWidgets('the admin fills the roster and taps a name', (tester) async {
    var filled = false;
    DutyJob? tapped;
    await _pump(
      tester,
      DutyBoardView(
        days: [_day, DutyDay(date: DateTime(2026, 12, 12), isBreak: true)],
        onFill: () => filled = true,
        onTapJob: (_, job) => tapped = job,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ساندرا'));
    await tester.scrollUntilVisible(find.text(AppStrings.dutyFill), 200);
    await tester.tap(find.text(AppStrings.dutyFill));
    expect(filled, isTrue);
    expect(tapped?.roleId, 'r2');
    await tester.scrollUntilVisible(find.text(AppStrings.dutyBreak), -100);
    expect(find.text(AppStrings.dutyBreak), findsOneWidget);
  });

  testWidgets('the home card shows only my job', (tester) async {
    await _pump(tester, DutyCard(day: _day, userId: 'me'));
    expect(find.text('الباب'), findsOneWidget);
    expect(find.textContaining(AppStrings.dutyYourTurn), findsOneWidget);
  });

  testWidgets('no job, no card', (tester) async {
    await _pump(tester, DutyCard(day: _day, userId: 'nobody'));
    expect(find.byType(Card), findsNothing);
  });

  testWidgets('history shows the latest Saturday open', (tester) async {
    await _pump(
      tester,
      DutyHistoryView(days: [
        _day,
        DutyDay(date: DateTime(2026, 11, 28), jobs: const [
          DutyJob(roleId: 'r1', role: 'الباب', servant: 'مينا'),
        ]),
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('مارك'), findsOneWidget);
    expect(find.text('مينا'), findsNothing);
    await tester.tap(find.text('28 نوفمبر 2026'));
    await tester.pumpAndSettle();
    expect(find.text('مينا'), findsOneWidget);
  });

  testWidgets('no history yet', (tester) async {
    await _pump(tester, const DutyHistoryView(days: []));
    // The empty picture keeps moving, so there is nothing to settle.
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(AppStrings.dutyNoHistory), findsOneWidget);
  });

  testWidgets('the roster chip drops down beside the preps', (tester) async {
    await _pump(
      tester,
      PrepProgress(
        classes: const [(id: 'c', name: 'تالتة')],
        prepared: const {},
        duty: _day,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ساندرا'), findsNothing);
    await tester.tap(find.textContaining(AppStrings.dutyShort));
    await tester.pumpAndSettle();
    expect(find.text('ساندرا'), findsOneWidget);
  });

  testWidgets('on a narrow phone the two chips stay side by side',
      (tester) async {
    await _pump(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: 240,
          child: PrepProgress(
            classes: [
              for (var i = 0; i < 8; i++) (id: '$i', name: 'فصل $i'),
            ],
            prepared: const {},
            duty: _day,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final prep = tester.getCenter(find.text('0/8'));
    final duty = tester.getCenter(find.textContaining(AppStrings.dutyShort));
    expect(prep.dy, duty.dy);
  });

  test('the reminder opens the roster', () async {
    final target = await notificationTarget(
      AppNotification.fromMap(const {
        'id': 'n',
        'kind': 'duty_reminder',
        'title': 'بكرة عليك: الباب',
        'body': '',
        'created_at': '2026-12-04T17:00:00Z',
      }),
      viewer: const NotificationViewer(),
    );
    expect((target as OpenScreen).screen, isA<DutyScreen>());
  });
}
