// The activity form: the kind cards, the trip fields and their checks.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/events/event_form_screen.dart';

Future<void> _pump(WidgetTester t, {Event? event}) async {
  t.view.physicalSize = const Size(400, 1600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: Directionality(textDirection: TextDirection.rtl, child: app!),
    ),
    home: EventFormScreen(event: event),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('a new one shows the three kinds and the trip fields', (t) async {
    await _pump(t);
    for (final k in EventKind.values) {
      expect(find.text(k.label), findsOneWidget);
    }
    expect(find.byKey(const Key('event-place')), findsOneWidget);
    expect(find.byKey(const Key('event-meet')), findsOneWidget);
    expect(find.byKey(const Key('event-return')), findsOneWidget);
    expect(find.text(AppStrings.eventSaveNew), findsOneWidget);
  });

  group('«تفاصيل أكتر» holds the extras', () {
    const extras = [
      'event-map',
      'event-capacity',
      'payment-deadline',
      'event-description'
    ];

    testWidgets('a new one keeps them folded until asked', (t) async {
      await _pump(t);
      for (final k in extras) {
        expect(find.byKey(Key(k)), findsNothing, reason: k);
      }
      expect(find.byKey(const Key('event-cost')), findsOneWidget);
      await t.tap(find.byKey(const Key('event-more')));
      await t.pumpAndSettle();
      for (final k in extras) {
        expect(find.byKey(Key(k)), findsOneWidget, reason: k);
      }
    });

    testWidgets('one already filled in shows them open', (t) async {
      await _pump(t,
          event: Event(
            id: 'e1',
            title: 'رحلة',
            eventDate: DateTime(2026, 12, 18),
            cost: 100,
            createdBy: 'a',
            createdAt: DateTime(2026, 12, 1),
            paymentDeadline: DateTime(2026, 12, 15),
          ));
      expect(find.byKey(const Key('payment-deadline')), findsOneWidget);
    });

    testWidgets('a bad value folded away opens them to show it', (t) async {
      await _pump(t);
      await t.enterText(
          find.widgetWithText(TextFormField, AppStrings.eventTitleLabel),
          'رحلة');
      await t.enterText(find.byKey(const Key('event-cost')), '100');
      await t.tap(find.byKey(const Key('event-more')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const Key('event-map')), 'maps');
      await t.tap(find.byKey(const Key('event-more')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('event-map')), findsNothing);
      await t.tap(find.text(AppStrings.eventSaveNew));
      await t.pumpAndSettle();
      expect(find.text(AppStrings.eventMapInvalid), findsOneWidget);
    });
  });

  testWidgets('a bad map link and zero seats are refused', (t) async {
    await _pump(t);
    await t.enterText(
        find.widgetWithText(TextFormField, AppStrings.eventTitleLabel), 'رحلة');
    await t.enterText(
        find.widgetWithText(TextFormField, AppStrings.eventCost), '100');
    await t.tap(find.byKey(const Key('event-more')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('event-map')), 'maps');
    await t.enterText(find.byKey(const Key('event-capacity')), '0');
    await t.tap(find.text(AppStrings.eventSaveNew));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.eventMapInvalid), findsOneWidget);
    expect(find.text(AppStrings.eventCapacityInvalid), findsOneWidget);
  });

  testWidgets('a free activity (cost 0) is fine; an empty cost is not',
      (t) async {
    await _pump(t);
    final cost = find.widgetWithText(TextFormField, AppStrings.eventCost);
    expect(find.text(AppStrings.eventCostFreeHint), findsOneWidget);
    await t.tap(find.text(AppStrings.eventSaveNew));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.eventCostRequired), findsOneWidget);
    await t.enterText(cost, '0');
    await t.tap(find.text(AppStrings.eventSaveNew));
    await t.pumpAndSettle();
    expect(find.text(AppStrings.eventCostRequired), findsNothing);
  });

  testWidgets('a free activity asks for no payment deadline', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const Key('event-more')));
    await t.pumpAndSettle();
    final cost = find.widgetWithText(TextFormField, AppStrings.eventCost);
    await t.enterText(cost, '0');
    await t.pump();
    expect(find.byKey(const Key('payment-deadline')), findsNothing);
    await t.enterText(cost, '150');
    await t.pump();
    expect(find.byKey(const Key('payment-deadline')), findsOneWidget);
  });

  testWidgets('editing fills in what was saved', (t) async {
    await _pump(
      t,
      event: Event(
        id: 'e1',
        title: 'رحلة الدير',
        eventDate: DateTime(2026, 12, 18),
        cost: 190,
        createdBy: 'a',
        createdAt: DateTime(2026, 12, 1),
        kind: EventKind.conference,
        place: 'بيت المؤتمرات',
        meetTime: '07:30',
        capacity: 40,
      ),
    );
    expect(find.text('بيت المؤتمرات'), findsOneWidget);
    expect(find.text('7:30 ص'), findsOneWidget);
    expect(find.text('40'), findsOneWidget);
    expect(find.text(AppStrings.eventSaveEdit), findsOneWidget);
  });

  testWidgets('the return day shows for a conference only', (t) async {
    await _pump(t);
    expect(find.text(EventKind.spiritual.label), findsOneWidget);
    expect(find.byKey(const Key('event-return-day')), findsNothing);
    await t.tap(find.byKey(const ValueKey('kind-conference')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('event-return-day')), findsOneWidget);
    expect(find.text(AppStrings.eventSameDay), findsOneWidget);
  });

  testWidgets('a saved stay-over shows its return day and length', (t) async {
    await _pump(
      t,
      event: Event(
        id: 'e1',
        title: 'مؤتمر',
        eventDate: DateTime(2027, 1, 7),
        returnDate: DateTime(2027, 1, 9),
        cost: 300,
        createdBy: 'a',
        createdAt: DateTime(2026, 12, 1),
        kind: EventKind.conference,
      ),
    );
    expect(find.textContaining(AppStrings.eventDaysCount(3)), findsOneWidget);
  });

  testWidgets('each day sits beside its time', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const ValueKey('kind-conference')));
    await t.pumpAndSettle();
    double top(String k) => t.getTopLeft(find.byKey(Key(k))).dy;
    expect(top('event-date'), top('event-meet'));
    expect(top('event-return-day'), top('event-return'));
    expect(top('event-return'), greaterThan(top('event-meet')));
  });

  testWidgets('«هيحتاج أتوبيسات» starts on for a trip, follows the kind',
      (t) async {
    await _pump(t);
    bool on() =>
        t.widget<SwitchListTile>(find.byKey(const Key('needs-buses'))).value;
    expect(find.text(AppStrings.eventNeedsBuses), findsOneWidget);
    expect(on(), isTrue, reason: 'a new activity starts as a trip');
    await t.tap(find.byKey(const ValueKey('kind-activity')));
    await t.pumpAndSettle();
    expect(on(), isFalse);
    await t.tap(find.byKey(const ValueKey('kind-conference')));
    await t.pumpAndSettle();
    expect(on(), isTrue);
    // Changed by hand, the kind no longer moves it.
    await t.tap(find.byKey(const Key('needs-buses')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('kind-trip')));
    await t.pumpAndSettle();
    expect(on(), isFalse);
  });

  test('needsBuses: as saved, else on for a trip or a conference', () {
    Event e(EventKind k, {bool? saved}) => Event(
          id: 'e',
          title: 't',
          eventDate: DateTime(2026, 12, 18),
          cost: 0,
          createdBy: 'a',
          createdAt: DateTime(2026, 12, 1),
          kind: k,
          busesNeeded: saved,
        );
    expect(e(EventKind.trip).needsBuses, isTrue);
    expect(e(EventKind.conference).needsBuses, isTrue);
    expect(e(EventKind.activity).needsBuses, isFalse);
    expect(e(EventKind.activity, saved: true).needsBuses, isTrue);
    expect(e(EventKind.trip, saved: false).needsBuses, isFalse);
  });
}
