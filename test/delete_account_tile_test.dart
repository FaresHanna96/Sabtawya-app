import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/data/models/profile.dart';
import 'package:sabtawya/features/settings/delete_account_tile.dart';

void main() {
  Future<List<bool>> show(WidgetTester tester, {DateTime? since}) async {
    final asked = <bool>[];
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(
        snackBarTheme:
            const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      ),
      home: Scaffold(
        body: DeleteAccountTile(
          load: () async => since,
          save: (wanted) async {
            asked.add(wanted);
            return wanted ? DateTime(2026, 12, 3) : null;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return asked;
  }

  testWidgets('asking needs a yes, then shows it is waiting', (tester) async {
    final asked = await show(tester);
    await tester.tap(find.text(AppStrings.deleteMyAccount));
    await tester.pumpAndSettle();
    expect(find.text(AppStrings.deleteMyAccountBody), findsOneWidget);
    expect(asked, isEmpty);

    await tester.tap(find.text(AppStrings.deleteMyAccountSend));
    await tester.pumpAndSettle();
    expect(asked, [true]);
    expect(find.text(AppStrings.deletionPending), findsOneWidget);
  });

  testWidgets('a waiting request can be taken back', (tester) async {
    final asked = await show(tester, since: DateTime(2026, 12, 1));
    expect(find.text(AppStrings.deletionPending), findsOneWidget);
    await tester.tap(find.text(AppStrings.deletionPending));
    await tester.pumpAndSettle();
    await tester.tap(find.text(AppStrings.deletionWithdraw));
    await tester.pumpAndSettle();
    expect(asked, [false]);
    expect(find.text(AppStrings.deleteMyAccount), findsOneWidget);
  });

  test('a profile reads its deletion request', () {
    final p = Profile.fromMap({
      'id': '1',
      'full_name': 'x',
      'deletion_requested_at': '2026-12-03T10:00:00Z',
    });
    expect(p.deletionRequestedAt, isNotNull);
    expect(Profile.fromMap({'id': '1'}).deletionRequestedAt, isNull);
  });
}
