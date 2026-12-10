// The children list's filters: one button, a sheet, and a chip per filter on.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/data/models/child.dart';
import 'package:sabtawya/features/children/child_filters.dart';

class _Host extends StatefulWidget {
  const _Host({this.showBadges = true});

  final bool showBadges;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  ChildFilter filter = const ChildFilter();
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ChildFilterBar(
            filter: filter,
            searchController: search,
            resultCount: 5,
            totalCount: 79,
            showBadges: widget.showBadges,
            onChanged: (f) => setState(() => filter = f),
          ),
        ),
      );
}

void main() {
  ChildFilter current(WidgetTester tester) =>
      tester.state<_HostState>(find.byType(_Host)).filter;

  Future<void> pump(WidgetTester tester, {bool badges = true}) async {
    tester.view.physicalSize = const Size(800, 1800);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light(), home: _Host(showBadges: badges)));
  }

  Future<void> choose(WidgetTester tester, List<String> labels) async {
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await tester.pumpAndSettle();
    for (final l in labels) {
      await tester.ensureVisible(find.text(l).last);
      await tester.tap(find.text(l).last);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('nothing on: only the search and the button', (tester) async {
    await pump(tester);
    expect(find.text(AppStrings.filterButton), findsOneWidget);
    expect(find.text(AppStrings.all), findsNothing);
    expect(find.byIcon(Icons.close_rounded), findsNothing);
    expect(find.text(AppStrings.clearFilters), findsNothing);
  });

  testWidgets('«تم» applies; each filter is a chip that takes itself off',
      (tester) async {
    await pump(tester);
    await choose(tester, [AppStrings.quickAbsent, AppStrings.girls]);
    expect(current(tester).quick, isNull); // not before «تم»
    await tester.tap(find.text(AppStrings.done));
    await tester.pumpAndSettle();
    expect(current(tester).quick, QuickFilter.absent);
    expect(current(tester).gender, Gender.girl);
    expect(find.text('${AppStrings.filterButton} (2)'), findsOneWidget);
    expect(find.text(AppStrings.filterShowing(5, 79)), findsOneWidget);

    await tester.tap(find.text(AppStrings.girls));
    await tester.pumpAndSettle();
    expect(current(tester).gender, isNull);
    expect(current(tester).quick, QuickFilter.absent);
  });

  testWidgets('closing the sheet without «تم» changes nothing', (tester) async {
    await pump(tester);
    await choose(tester, [AppStrings.boys]);
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.done), findsNothing);
    expect(current(tester).gender, isNull);
  });

  testWidgets('the order is named, and shows when it is not by name',
      (tester) async {
    await pump(tester);
    final oldest = ChildSort.age.describe(ascending: false);
    await choose(tester, [oldest, AppStrings.done]);
    expect(current(tester).sort, ChildSort.age);
    expect(current(tester).ascending, isFalse);
    expect(find.text(oldest), findsOneWidget);
    // An order hides nobody: no «5 من 79».
    expect(find.text(AppStrings.filterShowing(5, 79)), findsNothing);
    await tester.tap(find.text(oldest));
    await tester.pumpAndSettle();
    expect(current(tester).isSorted, isFalse);
  });

  testWidgets('clearing in the sheet keeps the search; on the page, not',
      (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), 'مينا');
    await tester.pump();
    await choose(tester, [
      AppStrings.inactiveChip,
      AppStrings.clearFilters,
      AppStrings.done,
    ]);
    expect(current(tester).inactiveOnly, isFalse);
    expect(current(tester).query, 'مينا');
    await tester.tap(find.text(AppStrings.clearFilters));
    await tester.pumpAndSettle();
    expect(current(tester).query, '');
    expect(find.text('مينا'), findsNothing);
  });

  testWidgets('a servant has no badge section', (tester) async {
    await pump(tester, badges: false);
    await choose(tester, []);
    expect(find.text(AppStrings.filterBadge), findsNothing);
    expect(find.text(AppStrings.filterGender), findsOneWidget);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester);
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    await tester.pumpAndSettle();
    await choose(tester, [AppStrings.quickBirthdayMonth]);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text(AppStrings.done));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
