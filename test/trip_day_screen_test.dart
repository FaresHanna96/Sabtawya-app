// The trip-day bus list: tick children on, the count follows, a failed save
// puts the tick back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/repositories/event_repository.dart';
import 'package:sabtawya/features/events/trip_day_screen.dart';

final _event = Event(
  id: 'e1',
  title: 'رحلة الدير',
  eventDate: DateTime(2026, 12, 18),
  cost: 100,
  createdBy: 'a',
  createdAt: DateTime(2026, 12, 1),
  kind: EventKind.trip,
);

TripRider _r(String id, String name, String cls, {bool on = false}) =>
    TripRider(
        childId: id,
        childName: name,
        classId: cls,
        className: 'فصل $cls',
        checked: on);

class _Repo extends EventRepository {
  _Repo(this.riders, {this.fail = false});
  final List<TripRider> riders;
  final bool fail;
  final calls = <(String, bool)>[];

  @override
  Future<List<TripRider>> checkins(String eventId) async => riders;

  @override
  Future<void> setCheckin(String eventId, String childId, bool on) async {
    calls.add((childId, on));
    if (fail) throw AppFailure('تسجيل الركوب بيفتح يوم الرحلة بس');
  }
}

Future<void> _pump(WidgetTester t, _Repo repo, {bool manage = false}) async {
  t.view.physicalSize = const Size(400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: TripDayScreen(event: _event, repo: repo, canManageBuses: manage),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('tapping a child ticks them on and the count follows', (t) async {
    final repo = _Repo([
      _r('c1', 'مينا', 'a'),
      _r('c2', 'مارك', 'a', on: true),
      _r('c3', 'كيرلس', 'b'),
    ]);
    await _pump(t, repo);
    expect(find.text(AppStrings.tripDayCount(1, 3)), findsOneWidget);
    expect(find.textContaining('فصل a'), findsOneWidget);
    expect(find.textContaining('فصل b'), findsOneWidget);

    await t.tap(find.text('مينا'));
    await t.pumpAndSettle();
    expect(repo.calls, [('c1', true)]);
    expect(find.text(AppStrings.tripDayCount(2, 3)), findsOneWidget);
  });

  testWidgets('a whole class at once, then everyone is on', (t) async {
    final repo = _Repo([
      _r('c1', 'مينا', 'a'),
      _r('c2', 'مارك', 'a'),
    ]);
    await _pump(t, repo);
    await t.tap(find.text(AppStrings.tripDayAllClass));
    await t.pumpAndSettle();
    expect(repo.calls.map((c) => c.$1).toSet(), {'c1', 'c2'});
    expect(find.text(AppStrings.tripDayAllOn), findsWidgets);
  });

  testWidgets('a refused save puts the tick back', (t) async {
    final repo = _Repo([_r('c1', 'مينا', 'a')], fail: true);
    await _pump(t, repo);
    await t.tap(find.text('مينا'));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.tripDayCount(0, 1)), findsOneWidget);
  });

  testWidgets('the «لسه» tab shows only who is not on yet', (t) async {
    await _pump(
        t, _Repo([_r('c1', 'مينا', 'a'), _r('c2', 'مارك', 'a', on: true)]));
    await t.tap(find.byKey(const Key('trip-tab-not-yet')));
    await t.pumpAndSettle();
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text('مارك'), findsNothing);
  });

  testWidgets('the tabs show how many are in each, and follow a tick',
      (t) async {
    await _pump(
        t, _Repo([_r('c1', 'مينا', 'a'), _r('c2', 'مارك', 'a', on: true)]));
    expect(find.text(AppStrings.tripDayTab(AppStrings.tripDayAll, 2)),
        findsOneWidget);
    expect(find.text(AppStrings.tripDayTab(AppStrings.tripDayOn, 1)),
        findsOneWidget);
    expect(find.text(AppStrings.tripDayTab(AppStrings.tripDayNotYet, 1)),
        findsOneWidget);
    await t.tap(find.text('مينا'));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.tripDayTab(AppStrings.tripDayOn, 2)),
        findsOneWidget);
    expect(find.text(AppStrings.tripDayTab(AppStrings.tripDayNotYet, 0)),
        findsOneWidget);
  });

  testWidgets('one bus picked: only its children, counts and tabs', (t) async {
    TripRider r(String id, String name, int? bus, {bool on = false}) =>
        TripRider(
            childId: id,
            childName: name,
            classId: 'a',
            className: 'فصل a',
            busNumber: bus,
            checked: on);
    await _pump(
        t,
        _Repo([
          r('c1', 'مينا', 1),
          r('c2', 'كيرلس', 2, on: true),
          r('c3', 'مارك', 2),
          r('c4', 'بولا', null),
        ]));
    expect(find.text(AppStrings.tripDayAllBuses), findsOneWidget);
    expect(find.byKey(const Key('bus-chip--1')), findsOneWidget);

    await t.ensureVisible(find.byKey(const Key('bus-chip-2')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('bus-chip-2')));
    await t.pumpAndSettle();
    expect(find.text('مينا'), findsNothing);
    expect(find.text('بولا'), findsNothing);
    expect(find.text('كيرلس'), findsOneWidget);
    expect(find.text('مارك'), findsOneWidget);
    expect(find.text(AppStrings.tripDayCount(1, 2)), findsOneWidget);
    expect(find.text(AppStrings.tripDayTab(AppStrings.tripDayAll, 2)),
        findsOneWidget);

    await t.ensureVisible(find.byKey(const Key('bus-chip-all')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('bus-chip-all')));
    await t.pumpAndSettle();
    expect(find.text('مينا'), findsOneWidget);
    expect(find.text(AppStrings.tripDayCount(1, 4)), findsOneWidget);
  });

  testWidgets('one bus only: no bus chips', (t) async {
    await _pump(
        t,
        _Repo([
          TripRider(
              childId: 'c1',
              childName: 'مينا',
              classId: 'a',
              className: 'فصل a',
              busNumber: 1),
        ]));
    expect(find.text(AppStrings.tripDayAllBuses), findsNothing);
  });

  testWidgets('nobody booked: says so', (t) async {
    await _pump(t, _Repo(const []));
    expect(find.text(AppStrings.tripDayEmpty), findsOneWidget);
  });

  testWidgets('with buses the list is split by bus, then by class', (t) async {
    final repo = _Repo([
      TripRider(
          childId: 'c1',
          childName: 'مينا',
          classId: 'a',
          className: 'فصل a',
          busNumber: 1),
      TripRider(
          childId: 'c2',
          childName: 'كيرلس',
          classId: 'b',
          className: 'فصل b',
          busNumber: 2,
          checked: true),
    ]);
    await _pump(t, repo);
    // The bus header, and its chip in the bus row.
    expect(find.text(AppStrings.busName(1)), findsNWidgets(2));
    expect(find.text(AppStrings.busName(2)), findsNWidgets(2));
    expect(find.text('0/1'), findsOneWidget);
    expect(find.text('1/1'), findsOneWidget);
  });

  testWidgets('«توزيع الأتوبيسات» shows for those who manage the buses',
      (t) async {
    await _pump(t, _Repo([_r('c1', 'مينا', 'a')]));
    expect(find.byKey(const Key('manage-buses')), findsNothing);
    await _pump(t, _Repo([_r('c1', 'مينا', 'a')]), manage: true);
    expect(find.byKey(const Key('manage-buses')), findsOneWidget);
  });
}
