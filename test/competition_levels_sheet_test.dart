import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/services/connectivity_service.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/competitions/competition_levels_sheet.dart';

import 'support/competition_server.dart';

void main() {
  late CompetitionServer server;
  bool? result;

  setUp(() {
    result = null;
    server = CompetitionServer()
      ..stage('s1', 'الأولى')
      ..paper('p1', 'مقدمة', '2026-10-24', stage: 's1');
  });
  tearDown(() async {
    ConnectivityService.instance.markOnline();
    await server.dispose();
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (context, app) =>
          Directionality(textDirection: TextDirection.rtl, child: app!),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                result = await 
                    editCompetitionLevels(context, 'y', 'g-y'),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  List<String> typed(WidgetTester tester) => [
        for (final f in tester.widgetList<TextField>(find.byType(TextField)))
          f.controller!.text,
      ];

  Future<void> fill(WidgetTester tester, List<String> values) async {
    for (final (i, v) in values.indexed) {
      await tester.enterText(find.byType(TextField).at(i), v);
    }
    await tester.tap(find.text(AppStrings.save));
    await tester.pumpAndSettle();
  }

  testWidgets('opens with the usual levels and saves the new ones',
      (tester) async {
    await open(tester);
    expect(typed(tester), ['85', '50', '1']);
    await fill(tester, ['90', '60', '10']);

    final sent = server.writes.single.$2;
    expect(sent['p_version'], 'v1');
    final group = sent['p_setup']['groups'].single;
    expect(group['levels'], {'first': 90, 'second': 60, 'third': 10});
    expect(group['stages'].single['papers'].single['id'], 'p1');
    expect(find.byType(TextField), findsNothing);
    expect(result, isTrue);
  });

  for (final (why, values) in [
    ('out of order', ['50', '85', '1']),
    ('equal', ['85', '85', '1']),
    ('above 100', ['101', '50', '1']),
    ('zero', ['85', '50', '0']),
    ('empty', ['85', '', '1']),
  ]) {
    testWidgets('$why is not saved and says why', (tester) async {
      await open(tester);
      await fill(tester, values);
      expect(server.writes, isEmpty);
      expect(find.text(AppStrings.competitionLevelsOrder), findsOneWidget);
      expect(typed(tester), values);
    });
  }

  testWidgets('a refused save shows why and keeps the numbers',
      (tester) async {
    await open(tester);
    server.version++; // somebody else saved
    await fill(tester, ['90', '60', '10']);
    expect(find.text('حد تاني عدّل المسابقات. افتح الصفحة تاني'), findsOneWidget);
    expect(typed(tester), ['90', '60', '10']);
  });

  testWidgets('needs the internet to open, and to save', (tester) async {
    ConnectivityService.instance.markOffline();
    await open(tester);
    expect(find.text(AppStrings.needsConnection), findsOneWidget);
    expect(find.byType(TextField), findsNothing);

    ConnectivityService.instance.markOnline();
    await open(tester);
    ConnectivityService.instance.markOffline();
    await fill(tester, ['90', '60', '10']);
    expect(server.writes, isEmpty);
    expect(typed(tester), ['90', '60', '10']);
    expect(find.text(AppStrings.needsConnection), findsWidgets);
  });
}
