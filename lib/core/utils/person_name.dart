import '../../data/models/child.dart';
import '../l10n/app_strings.dart';
import 'arabic_sort.dart';

/// A person's name must be ثلاثي: at least [requiredParts] parts, where a
/// compound name (عبد المسيح، أبو سيفين، ماري جرجس) is one part.
///
/// The database counts the same way in `person_name_parts()` for its weekly
/// reminder: change both together.
class PersonName {
  const PersonName._();

  static const requiredParts = 3;

  /// Words that only make a name together with the next one. Written the way
  /// [ArabicSort.key] leaves them (أ as ا, ى as ي).
  static const _prefixes = {'عبد', 'ابو', 'ابي', 'ام'};

  /// ماري / مار join only a saint's name: «ماري عادل» is two names.
  static const _mari = {'ماري', 'مار'};
  static const _saints = {
    'جرجس',
    'مينا',
    'يوحنا',
    'مرقس',
    'بقطر',
    'يعقوب',
    'افرام',
  };

  static final _letter = RegExp('[ء-يٱ-ۓa-z]');

  /// How many names [name] holds. A girl whose first name is ماري keeps it as
  /// a name of its own ([gender]), since there it is not the saint's.
  static int partCount(String name, {Gender? gender}) {
    final words = ArabicSort.key(name)
        .split(' ')
        .where(_letter.hasMatch)
        .toList();
    var parts = 0;
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      final next = i + 1 < words.length ? words[i + 1] : null;
      if (_prefixes.contains(word)) {
        // With nothing after it, it is not a name.
        if (next == null) break;
        i++;
      } else if (_mari.contains(word) &&
          next != null &&
          _saints.contains(next) &&
          !(i == 0 && gender == Gender.girl)) {
        i++;
      }
      parts++;
    }
    return parts;
  }

  static bool isFull(String name, {Gender? gender}) =>
      partCount(name, gender: gender) >= requiredParts;

  /// True when two spellings differ only in their spaces.
  static bool isSame(String a, String b) => _collapsed(a) == _collapsed(b);

  static String _collapsed(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// Checks a name typed into a form. The name already stored ([original]), left
/// as it is, always passes, so an old short name never blocks saving the rest.
String? validatePersonName(
  String? value, {
  required String requiredMessage,
  String? original,
  Gender? gender,
}) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return requiredMessage;
  if (original != null && PersonName.isSame(text, original)) return null;
  return PersonName.isFull(text, gender: gender)
      ? null
      : AppStrings.nameThreeParts;
}
