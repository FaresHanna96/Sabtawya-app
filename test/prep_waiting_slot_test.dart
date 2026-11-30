// A prep that is not approved yet: its slot is orange and says so, without
// counting as marked.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/theme/app_theme.dart';
import 'package:sabtawya/features/servant_activities/servant_day_widgets.dart';

void main() {
  testWidgets('a waiting prep is orange, not marked', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 70,
            child: ServantSlot(
              label: AppStrings.prepPending,
              icon: Icons.hourglass_top_rounded,
              color: AppColors.orange,
              on: false,
              attention: true,
              onTap: () {},
            ),
          ),
        ),
      ),
    ));
    final label = tester.widget<Text>(find.text(AppStrings.prepPending));
    expect(label.style!.color, AppColors.orangeText);
    expect(
      tester.widget<Icon>(find.byIcon(Icons.hourglass_top_rounded)).color,
      AppColors.orange,
    );
    expect(
      tester.getSemantics(find.byType(ServantSlot)),
      isSemantics(
        label: AppStrings.prepPending,
        isButton: true,
        isToggled: false,
      ),
    );
    semantics.dispose();
  });
}
