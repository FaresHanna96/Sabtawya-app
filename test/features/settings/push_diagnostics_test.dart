import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/features/settings/push_diagnostics_screen.dart';

void main() {
  testWidgets('the row is only on the website', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: PushDiagnosticsTile(web: false)),
    ));
    expect(find.text('تشخيص الإشعارات'), findsNothing);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: PushDiagnosticsTile(web: true)),
    ));
    expect(find.text('تشخيص الإشعارات'), findsOneWidget);
  });

  testWidgets('the screen lists what the browser reported', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: PushDiagnosticsScreen(
        read: () async => [('إذن الإشعارات', 'granted')],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('إذن الإشعارات'), findsOneWidget);
    expect(find.text('granted'), findsOneWidget);
    expect(find.text('نسخ النص'), findsOneWidget);
  });
}
