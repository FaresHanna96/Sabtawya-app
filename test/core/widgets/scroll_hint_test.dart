// «there is more below»: a chevron at the foot of a page that scrolls.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/widgets/scroll_hint.dart';

Future<void> _pump(WidgetTester tester, {required int rows}) async {
  await tester.pumpWidget(MaterialApp(
    // Reduced motion, so the page settles.
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: app!,
    ),
    home: Scaffold(
      body: ScrollHint(
        child: ListView(
          children: [
            for (var i = 0; i < rows; i++)
              SizedBox(height: 100, child: Text('$i')),
          ],
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

final _hint = find.byKey(const ValueKey('scrollHint'));

void main() {
  testWidgets('shows on a page that goes on below', (tester) async {
    await _pump(tester, rows: 20);
    expect(_hint, findsOneWidget);
  });

  testWidgets('a page that fits has none', (tester) async {
    await _pump(tester, rows: 2);
    expect(_hint, findsNothing);
  });

  testWidgets('leaves once scrolled, and is back at the top', (tester) async {
    await _pump(tester, rows: 20);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(_hint, findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(_hint, findsOneWidget);
  });

  testWidgets('a tap goes through it to the page', (tester) async {
    await _pump(tester, rows: 20);
    await tester.drag(_hint, const Offset(0, -300), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(_hint, findsNothing);
  });
}
