// Classes and children for a servant who sees more classes than they serve.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/data/repositories/class_repository.dart';
import 'package:sabtawya/features/children/child_form_screen.dart';
import 'package:sabtawya/features/classes/classes_screen.dart';
import 'package:sabtawya/features/home/more_entries.dart';
import 'package:sabtawya/features/home/quick_actions.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/permission_session.dart';

class _Classes extends ClassRepository {
  const _Classes();
  @override
  Future<List<SchoolClass>> list({bool includeInactive = false}) async => const [
        SchoolClass(id: 'c2', name: 'فصل تاني', sortOrder: 1, isActive: true),
        SchoolClass(id: 'c1', name: 'فصلي', sortOrder: 2, isActive: true),
      ];
}

Widget _app(Widget home, [SessionController? session]) =>
    ChangeNotifierProvider<SessionController>(
      create: (_) => session ?? PermissionSession(),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) =>
            Directionality(textDirection: TextDirection.rtl, child: app!),
        home: home,
      ),
    );

void main() {
  test('no «إضافة مخدوم» shortcut for someone with no class to add to', () {
    List<String> ids(bool can) => [
          for (final a in quickActionsFor(HomeTab.classes, MoreRole.servant,
              canAddChildren: can))
            a.id,
        ];
    expect(ids(true), contains(QuickAction.addChildId));
    expect(ids(false), isNot(contains(QuickAction.addChildId)));
  });

  testWidgets('another class is not called «بلا خادم»', (tester) async {
    for (final known in [true, false]) {
      await tester.pumpWidget(_app(Scaffold(
        body: Center(
          child: SizedBox(
            width: 200,
            child: ClassCard(
              overview: ClassOverview.fromMap(
                  const {'class_id': 'c2', 'class_name': 'x', 'is_active': true}),
              accent: Colors.blue,
              saturday: DateTime(2026, 11, 28),
              facts: const ClassCardFacts(),
              servantsKnown: known,
              onRecord: null,
              onTap: () {},
            ),
          ),
        ),
      )));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(AppStrings.classNeedsServant),
          known ? findsOneWidget : findsNothing);
    }
  });

  test('the own class comes first', () {
    final ordered = ClassesScreen.ownFirst(
      [testClass('c1'), testClass('c2'), testClass('c3')],
      {'c2'},
    );
    expect([for (final c in ordered) c.classId], ['c2', 'c1', 'c3']);
  });

  for (final onDark in [true, false]) {
    testWidgets('no «سجّل» without the right (onDark: $onDark)',
        (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: ClassSaturdayStatus(
          recorded: false,
          day: '1',
          onRecord: null,
          onDark: onDark,
        ),
      )));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(AppStrings.recordNow), findsNothing);
      expect(find.text(AppStrings.classNotRecordedOn('1')), findsOneWidget);
    });
  }

  testWidgets('a new child can only join the served class', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(const ChildFormScreen(
      initialClassId: 'c2',
      classRepository: _Classes(),
    )));
    await tester.pumpAndSettle();

    expect(find.text('فصلي'), findsOneWidget);
    await tester.tap(find.text('فصلي'));
    await tester.pumpAndSettle();
    expect(find.text('فصل تاني'), findsNothing);
  });
}
