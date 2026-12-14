import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/class_health.dart';
import 'package:sabtawya/data/models/reports.dart';
import 'package:sabtawya/data/models/school_class.dart';
import 'package:sabtawya/features/classes/classes_screen.dart';

/// A class with every tag at once: no servant, not recorded, absences.
ClassCard _card() => ClassCard(
      overview: const ClassOverview(
        classId: 'c3',
        className: 'صف 3',
        sortOrder: 1,
        isActive: true,
        activeChildren: 12,
        boysCount: 6,
        girlsCount: 6,
        servantsCount: 0,
        patronName: 'القديس مارمرقس',
      ),
      accent: Colors.green,
      saturday: DateTime(2026, 12, 12),
      facts: const ClassCardFacts(
        week:
            ClassWeek(classId: 'c3', present: 0, children: 12, recorded: false),
        score: 72,
        level: HealthLevel.amber,
        absent: 4,
      ),
      onRecord: () {},
      onTap: () {},
    );

void main() {
  // The card sizes itself to its tags: however many lines they wrap onto at
  // a phone, nothing overflows.
  for (final width in [288.0, 320.0, 343.0, 380.0]) {
    testWidgets('a class card with every tag fits a $width px row', (t) async {
      await t.pumpWidget(MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [SizedBox(width: width, child: _card())],
              ),
            ),
          ),
        ),
      ));
      await t.pump(const Duration(seconds: 2));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets(
      'a narrow row with large text cuts neither the name nor the count',
      (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [SizedBox(width: 340, child: _card())],
            ),
          ),
        ),
      ),
    ));
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
    for (final text in ['صف 3', '12 ${AppStrings.pillChildren}']) {
      final paragraph = t.renderObject<RenderParagraph>(find.text(text));
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }
  });
}
