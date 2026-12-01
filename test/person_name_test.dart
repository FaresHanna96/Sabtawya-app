// The one rule for a person's name: at least three parts, compound names
// counting as one.
import 'package:flutter_test/flutter_test.dart';
import 'package:sabtawya/core/l10n/app_strings.dart';
import 'package:sabtawya/core/utils/person_name.dart';
import 'package:sabtawya/data/models/child.dart';

void main() {
  group('counting the parts of a name', () {
    final cases = <String, int>{
      '': 0,
      '   ': 0,
      'مينا': 1,
      'مينا عادل': 2,
      'مينا عادل فهمي': 3,
      '  مينا   عادل  فهمي  ': 3,
      'مينا عادل فهمي حنا': 4,
      'مينا عبد المسيح': 2,
      'مينا عادل عبد المسيح': 3,
      'عبد المسيح عادل فهمي': 3,
      'مينا أبو سيفين': 2,
      'مينا ابى سيفين فهمي': 3,
      'ام النور عادل': 2,
      'مينا ماري جرجس': 2,
      'مينا مارى مينا فهمي': 3,
      'مار يوحنا عادل': 2,
      // ماري is joined only to a saint's name.
      'مينا ماري عادل': 3,
      // A prefix with nothing after it is not a name.
      'مينا عادل عبد': 2,
      // Punctuation on its own is not a name.
      'مينا عادل .': 2,
      // Written as one word it is one word anyway.
      'مينا عادل عبدالمسيح': 3,
    };
    cases.forEach((name, parts) {
      test('"$name" has $parts', () {
        expect(PersonName.partCount(name), parts);
      });
    });

    test('a girl whose first name is ماري keeps it', () {
      expect(PersonName.partCount('ماري جرجس حنا', gender: Gender.girl), 3);
      expect(PersonName.partCount('ماري جرجس حنا', gender: Gender.boy), 2);
      expect(PersonName.partCount('ماري جرجس حنا'), 2);
      // Later in the name it is a father's or grandfather's name.
      expect(PersonName.partCount('مريم ماري جرجس', gender: Gender.girl), 2);
    });
  });

  group('validating a typed name', () {
    String? check(String? value, {String? original}) => validatePersonName(
          value,
          requiredMessage: AppStrings.childNameRequired,
          original: original,
        );

    test('an empty name asks for the name', () {
      expect(check(null), AppStrings.childNameRequired);
      expect(check('  '), AppStrings.childNameRequired);
    });

    test('fewer than three parts is refused, three pass', () {
      expect(check('مينا عادل'), AppStrings.nameThreeParts);
      expect(check('مينا عادل فهمي'), isNull);
    });

    test('a stored short name left as it is passes, extra spaces aside', () {
      expect(check('مينا عادل', original: 'مينا عادل'), isNull);
      expect(check(' مينا  عادل ', original: 'مينا عادل'), isNull);
    });

    test('a changed name must have three parts', () {
      expect(check('مينا عماد', original: 'مينا عادل'),
          AppStrings.nameThreeParts);
      expect(check('مينا عادل فهمي', original: 'مينا عادل'), isNull);
    });

    test('a stored name cannot be emptied', () {
      expect(check('', original: 'مينا'), AppStrings.childNameRequired);
    });
  });
}
