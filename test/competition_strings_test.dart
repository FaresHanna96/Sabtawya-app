import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';

void main() {
  test('how many papers and stages, as it is said', () {
    expect([0, 1, 2, 3, 10, 11, 24].map(AppStrings.papersCountLabel), [
      'مفيش أوراق',
      'ورقة واحدة',
      'ورقتين',
      '3 أوراق',
      '10 أوراق',
      '11 ورقة',
      '24 ورقة',
    ]);
    expect([1, 2, 4].map(AppStrings.stagesCountLabel),
        ['مرحلة واحدة', 'مرحلتين', '4 مراحل']);
    expect([1, 2, 11].map(AppStrings.competitionStageNumber),
        ['المرحلة الأولى', 'المرحلة التانية', 'المرحلة 11']);
  });
}
