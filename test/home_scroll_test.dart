import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/features/dashboard/home_scroll.dart';

void main() {
  testWidgets('a bump of homeScrollToTop takes the page back to its top',
      (tester) async {
    final scroll = ScrollController();
    void toTop() => scrollHomeToTop(scroll);
    homeScrollToTop.addListener(toTop);
    addTearDown(() {
      homeScrollToTop.removeListener(toTop);
      scroll.dispose();
    });

    await tester.pumpWidget(MaterialApp(
      home: SingleChildScrollView(
        controller: scroll,
        child: const SizedBox(height: 5000),
      ),
    ));
    scroll.jumpTo(1500);
    await tester.pump();
    expect(scroll.offset, 1500);

    homeScrollToTop.value++;
    await tester.pumpAndSettle();
    expect(scroll.offset, 0);
  });

  test('a controller with no scroll view is left alone', () {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    expect(() => scrollHomeToTop(scroll), returnsNormally);
  });
}
