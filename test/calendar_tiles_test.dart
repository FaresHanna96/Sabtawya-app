import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/date_cube.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/data/repositories/auth_repository.dart';
import 'package:sabtawya/features/calendar/calendar_screen.dart';
import 'package:sabtawya/state/session_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _NoAuth extends AuthRepository {
  const _NoAuth();
  @override
  Stream<AuthState> get authChanges => const Stream.empty();
}

Event _event(String id, String title, DateTime day, double cost,
        {EventKind kind = EventKind.trip}) =>
    Event(
      id: id,
      title: title,
      eventDate: day,
      cost: cost,
      createdBy: 'u1',
      createdAt: DateTime(2026, 11, 1),
      kind: kind,
    );

Future<void> _pump(
  WidgetTester tester, {
  required DateTime today,
  List<Child> children = const [],
  List<Event> events = const [],
  Map<String, EventPaymentSummary> payments = const {},
}) async {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<SessionController>(
    create: (_) => SessionController(auth: const _NoAuth()),
    child: MaterialApp(
      theme: AppTheme.light(),
      builder: (context, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: CalendarScreen(
        today: today,
        load: () async => CalendarData(
          children: children,
          servants: const [],
          events: events,
          payments: payments,
        ),
      ),
    ),
  ));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

double _opacityOf(WidgetTester tester, String text) => tester
    .widget<Opacity>(find
        .ancestor(of: find.text(text), matching: find.byType(Opacity))
        .first)
    .opacity;

void main() {
  final today = DateTime(2026, 12, 26);

  testWidgets('a birthday on the day shows its date cube', (tester) async {
    await _pump(tester, today: today, children: [
      Child(
        id: 'k1',
        classId: 'c1',
        fullName: 'مريم جرجس',
        gender: Gender.girl,
        isActive: true,
        birthDate: DateTime(2016, 12, 26),
      ),
    ]);

    final card = find.ancestor(
        of: find.text('مريم جرجس 🎂'), matching: find.byType(Card));
    expect(card, findsOneWidget);
    final cube = find.descendant(of: card, matching: find.byType(DateCube));
    expect(cube, findsOneWidget);
    expect(tester.widget<DateCube>(cube).date, DateTime(2026, 12, 26));
    expect(_opacityOf(tester, 'مريم جرجس 🎂'), 1);
  });

  testWidgets('an activity shows who has not paid', (tester) async {
    await _pump(tester, today: today, events: [
      _event('e1', 'رحلة الدير', today, 250),
      _event('e2', 'حفلة الميلاد', today, 50, kind: EventKind.activity),
      _event('e3', 'يوم رياضي', today, 0, kind: EventKind.activity),
    ], payments: {
      'e1': const EventPaymentSummary(booked: 8, unpaid: 3),
      'e2': const EventPaymentSummary(booked: 5, unpaid: 0),
    });

    expect(find.text(AppStrings.unpaidCount(3)), findsOneWidget);
    expect(find.text('250 ج.م'), findsOneWidget);
    expect(find.text(AppStrings.everyonePaid), findsOneWidget);
    expect(find.text(AppStrings.eventFree), findsOneWidget);
    // The kind and the place replace the bare price.
    expect(find.text(EventKind.trip.label), findsOneWidget);
  });

  testWidgets('without the money an activity still shows its price',
      (tester) async {
    await _pump(tester, today: today, events: [
      _event('e1', 'رحلة الدير', today, 250),
    ]);
    expect(find.text('250 ج.م'), findsOneWidget);
    expect(find.text(AppStrings.unpaidCount(3)), findsNothing);
  });

  testWidgets('a day that has passed shows its cards faded', (tester) async {
    await _pump(tester, today: today, events: [
      _event('e1', 'يوم رياضي', DateTime(2026, 12, 13), 0),
    ]);
    await tester.tap(find.text('13').first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(_opacityOf(tester, 'يوم رياضي'), closeTo(0.62, 0.001));
  });
}
