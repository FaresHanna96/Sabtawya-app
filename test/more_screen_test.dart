import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/widgets/motion.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/home/more_entries.dart';
import 'package:sabtawya/features/home/more_screen.dart';

Future<List<MoreEntry>> _pump(
  WidgetTester tester, {
  MoreRole role = MoreRole.admin,
  Map<MoreCount, int> counts = const {},
  VoidCallback? onWhatsNew,
  VoidCallback? onSearch,
  ThemeData? theme,
}) async {
  final opened = <MoreEntry>[];
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: theme,
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: MoreView(
            role: role,
            name: 'مينا فايز',
            roleLabel: 'أمين الخدمة',
            subtitle: '2026 - 2027',
            counts: counts,
            version: AppStrings.versionLabel('1.0.50', 51),
            onOpen: opened.add,
            onSearch: onSearch ?? () {},
            onWhatsNew: onWhatsNew,
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(seconds: 2));
  return opened;
}

void main() {
  testWidgets('the card says who you are and opens your page', (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MoreView(
          role: MoreRole.admin,
          name: 'مينا فايز',
          roleLabel: 'أمين الخدمة',
          subtitle: '2026 - 2027',
          counts: const {},
          version: '',
          onOpen: (_) {},
          onSearch: () {},
          onProfile: () => opened++,
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('أمين الخدمة • 2026 - 2027'), findsOneWidget);
    await tester.tap(find.text('مينا فايز'));
    expect(opened, 1);
  });

  testWidgets('the page can always be pulled down to refresh', (tester) async {
    await _pump(tester);
    final list = tester.widget<ListView>(find.byType(ListView).first);
    expect(list.physics, isA<AlwaysScrollableScrollPhysics>());
  });

  testWidgets('the header shows the name, the first letter and role',
      (tester) async {
    await _pump(tester);
    expect(find.text('مينا فايز'), findsOneWidget);
    expect(find.text('م'), findsOneWidget);
    expect(find.text('أمين الخدمة • 2026 - 2027'), findsOneWidget);
  });

  testWidgets('counts show as badges, and nothing at zero', (tester) async {
    await _pump(tester, counts: {
      MoreCount.birthdays: 7,
      MoreCount.missingInfo: 0,
      MoreCount.failedSync: 2,
    });
    expect(find.text('7'), findsOneWidget); // birthdays, in the grid
    expect(find.text('0'), findsNothing);
    await tester.scrollUntilVisible(
      find.text(AppStrings.syncTitle),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('2'), findsOneWidget); // failed sync, on its row
    expect(find.text('0'), findsNothing);
  });

  testWidgets('an open معرض reads «مفتوح» on its tile, not a number',
      (tester) async {
    await _pump(tester, counts: {MoreCount.openFair: 1});
    expect(find.text(AppStrings.fairStatusOpen), findsOneWidget);
    expect(find.text('1'), findsNothing);
    await _pump(tester);
    expect(find.text(AppStrings.fairStatusOpen), findsNothing);
  });

  for (final role in MoreRole.values) {
    testWidgets('$role: fits a small phone with large text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, role: role, counts: {MoreCount.openFair: 1});
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(AppStrings.settingsTitle),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
    });
  }

  // With the app's own font: the test font's letters are another width.
  for (final width in [320.0, 360.0, 412.0]) {
    testWidgets('no name is cut on a phone $width wide', (tester) async {
      await tester.runAsync(() async {
        final font = await File('assets/fonts/Cairo.ttf').readAsBytes();
        await (FontLoader(AppTheme.fontFamily)
              ..addFont(Future.value(ByteData.view(font.buffer))))
            .load();
      });
      for (final role in MoreRole.values) {
        await _pump(tester, role: role, theme: AppTheme.light());
        // Tall enough to build every card at once.
        tester.view.physicalSize = Size(width, 4000);
        tester.view.devicePixelRatio = 1;
        await tester.pumpAndSettle();
        for (final e in MoreCatalog.listedFor(role)) {
          final name = find.text(e.title);
          expect(name, findsOneWidget, reason: e.title);
          final text = tester.renderObject<RenderParagraph>(
              find.descendant(of: name, matching: find.byType(RichText)));
          expect(text.didExceedMaxLines, isFalse, reason: '$role ${e.title}');
        }
      }
    });
  }

  // With the app's own font: a one-line name and a two-line one make tiles
  // of one size, in every row.
  testWidgets('every tile has the same size', (tester) async {
    await tester.runAsync(() async {
      final font = await File('assets/fonts/Cairo.ttf').readAsBytes();
      await (FontLoader(AppTheme.fontFamily)
            ..addFont(Future.value(ByteData.view(font.buffer))))
          .load();
    });
    for (final role in MoreRole.values) {
      await _pump(tester, role: role, theme: AppTheme.light());
      tester.view.physicalSize = const Size(375, 4000);
      tester.view.devicePixelRatio = 1;
      await tester.pumpAndSettle();
      final sizes = {
        for (final tile in find.byType(Bounce).evaluate())
          tester.getSize(find.byWidget(tile.widget)),
      };
      expect(sizes, hasLength(1), reason: '$role: $sizes');
    }
  });

  testWidgets('a group lists its entries one under the other', (tester) async {
    await _pump(tester);
    await tester.scrollUntilVisible(
      find.text(AppStrings.settingsTitle),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.getCenter(find.text(AppStrings.settingsTitle)).dy,
        greaterThan(tester.getBottomLeft(find.text(AppStrings.tourMenu)).dy));
  });

  testWidgets('a tile opens its entry', (tester) async {
    final opened = await _pump(tester);
    await tester.tap(find.text(AppStrings.birthdaysTitle));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened.single.id, 'birthdays');
  });

  testWidgets('the box opens the one search, it does not filter here',
      (tester) async {
    var asked = 0;
    await _pump(tester, onSearch: () => asked++);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text(AppStrings.searchEverything));
    expect(asked, 1);
  });

  testWidgets('a class servant sees no admin card and no competitions',
      (tester) async {
    await _pump(tester, role: MoreRole.servant);
    await tester.scrollUntilVisible(
      find.text(AppStrings.settingsTitle),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(AppStrings.moreAdmin), findsNothing);
    expect(find.text(AppStrings.competitions), findsNothing);
    expect(find.text(AppStrings.importChildren), findsOneWidget);
  });

  testWidgets('the update check row is tappable', (tester) async {
    final opened = await _pump(tester);
    await tester.scrollUntilVisible(
      find.text(AppStrings.checkForUpdates),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // Fully on screen, not just reached at the bottom edge.
    await tester.ensureVisible(find.text(AppStrings.checkForUpdates));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.checkForUpdates));
    await tester.pump(const Duration(milliseconds: 300));
    expect(opened.single.id, MoreCatalog.updatesId);
  });

  testWidgets('the footer shows the version and what is new', (tester) async {
    var asked = 0;
    await _pump(tester, onWhatsNew: () => asked++);
    await tester.scrollUntilVisible(
      find.text(AppStrings.whatsNewTitle),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('الإصدار 1.0.50 (51)'), findsOneWidget);
    await tester.tap(find.text(AppStrings.whatsNewTitle));
    expect(asked, 1);
  });
}
