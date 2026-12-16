import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';

void main() {
  test('how many papers, as it is said', () {
    expect(
      [1, 2, 3, 10, 11, 24].map(AppStrings.competitionsCountLabel),
      [
        'مسابقة واحدة',
        'مسابقتين',
        '3 مسابقات',
        '10 مسابقات',
        '11 مسابقة',
        '24 مسابقة',
      ],
    );
  });
}
