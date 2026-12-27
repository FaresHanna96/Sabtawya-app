// The activity payments page: money card, search, filters, class blocks,
// the booking and payment buttons, and a small phone with large text.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/app.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/utils/app_date_utils.dart';
import 'package:sabtawya/data/models/event.dart';
import 'package:sabtawya/features/events/event_payments_view.dart';

ChildEventBalance _child(
  String id, {
  String classId = 'g3',
  double paid = 0,
  bool reserved = false,
  String? name,
  double cost = 50,
}) =>
    ChildEventBalance(
      eventId: 'e',
      childId: id,
      childName: name ?? 'مخدوم $id',
      classId: classId,
      cost: cost,
      totalPaid: paid,
      remaining: cost - paid,
      reserved: reserved,
    );

/// One of each state, in two classes.
final _mixed = [
  _child('none', name: 'إيرينى رأفت'),
  _child('held', reserved: true),
  _child('part', paid: 20),
  _child('full', paid: 50, classId: 'b4'),
];

const _classes = [(id: 'b4', name: '4 ولاد'), (id: 'g3', name: '3 بنات')];

class _Page {
  final filter = ValueNotifier<EventFilter>(EventFilter.all);
  final opened = <String>[];
  final paid = <String>[];

  /// Holds a payment open until completed.
  Completer<void>? paying;
}

Future<_Page> _pump(
  WidgetTester tester, {
  List<ChildEventBalance>? balances,
  Map<String, String> phones = const {},
  Map<String, String> whatsapps = const {},
  Size size = const Size(400, 1400),
  double scale = 1,
  DateTime? deadline,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final page = _Page();
  addTearDown(page.filter.dispose);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data:
          MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: Directionality(textDirection: TextDirection.rtl, child: child!),
    ),
    home: Scaffold(
      body: EventPaymentsView(
        balances: balances ?? _mixed,
        filter: page.filter,
        classes: _classes,
        methodByChild: const {
          'part': {'cash': 20, 'tayo': 0},
          'full': {'cash': 20, 'tayo': 30},
        },
        phones: phones,
        whatsapps: whatsapps,
        deadline: deadline,
        today: DateTime(2026, 12, 8),
        onOpen: (b) => page.opened.add(b.childId),
        onPay: (b) {
          page.paid.add(b.childId);
          return page.paying?.future ?? Future.value();
        },
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return page;
}

Finder _filter(EventFilter f) => find.byKey(ValueKey('filter-${f.name}'));

Finder _inFilter(EventFilter f, String text) =>
    find.descendant(of: _filter(f), matching: find.textContaining(text));

/// The empty state keeps floating, so a page showing it never settles.
Future<void> _wait(WidgetTester tester) =>
    tester.pump(const Duration(seconds: 1));

const _states = [EventFilter.noPay, EventFilter.partial, EventFilter.paid];

void main() {
  test('the groups and states partition the children', () {
    int n(EventFilter f) => _mixed.where(f.matches).length;
    expect(
        n(EventFilter.booked) + n(EventFilter.notBooked), n(EventFilter.all));
    expect(_states.map(n).reduce((a, b) => a + b), n(EventFilter.booked));
    expect(_mixed.where(EventFilter.noPay.matches).single.childId, 'held');
    expect(_mixed.where(EventFilter.notBooked.matches).single.childId, 'none');
  });

  group('the payment deadline lives in the money card, nowhere else', () {
    Finder inCard(Finder f) =>
        find.ancestor(of: f, matching: find.byType(AnimatedContainer));
    final line = find.byKey(const ValueKey('payments-deadline'));

    testWidgets('shown with its date, booked or not', (tester) async {
      for (final balances in [
        _mixed,
        [_child('none')]
      ]) {
        await _pump(tester,
            balances: balances, deadline: DateTime(2026, 12, 10));
        expect(inCard(line), findsOneWidget);
        expect(
            find.textContaining(
                AppDateUtils.formatDate(DateTime(2026, 12, 10))),
            findsOneWidget);
        expect(find.textContaining(AppStrings.paymentOverdue), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('past it with money still owed, it says so', (tester) async {
      await _pump(tester, deadline: DateTime(2026, 12, 1));
      expect(
          find.descendant(
              of: line,
              matching: find.textContaining(AppStrings.paymentOverdue)),
          findsOneWidget);
    });

    testWidgets('past it with everyone paid, no alarm', (tester) async {
      await _pump(tester,
          balances: [_child('full', paid: 50)],
          deadline: DateTime(2026, 12, 1));
      expect(line, findsOneWidget);
      expect(find.textContaining(AppStrings.paymentOverdue), findsNothing);
    });

    testWidgets('no deadline, no line', (tester) async {
      await _pump(tester);
      expect(line, findsNothing);
    });
  });

  testWidgets('a free activity: bookings only, no money', (tester) async {
    await _pump(tester, balances: [
      _child('a', cost: 0, reserved: true),
      _child('b', cost: 0, reserved: true),
      _child('c', cost: 0),
    ]);
    expect(find.text(AppStrings.eventFreeBooked(2)), findsOneWidget);
    expect(find.textContaining('ج.م'), findsNothing);
    expect(find.text(AppStrings.paidInFull), findsNothing);
    expect(find.text(AppStrings.freeBookedPill), findsNWidgets(2));
    expect(find.byKey(const ValueKey('book-c')), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-a')), findsNothing);
  });

  testWidgets('a free activity has no payment states and no deadline',
      (tester) async {
    await _pump(tester,
        balances: [
          _child('a', cost: 0, reserved: true),
          _child('c', cost: 0),
        ],
        deadline: DateTime(2026, 12, 1));
    expect(find.byKey(const ValueKey('filter-noPay')), findsNothing);
    expect(find.byKey(const ValueKey('filter-partial')), findsNothing);
    expect(find.textContaining(AppStrings.paymentDeadline), findsNothing);
  });

  testWidgets('the money card counts the booked only', (tester) async {
    await _pump(tester);
    expect(
      find.textContaining('70 من 150 ج.م', findRichText: true),
      findsOneWidget,
    );
    expect(find.text(AppStrings.leftShort('80')), findsOneWidget);
    expect(find.text('47%'), findsOneWidget);
    expect(find.text(AppStrings.fromBooked(3)), findsOneWidget);
    expect(find.text('كاش 40'), findsOneWidget);
    expect(find.text('كيتي 30'), findsOneWidget);
  });

  testWidgets('cheers when everything is in', (tester) async {
    await _pump(tester, balances: [_child('a', paid: 50)]);
    expect(find.text(AppStrings.allCollected), findsOneWidget);
    expect(find.byIcon(Icons.celebration_rounded), findsOneWidget);
  });

  testWidgets('says so when nobody booked, with the price', (tester) async {
    await _pump(tester, balances: [_child('a')]);
    expect(find.text(AppStrings.nobodyBooked), findsOneWidget);
    expect(find.text(AppStrings.costEach('50')), findsOneWidget);
  });

  testWidgets('payment states show only among the booked', (tester) async {
    final page = await _pump(tester);
    expect(_inFilter(EventFilter.all, '4'), findsOneWidget);
    expect(_inFilter(EventFilter.booked, '3'), findsOneWidget);
    expect(_inFilter(EventFilter.notBooked, '1'), findsOneWidget);
    for (final f in _states) {
      expect(_filter(f), findsNothing);
    }

    await tester.tap(_filter(EventFilter.booked));
    await tester.pumpAndSettle();
    for (final f in _states) {
      expect(_inFilter(f, '1'), findsOneWidget);
    }
    // They say they can be tapped.
    expect(find.text(AppStrings.tapToFilter), findsOneWidget);
    for (final (f, icon) in const [
      (EventFilter.noPay, Icons.bookmark_rounded),
      (EventFilter.partial, Icons.timelapse_rounded),
      (EventFilter.paid, Icons.verified_rounded),
    ]) {
      expect(find.descendant(of: _filter(f), matching: find.byIcon(icon)),
          findsOneWidget);
    }
    expect(find.text('إيرينى رأفت'), findsNothing);

    await tester.tap(_filter(EventFilter.noPay));
    await tester.pumpAndSettle();
    expect(page.filter.value, EventFilter.noPay);
    expect(find.text('مخدوم held'), findsOneWidget);
    expect(find.text('مخدوم part'), findsNothing);
    expect(
      find.textContaining('محصَّل 0 من 50', findRichText: true),
      findsOneWidget,
    );
    // The chosen state is ticked, and a tap on it again goes back.
    expect(
      find.descendant(
        of: _filter(EventFilter.noPay),
        matching: find.byIcon(Icons.check_rounded),
      ),
      findsOneWidget,
    );
    expect(find.text(AppStrings.tapAgainForAllBooked), findsOneWidget);
    expect(find.text(AppStrings.tapToFilter), findsNothing);

    // A second tap goes back to all the booked.
    await tester.tap(_filter(EventFilter.noPay));
    await tester.pumpAndSettle();
    expect(page.filter.value, EventFilter.booked);

    await tester.tap(_filter(EventFilter.notBooked));
    await tester.pumpAndSettle();
    expect(find.text('إيرينى رأفت'), findsOneWidget);
    expect(find.text('مخدوم held'), findsNothing);
    expect(_filter(EventFilter.noPay), findsNothing);
  });

  testWidgets('search finds names despite letter variants, within the filter',
      (tester) async {
    final page = await _pump(tester);
    await tester.enterText(find.byType(TextField), 'ايريني');
    await tester.pumpAndSettle();
    expect(find.text('إيرينى رأفت'), findsOneWidget);
    expect(find.text('مخدوم part'), findsNothing);
    // The counts stay those of the whole activity.
    expect(_inFilter(EventFilter.all, '4'), findsOneWidget);

    await tester.tap(_filter(EventFilter.booked));
    await _wait(tester);
    expect(find.text(AppStrings.nobodyHere), findsOneWidget);
    expect(page.filter.value, EventFilter.booked);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('مخدوم part'), findsOneWidget);
  });

  testWidgets('searching with the keyboard open keeps the names above it',
      (tester) async {
    // The room a phone browser leaves under the activity's header.
    await _pump(tester, size: const Size(400, 470), balances: [
      for (var i = 0; i < 30; i++) _child('x$i', name: 'مينا $i'),
      _child('y', name: 'إيرينى رأفت'),
    ]);
    expect(find.text('حاجزين').hitTestable(), findsWidgets);
    final box = find.byType(TextField);
    await tester.tap(box);
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    await tester.pumpAndSettle();
    // Before a letter is typed there are names to see, and after it too.
    expect(find.text('مينا 0').hitTestable(), findsOneWidget);
    await tester.enterText(box, 'ايريني');
    await tester.pumpAndSettle();
    final name = find.text('إيرينى رأفت');
    expect(name.hitTestable(), findsOneWidget);
    expect(tester.getRect(name).bottom, lessThan(470 - 290));
    expect(tester.widget<TextField>(box).controller!.text, 'ايريني');

    // The keyboard closed: the filters are back and the name still shows.
    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(_filter(EventFilter.booked).hitTestable(), findsOneWidget);
    expect(name.hitTestable(), findsOneWidget);
  });

  testWidgets('class headings name the class, count it, in the app order',
      (tester) async {
    await _pump(tester);
    final first = find.text('فصل 4 ولاد');
    final second = find.text('فصل 3 بنات');
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
  });

  testWidgets('an unknown class is still listed', (tester) async {
    await _pump(tester, balances: [_child('a', classId: 'gone')]);
    expect(find.text(AppStrings.unknownClass), findsOneWidget);
    expect(find.text('مخدوم a'), findsOneWidget);
  });

  testWidgets('each line says where the child stands and offers the next step',
      (tester) async {
    final page = await _pump(
      tester,
      phones: {'part': '01000000000'},
      whatsapps: {'part': '201000000000'},
    );
    expect(find.text(AppStrings.bookedNoPay), findsOneWidget);
    expect(
      find.textContaining(AppStrings.paidAndLeft('20', '30'),
          findRichText: true),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('book-none')), findsOneWidget);
    // The booked who still owe: held and part. Nothing for the paid one.
    // The one with no payment yet starts paying; the other adds one.
    Finder label(String id, String text) => find.descendant(
        of: find.byKey(ValueKey('pay-$id')), matching: find.text(text));
    expect(label('held', AppStrings.startPayAction), findsOneWidget);
    expect(label('part', AppStrings.payAction), findsOneWidget);
    expect(find.byKey(const ValueKey('pay-full')), findsNothing);
    expect(find.byTooltip(AppStrings.call), findsOneWidget);
    expect(find.byTooltip(AppStrings.whatsapp), findsOneWidget);

    await tester.tap(find.text(AppStrings.startPayAction));
    await tester.pumpAndSettle();
    expect(page.paid, ['held']);
    expect(page.opened, isEmpty);
    // Booking opens the child's sheet (pay, or book without paying), as a tap
    // on the name does.
    await tester.tap(find.text(AppStrings.bookAction));
    await tester.tap(find.text('مخدوم part'));
    expect(page.opened, ['none', 'part']);
  });

  testWidgets('a payment on its way cannot be started twice', (tester) async {
    final page = await _pump(tester);
    page.paying = Completer<void>();
    final button = find.byKey(const ValueKey('pay-held'));
    await tester.tap(button);
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    expect(page.paid, ['held']);

    page.paying!.complete();
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.startPayAction), findsOneWidget);
    expect(find.text(AppStrings.payAction), findsOneWidget);
  });

  final many = [
    for (var i = 0; i < 60; i++)
      _child(
        '$i',
        paid: const [0.0, 20.0, 50.0][i % 3],
        reserved: i % 2 == 0,
        name: 'ايرينى رومانى عبدالنور تادرس $i',
      ),
  ];
  final phones = {for (final b in many) b.childId: '01000000000'};

  for (final scale in [1.0, 1.3, kMaxTextScale]) {
    testWidgets('fits a small phone at text size $scale', (tester) async {
      final page = await _pump(
        tester,
        balances: many,
        phones: phones,
        whatsapps: phones,
        size: const Size(320, 640),
        scale: scale,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(_filter(EventFilter.booked));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // With normal text the search and filters stay; large text scrolls them
      // away so the names have room.
      expect(
        _filter(EventFilter.all).hitTestable(),
        scale == 1 ? findsOneWidget : findsNothing,
      );
      expect(find.byType(TextField).hitTestable(),
          scale == 1 ? findsOneWidget : findsNothing);
      if (scale > 1) return;

      // A new filter starts from the top of its list.
      await tester.tap(_filter(EventFilter.paid));
      await tester.pumpAndSettle();
      expect(page.filter.value, EventFilter.paid);
      expect(find.text('فصل 3 بنات').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on a sideways phone the filters scroll with the page',
      (tester) async {
    await _pump(
      tester,
      balances: many,
      size: const Size(640, 360),
      scale: kMaxTextScale,
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(_filter(EventFilter.all).hitTestable(), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
