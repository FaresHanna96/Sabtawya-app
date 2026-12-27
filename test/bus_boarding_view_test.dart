// The trip-day bus list: tick children on, the count follows, a failed save
// puts the tick back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_failure.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/repositories/event_repository.dart';
import 'package:sabtawya/features/events/payment_status.dart' show ProgressRing;
import 'package:sabtawya/features/events/bus_boarding_view.dart';

import 'support/keyboard.dart';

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

  /// One entry per server call: who, and on or off.
  final calls = <(List<String>, bool)>[];

  @override
  Future<List<TripRider>> checkins(String eventId) async => riders;

  @override
  Future<void> setCheckins(
      String eventId, List<String> childIds, bool on) async {
    calls.add((childIds, on));
    if (fail) throw AppFailure('تسجيل الركوب بيفتح يوم الرحلة بس');
  }
}

Future<void> _pump(WidgetTester t, _Repo repo,
    {int? myBus, bool classOnly = false}) async {
  t.view.physicalSize = const Size(400, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: Scaffold(
        body: BusBoardingView(
            event: _event, repo: repo, myBus: myBus, classOnly: classOnly)),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('the boarding share is the same ring the payments use',
      (t) async {
    await _pump(
        t, _Repo([_r('c1', 'مينا', 'a', on: true), _r('c2', 'مارك', 'a')]));
    expect(
        find.descendant(
            of: find.byType(ProgressRing), matching: find.text('50%')),
        findsOneWidget);
  });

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
    expect(repo.calls.single.$1, ['c1']);
    expect(repo.calls.single.$2, isTrue);
    expect(find.text(AppStrings.tripDayCount(2, 3)), findsOneWidget);
  });

  testWidgets('a searched name shows above the keyboard', (t) async {
    await _pump(
        t,
        _Repo([
          for (var i = 0; i < 20; i++) _r('k$i', 'مينا $i', 'a'),
          _r('z', 'كيرلس', 'b'),
        ]));
    await expectNameAboveKeyboard(t,
        box: find.byType(TextField),
        text: 'كيرلس',
        name: find.descendant(
            of: find.byKey(const ValueKey('rider-z')),
            matching: find.text('كيرلس')));
  });

  testWidgets('a whole class at once, then everyone is on', (t) async {
    final repo = _Repo([
      _r('c1', 'مينا', 'a'),
      _r('c2', 'مارك', 'a'),
    ]);
    await _pump(t, repo);
    await t.tap(find.text(AppStrings.tripDayAllClass));
    await t.pumpAndSettle();
    // One call for the whole class, not one per child.
    expect(repo.calls, hasLength(1));
    expect(repo.calls.single.$1.toSet(), {'c1', 'c2'});
    expect(find.text(AppStrings.tripDayAllOn), findsWidgets);
  });

  testWidgets('a class servant hears about their class, not everyone',
      (t) async {
    await _pump(t, _Repo([_r('c1', 'مينا', 'a')]), classOnly: true);
    await t.tap(find.text('مينا'));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.tripDayMyClassOn), findsWidgets);
    expect(find.text(AppStrings.tripDayAllOn), findsNothing);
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

  group('opens on the bus I lead', () {
    TripRider r(String id, String name, int? bus) => TripRider(
        childId: id,
        childName: name,
        classId: 'a',
        className: 'فصل a',
        busNumber: bus,
        checked: false);
    _Repo two() => _Repo([r('c1', 'مينا', 1), r('c2', 'كيرلس', 2)]);

    testWidgets('my bus first, and the others one tap away', (t) async {
      await _pump(t, two(), myBus: 2);
      expect(find.text('مينا'), findsNothing);
      expect(find.text('كيرلس'), findsOneWidget);
      await t.ensureVisible(find.byKey(const Key('bus-chip-all')));
      await t.tap(find.byKey(const Key('bus-chip-all')));
      await t.pumpAndSettle();
      expect(find.text('مينا'), findsOneWidget);
    });

    testWidgets('no bus of mine: every bus, as before', (t) async {
      for (final mine in [null, 7]) {
        await _pump(t, two(), myBus: mine);
        expect(find.text('مينا'), findsOneWidget);
        expect(find.text('كيرلس'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      }
    });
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
}
