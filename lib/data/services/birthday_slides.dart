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
const _deepPink = 'D93A6E';
const _balloons = [_pink, _yellow, _sky, _green, _orange];

/// The birthdays PowerPoint: an opening with a cake, each month with its
/// classes called one by one, a slide for every name with its day, then a wish.
/// Everything moves by itself; a click goes on to the next name.
class BirthdaySlides {
  const BirthdaySlides._();

  /// Each month's own background, dark enough for white words.
  static const _months = [_deepPink, '1B82C4', '7B4BD0', 'D4602A'];

  /// The names' backgrounds, in turn.
  static const _backs = [
    _deepPink,
    '1878B8',
    '7A3FB0',
    '0B7F6D',
    'CC4A12',
    _violet,
  ];

  /// How one slide gives way to the next: PowerPoint's newer effect, and what
  /// older versions show.
  static const _changes = [
    ('honeycomb', 'wheel spokes="4"'),
    ('prism', 'push dir="u"'),
    ('glitter dir="l" pattern="hexagon"', 'dissolve'),
    ('ferris dir="l"', 'cover dir="l"'),
    ('ripple', 'circle'),
    ('gallery dir="l"', 'push dir="r"'),
    ('switch dir="r"', 'split orient="vert" dir="out"'),
    ('doors dir="vert"', 'split orient="vert" dir="out"'),
    ('shred pattern="strip" dir="in"', 'randomBar dir="vert"'),
    ('window dir="vert"', 'zoom'),
    ('vortex dir="r"', 'circle'),
    ('flip dir="l"', 'push dir="l"'),
  ];

  /// How the names come in, in turn.
  static const _entrances = [
    PptxEntrance.drop,
    PptxEntrance.spin,
    PptxEntrance.fromRight,
    PptxEntrance.pop,
    PptxEntrance.fromLeft,
  ];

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
    var called = 0;
    var named = 0;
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
        final className = _spoken(name);
        final monthTitle = _monthTitle(month);
        if (className.isNotEmpty) {
          slides.add(_call(className, monthTitle, called++));
        }
        for (final r in group) {
          slides.add(_name(
              r,
              className.isEmpty ? monthTitle : '$className - $monthTitle',
              named++));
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

  /// «3 ولاد» is read out as «3 أولاد».
  static String _spoken(String className) =>
      className.replaceAll(RegExp(r'(?<!\S)ولاد(?!\S)'), AppStrings.boys);

  static String _monthTitle(int month) =>
      AppStrings.birthdaySlidesMonth(AppDateUtils.monthName(month));

  static PptxSlide _opening(String title, String who, int count) {
    const middle = PptxSlide.width / 2;
    final s = PptxSlide(_violet)..change = _changes[10];
    SlideArt.rays(s, middle, 2.4, _pink);
    _party(s, 1);
    _bunting(s);
    s.shape('ellipse', middle - 1.7, 0.8, 3.4, 3.4, color: 'FFE3EE');
    _cake(s, middle - 1.25, 1.15, 2.5);
    _titleMoves(
        s,
        s.text(title, 0.75, 4.25, 8.5, 1.2,
            size: SlideArt.fit(title, 72, 18), color: _white, title: true),
        PptxEntrance.drop);
    s.text(who, 0.75, 5.45, 8.5, 0.7,
        size: SlideArt.fit(who, 34, 30), color: _yellow);
    _pill(s, AppStrings.birthdaysCount(count), middle - 1.8, 6.3);
    return s;
  }

  static PptxSlide _month(String title, int count, String color, int seed) {
    const middle = PptxSlide.width / 2;
    final s = PptxSlide(color)..change = _changes[seed.isEven ? 2 : 10];
    SlideArt.rays(s, middle, 2.6, _white);
    _party(s, 20 + seed);
    for (final (dx, dy, size, balloon) in const [
      (-2.45, 0.5, 1.6, _green),
      (0.85, 0.5, 1.6, 'FFC2D6'),
      (-1.0, 0.0, 2.0, _yellow),
    ]) {
      _bobbing(s, middle + dx, 0.55 + dy, size, balloon, 1.4 + size * 0.6);
    }
    _titleMoves(
        s,
        s.text(title, 0.75, 4.35, 8.5, 1.3,
            size: SlideArt.fit(title, 64, 18), color: _white, title: true),
        PptxEntrance.spin);
    _pill(s, AppStrings.birthdaysCount(count), middle - 1.8, 5.85);
    return s;
  }

  /// Calls the class whose names come next.
  static PptxSlide _call(String className, String month, int turn) {
    final s = PptxSlide('FFC928')..change = _changes[(7 + turn * 5) % 12];
    SlideArt.rays(s, PptxSlide.width / 2, 2.6, _white, opacity: 38);
    _party(s, 40 + turn);
    _bunting(s);
    final left = _risen(s, 1.37, 1.04, 1.31, _sky, delay: 0);
    final right = _risen(s, 7.33, 1.04, 1.31, _green, delay: 0.2);
    final horn = s.piece(3.77, 1.04, 1.91, 1.7, () {
      s
        ..shape('roundRect', 4.19, 2.08, 0.33, 0.66, color: _violet, turn: -12)
        ..path('M0 32 L100 0 L100 100 L0 68 Z', 4.1, 1.04, 1.42, 1.42,
            color: _deepPink)
        ..shape('roundRect', 3.77, 1.45, 0.46, 0.59, color: _violet)
        ..shape('ellipse', 5.41, 1, 0.22, 1.51,
            color: _white, line: _deepPink, lineWidth: 3);
    });
    s
      ..enter(horn, PptxEntrance.pop, delay: 0.3, seconds: 0.8)
      ..rock(left, -6, delay: 1.3, seconds: 1.3)
      ..rock(right, 6, delay: 1.4, seconds: 1.5)
      ..rock(horn, -8, delay: 1.2, seconds: 0.35);
    for (final (i, (x, y, h)) in const [
      (5.8, 1.48, 0.55),
      (6.01, 1.28, 0.93),
      (6.23, 1.09, 1.31),
    ].indexed) {
      final sound = s.piece(
          x,
          y,
          0.17,
          h,
          () => s.path('M0 0 C100 25 100 75 0 100', x, y, 0.17, h,
              line: _violet, lineWidth: 4.5));
      s
        ..enter(sound, PptxEntrance.pop, delay: 0.9 + i * 0.18, seconds: 0.5)
        ..swell(sound, 125, delay: 1.7 + i * 0.15, seconds: 0.45);
    }
    final call = s.piece(
        0.98,
        2.97,
        8.03,
        0.82,
        () => s.text(AppStrings.birthdaySlidesCall, 0.98, 2.97, 8.03, 0.82,
            size: 40, color: _ink));
    final name = s.pill(className, 1.48, 3.96, 7.05, 1.91,
        size: SlideArt.fitWidth(className, 96, 5.9),
        color: _white,
        fill: _deepPink,
        shadow: true);
    final under = s.piece(
        2.08,
        6.1,
        5.84,
        0.66,
        () => s.text(month, 2.08, 6.1, 5.84, 0.66,
            size: SlideArt.fitWidth(month, 32, 5.6), color: _ink));
    return s
      ..enter(call, PptxEntrance.drop, delay: 0.7, seconds: 0.9)
      ..enter(
          name,
          const [
            PptxEntrance.spin,
            PptxEntrance.pop,
            PptxEntrance.fromRight,
          ][turn % 3],
          delay: 1.4,
          seconds: 1.1)
      ..enter(under, PptxEntrance.rise, delay: 2.3, seconds: 0.8)
      ..swell(name, 106, delay: 2.7, seconds: 0.7)
      ..bob(under, delay: 3.2, seconds: 0.9);
  }

  /// One name with its day, under one of four drawings.
  static PptxSlide _name(BirthdayRow r, String under, int turn) {
    final back = _backs[turn % _backs.length];
    final s = PptxSlide(back)..change = _changes[turn % _changes.length];
    SlideArt.rays(s, PptxSlide.width / 2, 2.6, _white, opacity: 14);
    _party(s, 100 + turn);
    _bunting(s);
    final day = '${r.birthDate.day}';
    final month = AppDateUtils.monthName(r.birthDate.month);
    switch (turn % 4) {
      case 0:
        _threeBalloons(s, day, month);
      case 1:
        _cakeAndBalloon(s, day, month);
      case 2:
        _giftAndBalloon(s, day, month, back == _backs[2] ? _pink : _sky);
      default:
        _starAndHats(s, day, month, back == _backs[1] ? _orange : _sky);
    }

    final tag = s.piece(2.97, 0.77, 4.05, 0.51, () {
      s
        ..shape('roundRect', 2.97, 0.77, 4.05, 0.51,
            color: _white, adjust: const {'adj': 50000})
        ..text(under, 2.97, 0.77, 4.05, 0.51,
            size: SlideArt.fitWidth(under, 20, 3.7), color: _ink);
    });
    final size = SlideArt.fitWidth(r.name, 72, 5.25);
    final width =
        (SlideArt.widthOf(r.name, size) * 1.35 + 2.05).clamp(6.0, 9.08);
    final name = s.pill(
        r.name, (PptxSlide.width - width) / 2, 4.48, width, 1.53,
        size: size, color: _ink, fill: _yellow);
    final wish = s.piece(
        2.62,
        6.63,
        4.75,
        0.5,
        () => s.text(AppStrings.birthdaySlidesWishTo(girl: r.girl), 2.62, 6.63,
            4.75, 0.5,
            size: 28, color: _white, shadow: true));
    s
      ..enter(tag, PptxEntrance.drop, delay: 0, seconds: 0.7)
      ..enter(name, _entrances[turn % _entrances.length],
          delay: 1, seconds: 1.1)
      ..enter(wish, PptxEntrance.pop, delay: 2, seconds: 0.7)
      ..swell(name, 106, delay: 2.3, seconds: 0.75);
    if (turn.isEven) {
      s.bob(name, delay: 2.3, seconds: 0.95);
    } else {
      s.rock(name, -3, delay: 2.3, seconds: 1.1);
    }
    return s..swell(wish, 107, delay: 2.9, seconds: 0.6);
  }

  static void _threeBalloons(PptxSlide s, String day, String month) {
    final left = _risen(s, 2.57, 1.91, 1.26, _green, delay: 0);
    final right = _risen(s, 6.17, 1.91, 1.26, _sky, delay: 0.2);
    final date = _risen(s, 3.96, 1.44, 2.08, _yellow,
        delay: 0.35, seconds: 1.2, day: day, month: month);
    s
      ..rock(left, -6, delay: 1.4, seconds: 1.3)
      ..rock(right, 6, delay: 1.4, seconds: 1.6)
      ..bob(date, delay: 1.7, seconds: 1.5);
  }

  static void _cakeAndBalloon(PptxSlide s, String day, String month) {
    final cake = s.piece(
        4.87, 1.42, 2.68, 2.63, () => _cake(s, 4.87, 1.4, 2.68, lit: 1));
    s.enter(cake, PptxEntrance.drop, delay: 0, seconds: 1);
    final date = _risen(s, 2.46, 1.49, 1.91, _yellow,
        delay: 0.5, day: day, month: month);
    s.rock(date, -5, delay: 1.7, seconds: 1.4);
  }

  static void _giftAndBalloon(
      PptxSlide s, String day, String month, String color) {
    final box = s.piece(5.03, 2.57, 2.35, 1.46, () {
      s
        ..shape('roundRect', 5.17, 2.57, 2.07, 1.46,
            color: color, adjust: const {'adj': 6000})
        ..shape('rect', 6.02, 2.57, 0.38, 1.46, color: _yellow);
    });
    final lid = s.piece(5.03, 1.59, 2.35, 1.06, () {
      s
        ..shape('ellipse', 5.36, 1.63, 0.85, 0.56,
            line: _yellow, lineWidth: 6, turn: 25)
        ..shape('ellipse', 6.21, 1.63, 0.85, 0.56,
            line: _yellow, lineWidth: 6, turn: -25)
        ..shape('roundRect', 5.03, 2.17, 2.35, 0.47,
            color: color, line: _white, lineWidth: 1.5)
        ..shape('rect', 6.02, 2.17, 0.38, 0.47, color: _yellow)
        ..shape('ellipse', 6.04, 1.91, 0.33, 0.31, color: _yellow);
    });
    s
      ..enter(box, PptxEntrance.pop, delay: 0, seconds: 0.8)
      ..enter(lid, PptxEntrance.drop, delay: 0.45, seconds: 0.9);
    final date =
        _risen(s, 2.57, 1.49, 1.91, 'FFC2D9', delay: 1, day: day, month: month);
    s
      ..bob(lid, delay: 1.9, seconds: 0.45)
      ..rock(date, -5, delay: 2.2, seconds: 1.4);
  }

  static void _starAndHats(
      PptxSlide s, String day, String month, String color) {
    final star = s.single('star16', 3.69, 1.42, 2.62, 2.62,
        color: _yellow, adjust: const {'adj': 41000});
    final date = s.piece(4.07, 1.8, 1.86, 1.86, () {
      s.shape('ellipse', 4.07, 1.8, 1.86, 1.86, color: _white);
      _date(s, day, month, 4.07, 1.8, 1.86, 1.86, 61);
    });
    final left = _hat(s, 2.35, _pink, _yellow, -14);
    final right = _hat(s, 6.56, color, _white, 14);
    s
      ..enter(star, PptxEntrance.pop, delay: 0, seconds: 0.8)
      ..turnRound(star, delay: 0.8, seconds: 9)
      ..enter(date, PptxEntrance.pop, delay: 0.35, seconds: 0.8)
      ..swell(date, 107, delay: 1.3, seconds: 0.8)
      ..enter(left, PptxEntrance.fromLeft, delay: 0.5, seconds: 0.9)
      ..enter(right, PptxEntrance.fromRight, delay: 0.5, seconds: 0.9)
      ..rock(left, -10, delay: 1.5, seconds: 0.6)
      ..rock(right, 10, delay: 1.5, seconds: 0.6);
  }

  static int _hat(
          PptxSlide s, double x, String color, String dots, double turn) =>
      s.piece(x, 2.02, 1.09, 1.64, turn: turn, () {
        s.shape('triangle', x, 2.19, 1.09, 1.48, color: color);
        for (final (dx, y) in const [
          (0.49, 2.52),
          (0.33, 2.95),
          (0.64, 2.9),
          (0.46, 3.28),
          (0.79, 3.34),
          (0.18, 3.39),
        ]) {
          s.shape('ellipse', x + dx, y, 0.13, 0.13, color: dots);
        }
        s.shape('star8', x + 0.39, 2.02, 0.31, 0.31, color: _white);
      });

  /// A balloon that comes up from under the slide, with the [day] on it when
  /// given.
  static int _risen(PptxSlide s, double x, double y, double size, String color,
      {required double delay,
      double seconds = 1.1,
      String? day,
      String? month}) {
    final id = s.piece(x, y, size, size * 1.36, () {
      s.path('M50 0 C0 30 100 65 50 100', x + size * 0.44, y + size * 1.22,
          size * 0.12, size * 0.14,
          line: _white, lineWidth: 1.5);
      _balloon(s, x, y, size, color, string: false);
      if (day != null && month != null) {
        _date(s, day, month, x, y + size * 0.05, size, size * 1.03, size * 32);
      }
    });
    s.enter(id, PptxEntrance.rise, delay: delay, seconds: seconds);
    return id;
  }

  static void _date(PptxSlide s, String day, String month, double x, double y,
          double w, double h, double size) =>
      s.lines([(day, size), (month, size * 0.363)], x, y, w, h, color: _ink);

  static PptxSlide _wish() {
    final s = PptxSlide(_violet)..change = _changes[2];
    SlideArt.rays(s, PptxSlide.width / 2, 2.6, _pink);
    _party(s, 99);
    _bunting(s);
    _cake(s, PptxSlide.width / 2 - 1.6, 1.15, 3.2);
    _titleMoves(
        s,
        s.text(AppStrings.birthdaySlidesWish, 0.75, 4.8, 8.5, 1.4,
            size: 64, color: _yellow, title: true),
        PptxEntrance.drop);
    return s;
  }

  static void _titleMoves(PptxSlide s, int title, PptxEntrance how) => s
    ..enter(title, how, delay: 0.5, seconds: 1.2)
    ..swell(title, 107, delay: 1.9, seconds: 0.8);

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

  /// Two layers with icing, and three candles that flicker after [lit] seconds.
  static void _cake(PptxSlide s, double x, double y, double size,
      {double lit = 0}) {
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
            seconds: 0.35 + i * (lit == 0 ? 0.1 : 0.06),
            delay: lit == 0 ? 0 : lit + i * 0.13, () {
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
