import 'dart:math';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_date_utils.dart';
import 'excel_service.dart';
import 'pptx_file.dart';
import 'slide_art.dart';

const _violet = '4A2C82';
const _pink = 'FF5C8A';
const _yellow = 'FFD23F';
const _sky = '3EC1F3';
const _green = '4CC98A';
const _orange = 'FF8A3D';
const _white = 'FFFFFF';
const _ink = '3A2466';
const _balloons = [_pink, _yellow, _sky, _green, _orange];

/// The birthdays PowerPoint: an opening with a cake, each month's names with
/// their days, then a wish. Balloons float up, the candles flicker and
/// confetti falls all the while.
class BirthdaySlides {
  const BirthdaySlides._();

  /// Each month's own background, dark enough for white words.
  static const _months = ['D93A6E', '1B82C4', '7B4BD0', 'D4602A'];

  /// [rows] come by date. With [classes] each month goes class by class in
  /// that order. [who] they are stands on the opening. Null with no rows.
  static List<int>? build(
    List<BirthdayRow> rows, {
    required String who,
    List<String>? classes,
  }) {
    if (rows.isEmpty) return null;
    final months = {for (final r in rows) r.birthDate.month}.toList()..sort();
    final title = months.length == 1
        ? _monthTitle(months.single)
        : AppStrings.birthdaysTitle;
    final slides = [_opening(title, who, rows.length)];
    for (final (i, month) in months.indexed) {
      final color = _months[i % _months.length];
      final born = [
        for (final r in rows)
          if (r.birthDate.month == month) r,
      ];
      if (months.length > 1) {
        slides.add(_month(_monthTitle(month), born.length, color, i));
      }
      final groups = <String, List<BirthdayRow>>{
        for (final c in classes ?? const <String>[]) c: [],
      };
      for (final r in born) {
        (groups[classes == null ? '' : r.className ?? ''] ??= []).add(r);
      }
      for (final MapEntry(key: name, value: group) in groups.entries) {
        if (group.isEmpty) continue;
        for (final some in SlideArt.split(group)) {
          slides.add(name.isEmpty
              ? _names(_monthTitle(month), who, some, color, slides.length)
              : _names(name, _monthTitle(month), some, color, slides.length));
        }
      }
    }
    slides.add(_wish());
    return PptxFile.pack(slides, title: title, colors: const {
      'dk1': _ink,
      'lt1': _white,
      'dk2': _violet,
      'lt2': 'FFF3F8',
      'accent1': _pink,
      'accent2': _yellow,
      'accent3': _sky,
      'accent4': _green,
      'accent5': _orange,
      'accent6': _violet,
      'hlink': _sky,
      'folHlink': _violet,
    });
  }

  static String _monthTitle(int month) =>
      AppStrings.birthdaySlidesMonth(AppDateUtils.monthName(month));

  static PptxSlide _opening(String title, String who, int count) {
    const middle = PptxSlide.width / 2;
    final s = PptxSlide(_violet);
    SlideArt.rays(s, middle, 2.4, _pink);
    _party(s, 1);
    _bunting(s);
    s.shape('ellipse', middle - 1.7, 0.8, 3.4, 3.4, color: 'FFE3EE');
    _cake(s, middle - 1.25, 1.15, 2.5);
    s
      ..text(title, 0.75, 4.25, 8.5, 1.2,
          size: SlideArt.fit(title, 72, 18), color: _white, title: true)
      ..text(who, 0.75, 5.45, 8.5, 0.7,
          size: SlideArt.fit(who, 34, 30), color: _yellow);
    _pill(s, AppStrings.birthdaysCount(count), middle - 1.8, 6.3);
    return s;
  }

  static PptxSlide _month(String title, int count, String color, int seed) {
    const middle = PptxSlide.width / 2;
    final s = PptxSlide(color);
    SlideArt.rays(s, middle, 2.6, _white);
    _party(s, 20 + seed);
    for (final (dx, dy, size, balloon) in const [
      (-2.45, 0.5, 1.6, _green),
      (0.85, 0.5, 1.6, 'FFC2D6'),
      (-1.0, 0.0, 2.0, _yellow),
    ]) {
      _bobbing(s, middle + dx, 0.55 + dy, size, balloon, 1.4 + size * 0.6);
    }
    s.text(title, 0.75, 4.35, 8.5, 1.3,
        size: SlideArt.fit(title, 76, 18), color: _white, title: true);
    _pill(s, AppStrings.birthdaysCount(count), middle - 1.8, 5.85);
    return s;
  }

  static PptxSlide _names(String title, String under, List<BirthdayRow> rows,
      String color, int seed) {
    final s = PptxSlide('FFF6FA');
    _floating(s, seed, 6);
    _bunting(s);
    _bobbing(s, 0.35, 0.75, 0.75, _pink, 2);
    _bobbing(s, 1.15, 0.95, 0.65, _sky, 2.6);
    _bobbing(s, PptxSlide.width - 1.8, 0.95, 0.65, _yellow, 2.4);
    _bobbing(s, PptxSlide.width - 1.1, 0.75, 0.75, _green, 2.1);
    s
      ..text(title, 2.1, 0.68, 5.8, 0.85,
          size: SlideArt.fit(title, 54, 15), color: _ink, title: true)
      ..text(under, 2.1, 1.5, 5.8, 0.5,
          size: SlideArt.fit(under, 26, 32), color: color);
    final cards = SlideArt.cards(rows.length);
    for (final (i, r) in rows.indexed) {
      final (x, y, w, h) = cards[i];
      final balloon = h * 0.7;
      final tint = _balloons[(i + seed) % _balloons.length];
      s.comeIn(x, y, w, h, rise: true, () {
        s.shape('roundRect', x, y, w, h,
            color: _white,
            line: tint,
            lineWidth: 3,
            adjust: const {'adj': 35000});
        _balloon(s, x + w - balloon - 0.25, y + h * 0.06, balloon, tint,
            string: false);
        s
          ..text('${r.birthDate.day}', x + w - balloon - 0.25, y + h * 0.06,
              balloon, balloon * 1.15,
              size: balloon * 34, color: _ink)
          ..text(r.name, x + 0.25, y, w - balloon - 0.65, h,
              size: SlideArt.nameSize(r.name, rows.length), color: _ink);
      });
    }
    return s;
  }

  static PptxSlide _wish() {
    final s = PptxSlide(_violet);
    SlideArt.rays(s, PptxSlide.width / 2, 2.6, _pink);
    _party(s, 99);
    _bunting(s);
    _cake(s, PptxSlide.width / 2 - 1.5, 1.05, 3);
    return s
      ..text(AppStrings.birthdaySlidesWish, 0.75, 4.4, 8.5, 1.4,
          size: 76, color: _yellow, title: true)
      ..text(AppStrings.birthdaySlidesWishLine, 0.75, 5.85, 8.5, 0.8,
          size: 38, color: _white);
  }

  static void _pill(PptxSlide s, String words, double x, double y) => s
    ..shape('roundRect', x, y, 3.6, 0.76,
        color: _yellow, adjust: const {'adj': 50000})
    ..text(words, x, y, 3.6, 0.76, size: 28, color: _ink);

  /// Confetti lying around and falling, with balloons going up.
  static void _party(PptxSlide s, int seed) {
    SlideArt.confetti(s, seed, const [_yellow, _sky, _green, _white]);
    _floating(s, seed, 5);
    final random = Random(seed);
    const pieces = 16;
    for (var i = 0; i < pieces; i++) {
      final x = (i + random.nextDouble()) * PptxSlide.width / pieces;
      final size = 0.14 + random.nextDouble() * 0.14;
      s.drift(x, -0.5, size, size, () {
        s.shape(i.isEven ? 'rect' : 'ellipse', x, -0.5, size,
            size * (i.isEven ? 0.6 : 1),
            color: _balloons[random.nextInt(5)],
            turn: random.nextInt(360).toDouble());
      },
          by: 1.15,
          seconds: 5 + random.nextDouble() * 4,
          delay: random.nextDouble() * 5);
    }
  }

  /// Balloons waiting under the slide that keep floating up through it.
  static void _floating(PptxSlide s, int seed, int count) {
    final random = Random(seed + 500);
    for (var i = 0; i < count; i++) {
      final size = 0.6 + random.nextDouble() * 0.45;
      final x = (i + 0.2 + random.nextDouble() * 0.5) * PptxSlide.width / count;
      s.drift(x, 7.7, size, size * 2,
          () => _balloon(s, x, 7.7, size, _balloons[(i + seed) % 5]),
          by: -1.4, seconds: 9 + random.nextDouble() * 5, delay: i * 1.3);
    }
  }

  static void _bobbing(PptxSlide s, double x, double y, double size,
          String color, double seconds) =>
      s.drift(x, y, size, size * 2, () => _balloon(s, x, y, size, color),
          by: -0.025, seconds: seconds, back: true);

  /// [size] wide; with its string it is twice as tall.
  static void _balloon(
      PptxSlide s, double x, double y, double size, String color,
      {bool string = true}) {
    if (string) {
      s.path('M50 0 C0 30 100 65 50 100', x + size * 0.4, y + size * 1.22,
          size * 0.2, size * 0.75,
          line: 'B9A9D6', lineWidth: 1.5);
    }
    s
      ..shape(
          'triangle', x + size * 0.42, y + size * 1.1, size * 0.16, size * 0.14,
          color: color)
      ..shape('ellipse', x, y, size, size * 1.15, color: color)
      ..path('M100 0 C40 10 0 50 0 100 C0 60 40 30 100 0 Z', x + size * 0.14,
          y + size * 0.14, size * 0.26, size * 0.32,
          color: _white, opacity: 70);
  }

  /// Little flags on a string along the top.
  static void _bunting(PptxSlide s) {
    const swings = 3;
    const flags = 6;
    const w = PptxSlide.width / swings;
    const drop = 0.34;
    for (var i = 0; i < swings; i++) {
      s.path('M0 0 C25 100 75 100 100 0', i * w, 0, w, drop,
          line: 'B9A9D6', lineWidth: 2);
      for (var j = 0; j < flags; j++) {
        final t = (j + 0.5) / flags;
        final x =
            0.75 * (1 - t) * (1 - t) * t + 2.25 * (1 - t) * t * t + t * t * t;
        s.path('M0 0 L100 0 L50 100 Z', (i + x) * w - 0.2,
            3 * t * (1 - t) * drop, 0.4, 0.4,
            color: _balloons[(i * flags + j) % _balloons.length]);
      }
    }
  }

  /// Two layers with icing, and three candles alight.
  static void _cake(PptxSlide s, double x, double y, double size) {
    double at(double part) => part * size / 100;
    const icing = 'M0 0 L100 0 L100 45 C100 80 87 80 87 45 C87 25 75 25 75 55 '
        'C75 100 60 100 60 55 C60 30 48 30 48 50 C48 85 34 85 34 50 '
        'C34 25 22 25 22 60 C22 100 8 100 8 60 C8 40 0 45 0 30 Z';
    for (final (i, color) in const [_sky, _green, _orange].indexed) {
      final left = x + at(31 + i * 16);
      s
        ..shape('roundRect', left, y + at(16), at(6), at(22),
            color: color, adjust: const {'adj': 30000})
        ..flicker(left - at(1), y + at(1), at(8), at(14),
            seconds: 0.35 + i * 0.1, () {
          const flame = 'M50 0 C90 40 100 60 100 72 C100 100 0 100 0 72 '
              'C0 60 10 40 50 0 Z';
          s
            ..path(flame, left - at(1), y + at(1), at(8), at(14),
                color: _orange)
            ..path(flame, left + at(1), y + at(6), at(4), at(8.5),
                color: _yellow);
        });
    }
    s
      ..shape('ellipse', x, y + at(89), at(100), at(10), color: 'D9C9F2')
      ..shape('roundRect', x + at(8), y + at(62), at(84), at(33),
          color: _pink, adjust: const {'adj': 12000})
      ..path(icing, x + at(8), y + at(62), at(84), at(16), color: _white)
      ..shape('roundRect', x + at(22), y + at(36), at(56), at(28),
          color: _yellow, adjust: const {'adj': 14000})
      ..path(icing, x + at(22), y + at(36), at(56), at(14), color: _white);
    for (var i = 0; i < 5; i++) {
      s.shape('ellipse', x + at(16 + i * 15.5), y + at(82), at(6), at(6),
          color: _balloons[(i + 1) % 5 == 0 ? 1 : (i + 1) % 5]);
    }
  }
}
