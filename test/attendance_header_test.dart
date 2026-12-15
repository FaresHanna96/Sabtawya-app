import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/features/attendance/attendance_screen.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 300,
}) {
  return tester.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Center(child: SizedBox(width: width, child: child)),
      ),
    ),
  ));
}

const _key = ValueKey<String>('x');

List<String> _segments(WidgetTester tester) => [
      for (final t in tester.widgetList<Text>(find.descendant(
        of: find.byType(AttendancePresenceBar),
        matching: find.byType(Text),
      )))
        t.data!,
    ];

Widget _counters(
  Map<AttendancePresence, int> counts, {
  AttendancePresence value = AttendancePresence.all,
}) =>
    AttendancePresenceBar(
      key: _key,
      value: value,
      counts: counts,
      onChanged: (_) {},
    );

void main() {
  const all = AttendancePresence.all;
  const came = AttendancePresence.attended;
  const absent = AttendancePresence.absent;
  const unmarked = AttendancePresence.unmarked;

  testWidgets('nothing taken yet: no «غياب»', (tester) async {
    await _pump(tester, _counters({all: 9, came: 2, absent: 0, unmarked: 7}));
    expect(_segments(tester), ['الكل  9', 'حضور  2', 'لسه  7']);
  });

  testWidgets('all taken: no «لسه»', (tester) async {
    await _pump(tester, _counters({all: 9, came: 5, absent: 4, unmarked: 0}));
    expect(_segments(tester), ['الكل  9', 'حضور  5', 'غياب  4']);
  });

  testWidgets('the one chosen stays, even when it is empty', (tester) async {
    await _pump(
      tester,
      _counters({all: 9, came: 9, absent: 0, unmarked: 0}, value: absent),
    );
    expect(_segments(tester), ['الكل  9', 'حضور  9', 'غياب  0']);
  });

  testWidgets('four fit a narrow phone', (tester) async {
    await _pump(
      tester,
      _counters({all: 180, came: 90, absent: 40, unmarked: 50}),
      width: 208,
    );
    expect(_segments(tester), hasLength(4));
    expect(tester.takeException(), isNull);
  });
}
