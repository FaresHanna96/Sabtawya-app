// «الترتيب», «ملخص الفصول» and who hasn't handed a paper in.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/core/widgets/class_filter_chips.dart';
import 'package:sabtawya/core/widgets/class_group_header.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/competitions/class_summary_tab.dart';
import 'package:sabtawya/features/competitions/competition_detail_screen.dart';
import 'package:sabtawya/features/competitions/competitions_screen.dart';
import 'package:sabtawya/features/competitions/hand_in_list.dart';
import 'package:sabtawya/features/competitions/missing_children_screen.dart';
import 'package:sabtawya/features/competitions/ranking_tab.dart';
import 'package:sabtawya/state/session_controller.dart';

import 'support/competition_server.dart' hide Row;
import 'support/permission_session.dart';

void main() {
  late CompetitionServer server;

  setUp(() async {
    server = CompetitionServer();
    await server.signIn();
  });
  tearDown(() => server.dispose());

  /// Three papers held out of eight. Stage 1: p1, p2. Stage 2: p3, then p4
  /// not held. Stage 3: nothing held.
  void fill() {
    server
      ..child('a', 'أبانوب', classId: 'c1', className: '3 ولاد')
      ..child('b', 'بيشوي', classId: 'c1', className: '3 ولاد')
      ..child('m', 'مارينا',
          classId: 'c2', className: '3 بنات', order: 2, gender: 'girl')
      ..child('n', 'نانسي',
          classId: 'c2', className: '3 بنات', order: 2, gender: 'girl')
      ..child('t', 'توماس', classId: 'c3', className: '4 ولاد', order: 3)
      ..stage('s1', 'المرحلة الأولى')
      ..stage('s2', 'المرحلة التانية')
      ..stage('s3', 'المرحلة التالتة')
      ..paper('p1', 'مقدمة', '2026-10-24',
          stage: 's1', marked: {'a': 10, 'b': 5, 'm': 8, 't': 10})
      ..paper('p2', 'لوقا 1', '2026-10-31',
          stage: 's1', marked: {'a': 8, 'b': 5, 't': 8})
      ..paper('p3', 'لوقا 2', '2026-11-07', stage: 's2', marked: {'b': 10})
      ..paper('p4', 'لوقا 3', '2026-11-14', stage: 's2');
    for (var i = 5; i <= 8; i++) {
      server.paper(
          'p$i', 'لوقا ${i - 1}', '2026-12-${i + 1 < 10 ? '0' : ''}${i + 1}',
          stage: 's3');
    }
  }

  // Not pumpAndSettle: the empty page's picture never stops moving.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> open(
    WidgetTester tester, {
    String? tab,
    String? year,
    Size size = const Size(700, 2600),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider<SessionController>.value(
      value: PermissionSession(role: AppRole.admin),
      child: MaterialApp(
        theme: AppTheme.light(),
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: Directionality(textDirection: TextDirection.rtl, child: app!),
        ),
        home: const CompetitionsScreen(),
      ),
    ));
    await settle(tester);
    // Long answers are read in another isolate, in real time.
    for (var i = 0; i < 50 && find.byType(GroupCard).evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    if (year != null) await tap(tester, find.text(year));
    await tap(tester, find.byType(GroupCard));
    if (tab != null) await tap(tester, find.widgetWithText(Tab, tab));
  }

  /// «place name total percent level» of every row, in order.
  List<String> ranked(WidgetTester tester) => [
        for (final r in tester.widgetList<RankingRow>(find.byType(RankingRow)))
          '${r.row.place} ${r.row.child.name} ${r.row.score.total}',
      ];
  Finder rankRow(String name) => find
      .byWidgetPredicate((w) => w is RankingRow && w.row.child.name == name);
  Finder inside(Finder where, String text) =>
      find.descendant(of: where, matching: find.text(text));
  Finder classRow(String name) => find.byWidgetPredicate(
      (w) => w is ClassLevelsRow && w.levels.className == name);
  Finder handedRow(String title) =>
      find.byWidgetPredicate((w) => w is HandedInRow && w.paper.title == title);

  Future<void> choose(WidgetTester tester, List<String> classes) async {
    await tap(tester, find.byType(ClassFilterChips));
    for (final c in classes) {
      await tap(
          tester,
          find.descendant(
              of: find.byType(BottomSheet), matching: find.text(c)));
    }
    await tap(
        tester,
        find.descendant(
            of: find.byType(BottomSheet), matching: find.byType(FilledButton)));
  }

  group('الترتيب', () {
    testWidgets('the year so far, then one stage, then one with nothing yet',
        (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsRanking);
      expect(find.text('المسابقة لحد دلوقتي: 3 أجزاء من 8، الدرجة من 30'),
          findsOneWidget);
      // أبانوب and توماس 18, then بيشوي 20 leads; نانسي handed in nothing.
      expect(ranked(tester),
          ['1 بيشوي 20', '2 أبانوب 18', '2 توماس 18', '4 مارينا 8']);
      expect(inside(rankRow('أبانوب'), '60%'), findsOneWidget);
      expect(inside(rankRow('أبانوب'), 'مستوى تانى'), findsOneWidget);
      expect(inside(rankRow('أبانوب'), '3 ولاد • جزئين'), findsOneWidget);

      await tap(tester, find.text('الأولى'));
      expect(
          find.text('المرحلة الأولى: جزئين، الدرجة من 20'), findsOneWidget);
      expect(ranked(tester),
          ['1 أبانوب 18', '1 توماس 18', '3 بيشوي 10', '4 مارينا 8']);
      expect(inside(rankRow('أبانوب'), 'مستوى اول'), findsOneWidget);

      await tap(tester, find.text('التانية'));
      expect(find.text('المرحلة التانية: جزء واحد من 2، الدرجة من 10'),
          findsOneWidget);

      await tap(tester, find.text('التالتة'));
      expect(find.byType(RankingRow), findsNothing);
      expect(find.text(AppStrings.noScoresYet), findsOneWidget);
    });

    testWidgets('chosen classes are ranked among themselves', (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsRanking);
      await tap(tester, find.text('الأولى'));
      await choose(tester, ['3 ولاد', '4 ولاد']);
      expect(ranked(tester), ['1 أبانوب 18', '1 توماس 18', '3 بيشوي 10']);
      await tap(tester, find.byIcon(Icons.close));
      await choose(tester, ['3 بنات']);
      expect(ranked(tester), ['1 مارينا 8']);
    });

    testWidgets('grouped by level, and one level alone', (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsRanking);
      List<(String, int)> groups() => [
            for (final h in tester.widgetList<ClassGroupHeader>(
                find.byType(ClassGroupHeader)))
              (h.name, h.count),
          ];
      Finder level(String name, int n) =>
          find.widgetWithText(ChoiceChip, '$name ($n)');
      await tap(tester, find.text('الأولى'));
      expect(groups(), [('مستوى اول', 2), ('مستوى تانى', 1), ('مستوى تالت', 1)]);
      expect(level(AppStrings.all, 4), findsOneWidget);
      // In full: «مستوى اول», and «بدون مستوى».
      for (final (chip, word) in [
        (level('اول', 2), 'مستوى'),
        (level('تانى', 1), 'مستوى'),
        (level('تالت', 1), 'مستوى'),
        (level('مستوى', 0), 'بدون'),
      ]) {
        expect(inside(chip, word), findsOneWidget);
      }

      // The places stay those among everyone.
      await tap(tester, level('تانى', 1));
      expect(groups(), [('مستوى تانى', 1)]);
      expect(ranked(tester), ['3 بيشوي 10']);
      // Nobody is in «بدون», so it can't be opened.
      expect(tester.widget<ChoiceChip>(level('مستوى', 0)).onSelected, isNull);

      // It follows the stage and the classes.
      await tap(tester, find.text('التانية'));
      expect(level('تانى', 0), findsOneWidget);
      expect(find.byType(RankingRow), findsNothing);
      expect(find.text(AppStrings.competitionNobodyInLevel), findsOneWidget);
      await tap(tester, find.text('الأولى'));
      await choose(tester, ['3 ولاد']);
      expect(level('اول', 1), findsOneWidget);
      expect(ranked(tester), ['2 بيشوي 10']);
      await tap(tester, level(AppStrings.all, 2));
      expect(ranked(tester), ['1 أبانوب 18', '2 بيشوي 10']);
    });

    testWidgets('a percentage never reads as a level it did not reach',
        (tester) async {
      server
        ..child('a', 'أبانوب')
        ..stage('s1', 'الأولى')
        ..paper('p1', 'مقدمة', '2026-10-24',
            stage: 's1', max: 13, marked: {'a': 11});
      await open(tester, tab: AppStrings.competitionsRanking);
      // 84.6%
      expect(inside(rankRow('أبانوب'), '84%'), findsOneWidget);
      expect(inside(rankRow('أبانوب'), 'مستوى تانى'), findsOneWidget);
    });

    testWidgets('nothing held this year', (tester) async {
      server
        ..child('a', 'أبانوب')
        ..stage('s1', 'الأولى')
        ..paper('p1', 'مقدمة', '2026-10-24', stage: 's1');
      await open(tester, tab: AppStrings.competitionsRanking);
      expect(find.text(AppStrings.noScoresYet), findsOneWidget);
      await tap(
          tester, find.widgetWithText(Tab, AppStrings.competitionsSummary));
      expect(find.text(AppStrings.noScoresYet), findsOneWidget);
    });

    testWidgets('the stages in full words, grey while without marks',
        (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsRanking);
      Finder choice(String name) => find.ancestor(
          of: find.descendant(
              of: find.byType(StageBar), matching: find.text(name)),
          matching: find.byType(InkWell));
      Color? colour(String name) => tester
          .widget<Text>(find.descendant(
              of: find.byType(StageBar), matching: find.text(name)))
          .style
          ?.color;
      expect(inside(choice(AppStrings.competitionAll), 'كل'), findsOneWidget);
      expect(inside(choice('الأولى'), 'المرحلة'), findsOneWidget);
      expect(colour('الأولى'), AppColors.navy);
      expect(colour('التالتة'), AppColors.muted);
      // Easy to hit with a thumb.
      expect(
          tester.getSize(choice('الأولى')).height, greaterThanOrEqualTo(48));
    });

    testWidgets('a past year, all of it', (tester) async {
      fill();
      server
        ..years = [testYear('y'), testYear('old', current: false, start: 2025)]
        ..stage('o', 'المرحلة الأولى', year: 'old')
        ..paper('o1', 'زمان', '2025-10-25',
            stage: 'o', year: 'old', marked: {'a': 4}, className: '2 ولاد');
      await open(tester,
          tab: AppStrings.competitionsRanking, year: '2025 - 2026');
      expect(
          find.text('المسابقة كلها: جزء واحد، الدرجة من 10'), findsOneWidget);
      expect(ranked(tester), ['1 أبانوب 4']);
      expect(
          inside(rankRow('أبانوب'), '2 ولاد • جزء واحد'), findsOneWidget);
    });
  });

  group('ملخص الفصول', () {
    testWidgets('each class by level, the total, and the papers held',
        (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsSummary);
      await tap(tester, find.text('الأولى'));
      List<int> of(String name) {
        final l = tester.widget<ClassLevelsRow>(classRow(name)).levels;
        return [l.children, l.first, l.second, l.third, l.none];
      }

      expect(of('3 ولاد'), [2, 1, 1, 0, 0]);
      expect(of('3 بنات'), [2, 0, 0, 1, 1]);
      expect(of('4 ولاد'), [1, 1, 0, 0, 0]);
      expect(of(AppStrings.total), [5, 2, 1, 1, 1]);
      expect(handedRow('مقدمة'), findsOneWidget);
      expect(inside(handedRow('مقدمة'), '4 من 5'), findsOneWidget);
      expect(handedRow('لوقا 2'), findsNothing);

      // The year lists every paper held, and only those.
      await tap(tester, find.text(AppStrings.competitionAll));
      expect(find.byType(HandedInRow), findsNWidgets(3));

      await tap(tester, find.text('التالتة'));
      expect(find.byType(ClassLevelsRow), findsNothing);
      expect(find.text(AppStrings.noScoresYet), findsOneWidget);
    });

    testWidgets('a class opens its ranking, in the stage being shown',
        (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsSummary);
      // Left on one level, it opens on all of them.
      await tap(tester, find.widgetWithText(Tab, AppStrings.competitionsRanking));
      await tap(tester, find.text('الأولى'));
      await tap(tester, find.widgetWithText(ChoiceChip, 'تالت (1)'));
      await tap(tester, find.widgetWithText(Tab, AppStrings.competitionsSummary));
      await tap(tester, classRow('3 ولاد'));
      expect(ranked(tester), ['1 أبانوب 18', '2 بيشوي 10']);
      expect(
          find.text('المرحلة الأولى: جزئين، الدرجة من 20'), findsOneWidget);
    });
  });

  group('who has not handed in', () {
    testWidgets('by class, with what each handed in this year', (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsSummary);
      await tap(tester, handedRow('لوقا 1'));
      expect(find.byType(MissingChildrenScreen), findsOneWidget);
      expect(find.text('الجزء ده سلّمه 3 من 5'), findsOneWidget);
      expect(find.text('أبانوب'), findsOneWidget);
      expect(find.text('مارينا'), findsOneWidget);
      await tap(tester, find.widgetWithText(HandInCount, AppStrings.competitionMissing));
      expect(find.text('نانسي'), findsOneWidget);
      expect(find.text('أبانوب'), findsNothing);

      await tap(tester, find.byType(BackButtonIcon).last);
      await tap(tester, handedRow('لوقا 2'));
      expect(find.text(AppStrings.giftFilterNotYet), findsNWidgets(4));
      await choose(tester, ['3 بنات']);
      expect(find.text('أبانوب'), findsNothing);
      expect(find.text('مارينا'), findsOneWidget);
    });

    testWidgets('the whole مسابقة by child, with the last one and its day',
        (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionPapers);
      await tap(tester, find.text(AppStrings.competitionByChildren));
      expect([
        for (final c in tester.widgetList<HandInCard>(find.byType(HandInCard)))
          '${c.child.name} ${c.status}',
      ], [
        'أبانوب 2 من 3',
        'بيشوي 3 من 3',
        'نانسي 0 من 3',
        'مارينا 1 من 3',
        'توماس 2 من 3',
      ]);
      expect(find.text('ماسلّمتش ولا جزء'), findsOneWidget);
      expect(find.text('آخر جزء: مقدمة • 24 أكتوبر'), findsOneWidget);
      expect(find.text('آخر جزء: لوقا 1 • 31 أكتوبر'), findsNWidgets(2));
      expect(find.text('آخر جزء: لوقا 2 • 7 نوفمبر'), findsOneWidget);
      await choose(tester, ['3 بنات']);
      expect(find.byType(HandInCard), findsNWidgets(2));
    });

    testWidgets('one class filter for both sides, kept in the جزء opened',
        (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionPapers);
      // The first two stages: only the one being held is open by itself.
      await tap(tester, find.text('المرحلة الأولى'));
      expect(find.text('سلّموا 4 من 5'), findsOneWidget);
      await choose(tester, ['3 بنات']);
      expect(find.text('سلّموا 1 من 2'), findsOneWidget, reason: 'مقدمة');
      expect(find.text('سلّموا 0 من 2'), findsNWidgets(2),
          reason: 'لوقا 1 and لوقا 2');

      await tap(tester, find.text(AppStrings.competitionByChildren));
      expect(find.byType(ClassFilterChips), findsOneWidget);
      expect(find.byType(HandInCard), findsNWidgets(2));

      await tap(tester, find.text(AppStrings.competitionByPapers));
      await tap(tester, find.text('لوقا 1'));
      expect(find.byType(CompetitionDetailScreen), findsOneWidget);
      expect(find.text('مارينا'), findsOneWidget);
      expect(find.text('أبانوب'), findsNothing);
    });

    testWidgets('a mark entered from here updates the list', (tester) async {
      fill();
      await open(tester, tab: AppStrings.competitionsSummary);
      await tap(tester, handedRow('لوقا 1'));
      expect(find.text('9 من 10'), findsNothing);
      await tap(tester, find.text(AppStrings.competitionEnterMarks));
      expect(find.byType(CompetitionDetailScreen), findsOneWidget);
      final row = find
          .ancestor(of: find.text('مارينا'), matching: find.byType(Row))
          .first;
      await tester.enterText(
          find.descendant(of: row, matching: find.byType(TextField)), '9');
      await settle(tester);
      await tap(tester, find.textContaining(AppStrings.save));
      await tap(tester, find.byType(BackButtonIcon).last);
      expect(find.byType(MissingChildrenScreen), findsOneWidget);
      expect(find.text('الجزء ده سلّمه 4 من 5'), findsOneWidget);
      expect(find.text('9 من 10'), findsOneWidget);
      // The message at the bottom goes before the next tap.
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('everyone handed in', (tester) async {
      server
        ..child('a', 'أبانوب')
        ..stage('s1', 'الأولى')
        ..paper('p1', 'مقدمة', '2026-10-24', stage: 's1', marked: {'a': 0});
      await open(tester, tab: AppStrings.competitionsSummary);
      await tap(tester, handedRow('مقدمة'));
      expect(find.text(AppStrings.competitionAllHandedIn), findsOneWidget);
      expect(find.text('أبانوب'), findsOneWidget);
      expect(find.text('0 من 10'), findsOneWidget);
    });
  });

  testWidgets('180 children and 30 papers fit a small phone with big text',
      (tester) async {
    for (final (i, c) in [
      '3 ولاد', '3 بنات', '4 ولاد', '4 بنات', //
      '5 ولاد', '5 بنات', '6 ولاد', '6 بنات',
    ].indexed) {
      for (var k = 0; k < 23; k++) {
        server.child('$i-$k', 'أنطونيوس عبد المسيح جرجس إبراهيم $k',
            classId: 'c$i', className: c, order: i);
      }
    }
    for (var s = 0; s < 4; s++) {
      server.stage('s$s', 'المرحلة رقم $s بإسم طويل');
      for (var p = 0; p < 8; p++) {
        final day = DateTime(2026, 10, 3 + 7 * (s * 8 + p));
        server.paper('$s$p', 'إنجيل معلمنا لوقا إصحاح $p - ج$s',
            day.toIso8601String().substring(0, 10),
            stage: 's$s',
            marked: {
              for (var i = 0; i < 8; i++)
                for (var k = 0; k < 20; k++) '$i-$k': (k + p) % 11,
            });
      }
    }
    await open(tester,
        tab: AppStrings.competitionsRanking,
        size: const Size(320, 640),
        textScale: 1.3);
    // Long answers are read in another isolate, in real time.
    for (var i = 0;
        i < 50 && find.byType(RankingRow).evaluate().isEmpty;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
    }
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(find.byType(RankingRow), findsWidgets);
    await tap(tester, find.widgetWithText(Tab, AppStrings.competitionsSummary));
    expect(tester.takeException(), isNull);
    await tester.drag(find.byType(ClassSummaryTab), const Offset(0, -900));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.byType(HandedInRow).first);
    await settle(tester);
    await tap(tester, find.byType(HandedInRow).first);
    expect(find.byType(MissingChildrenScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tap(tester, find.byType(BackButtonIcon).last);
    await tap(tester, find.widgetWithText(Tab, AppStrings.competitionPapers));
    await tap(tester, find.text(AppStrings.competitionByChildren));
    expect(find.byType(HandInCard), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
