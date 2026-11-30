import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/utils/phone.dart';

void main() {
  group('validateEgyptMobile', () {
    test('empty is fine', () {
      expect(validateEgyptMobile(null), isNull);
      expect(validateEgyptMobile(''), isNull);
      expect(validateEgyptMobile('   '), isNull);
    });

    test('Egyptian mobiles pass', () {
      for (final n in ['01012345678', '01123456789', '01234567890', '01512345678']) {
        expect(validateEgyptMobile(n), isNull, reason: n);
      }
    });

    test('anything else is refused', () {
      for (final n in ['0123', '0101234567', '010123456789', '01312345678', '0221234567', '201012345678']) {
        expect(validateEgyptMobile(n), AppStrings.mobileEgyptInvalid, reason: n);
      }
    });

    test('the number already stored passes as it is', () {
      expect(validateEgyptMobile('0221234567', original: '0221234567'), isNull);
      expect(
        validateEgyptMobile('0221234568', original: '0221234567'),
        AppStrings.mobileEgyptInvalid,
      );
    });
  });
}
