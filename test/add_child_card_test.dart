// «إضافة مخدوم» on the servant home: opens the new-child form on the
// servant's own class, and only for who may add children.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/children/child_form_screen.dart';
import 'package:sabtawya/features/dashboard/add_child_card.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/permission_session.dart';

Future<void> _pump(
  WidgetTester tester,
  SessionController session, {
  void Function(String?)? onAdd,
  double width = 360,
}) =>
    tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: session,
      child: MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SizedBox(width: width, child: AddChildCard(onAdd: onAdd)),
            ),
          ),
        ),
      ),
    ));

void main() {
  testWidgets('one class: named on the card and chosen in the form',
      (tester) async {
    final asked = <String?>[];
    await _pump(tester, PermissionSession(permissions: const {}),
        onAdd: asked.add);
    expect(find.text(AppStrings.homeAddChildTo('فصل c1')), findsOneWidget);
    await tester.tap(find.text(AppStrings.addChild));
    expect(asked, ['c1']);
  });

  testWidgets('several classes: the form asks which', (tester) async {
    final asked = <String?>[];
    await _pump(
        tester, PermissionSession(served: const {'c1', 'c2'}),
        onAdd: asked.add);
    expect(find.text(AppStrings.homeAddChildHint), findsOneWidget);
    await tester.tap(find.text(AppStrings.addChild));
    expect(asked, [null]);
  });

  testWidgets('a tap opens the new-child form', (tester) async {
    await _pump(tester, PermissionSession(permissions: const {}));
    await tester.tap(find.text(AppStrings.addChild));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final form = tester.widget<ChildFormScreen>(find.byType(ChildFormScreen));
    expect(form.initialClassId, 'c1');
    expect(form.isEdit, isFalse);
  });

  testWidgets('a general servant may not add children: no card',
      (tester) async {
    await _pump(tester, PermissionSession(role: AppRole.generalServant));
    expect(find.text(AppStrings.addChild), findsNothing);
  });

  testWidgets('fits a narrow phone at text size 1.5', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, PermissionSession(permissions: const {}), width: 288);
    expect(tester.takeException(), isNull);
  });
}
