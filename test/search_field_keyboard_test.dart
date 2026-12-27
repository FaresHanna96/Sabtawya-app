// With the keyboard open, a search box moves to the top of its page so the
// names it finds are seen, whatever stands above it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/widgets/search_field.dart';

import 'support/keyboard.dart';

class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  final _search = TextEditingController();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('page')),
        // Sideways pages around it, like the tabs of an activity.
        body: PageView(children: [
          ListView(padding: const EdgeInsets.all(16), children: [
            const SizedBox(height: 260, child: Text('cards')),
            SearchField(
              controller: _search,
              hint: 'search',
              onChanged: (_) => setState(() {}),
            ),
            for (var i = 0; i < 40; i++)
              if ('name $i'.contains(_search.text))
                SizedBox(height: 60, child: Text('name $i')),
          ]),
          const Text('other page'),
        ]),
      );
}

void main() {
  for (final (typed, name) in [('name', 'name 0'), ('name 33', 'name 33')]) {
    testWidgets('«$typed» shows $name', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: _Page()));
      await expectNameAboveKeyboard(tester,
          box: find.byType(TextField),
          text: typed,
          name: find.descendant(
              of: find.byType(SizedBox), matching: find.text(name)));
      // Up and down only: the pages beside it have not moved.
      expect(tester.getRect(find.byType(SearchField)).left, 16);
    });
  }

  testWidgets('no keyboard, no jump', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: _Page()));
    final before = tester.getRect(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'name');
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(TextField)), before);
  });
}
