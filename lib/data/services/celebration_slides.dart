import 'dart:math';

import '../../core/l10n/app_strings.dart';
import '../models/competition.dart';
import 'competition_board.dart';
import 'pptx_file.dart';

const _navy = '17356F';
const _blue = '2F6FD6';
const _yellow = 'FFC93C';
const _gold = 'E89A0C';
const _coral = 'F0654F';
const _sky = '8CC4FF';
const _white = 'FFFFFF';

/// A level's own colours: its cover and medal, the dark parts, the tint behind
/// the names, and the words on the cover and under the class.
typedef _Look = ({
  String main,
  String dark,
  String tint,
  String onMain,
  String words
});

/// The PowerPoint that celebrates a competition: an opening, then each level
/// from the top with its children class by class, then a closing.
class CelebrationSlides {
  const CelebrationSlides._();

  static const _perSlide = 8;

  static _Look _look(CompetitionLevel level) => switch (level) {
        CompetitionLevel.first => (
            main: _yellow,
            dark: _gold,
            tint: 'FFF4D1',
            onMain: _navy,
            words: '9A5B00'
          ),
        CompetitionLevel.second => (
            main: _blue,
            dark: _navy,
            tint: 'E3EEFF',
            onMain: _white,
            words: _blue
          ),
        _ => (
            main: _coral,
            dark: 'B93A2B',
            tint: 'FFE7E2',
            onMain: _white,
            words: 'B93A2B'
          ),
      };

  /// Null while nobody has earned a level. Without [stageId] it is the whole
  /// competition so far.
  static List<int>? build(
    CompetitionBoard board, {
    required String competition,
    required String year,
    String? stageId,
  }) {
    final slides = <PptxSlide>[];
    for (final level in CompetitionLevel.values) {
      if (level == CompetitionLevel.none) continue;
      final classes = <String, List<BoardChild>>{};
      for (final c in board.children) {
        if (board.scoreOf(c.id, stageId: stageId).level != level) continue;
        (classes[c.classId] ??= []).add(c);
      }
      if (classes.isEmpty) continue;
      slides.add(_cover(
          level, classes.values.fold(0, (total, c) => total + c.length)));
      for (final children in classes.values) {
        for (final some in _split(children)) {
          slides.add(_names(level, some.first.className,
              [for (final c in some) c.name], slides.length));
        }
      }
    }
    if (slides.isEmpty) return null;
    final stage = board.stages.where((s) => s.id == stageId).firstOrNull;
    final title = AppStrings.celebrationTitle(competition);
    return PptxFile.pack(
      [
        _opening(
            title, '${stage?.name ?? AppStrings.competitionWhole} • $year'),
        ...slides,
        _closing(),
      ],
      title: title,
      colors: const {
        'dk1': '1B2437',
        'lt1': _white,
        'dk2': _navy,
        'lt2': 'E3EEFF',
        'accent1': _blue,
        'accent2': _yellow,
        'accent3': _gold,
        'accent4': _coral,
        'accent5': _sky,
        'accent6': _navy,
        'hlink': _blue,
        'folHlink': _navy,
      },
    );
  }

  /// Evenly, so no slide is left with one name after a full one.
  static List<List<BoardChild>> _split(List<BoardChild> children) {
    final slides = (children.length / _perSlide).ceil();
    final each = children.length ~/ slides;
    final extra = children.length % slides;
    var from = 0;
    return [
      for (var i = 0; i < slides; i++)
        children.sublist(from, from += each + (i < extra ? 1 : 0)),
    ];
  }

  static PptxSlide _opening(String title, String what) {
    final s = PptxSlide(_navy);
    _rays(s, 2.95, 3.75, _blue);
    _confetti(s, 1, const [_yellow, _coral, _sky, _white]);
    s.shape('ellipse', 0.85, 1.65, 4.2, 4.2, color: _blue);
    _trophy(s, 1.45, 2.05, 3);
    s
      ..shape('roundRect', 7.2, 1.45, 4.1, 0.62,
          color: _yellow, adjust: const {'adj': 50000})
      ..text(AppStrings.appTitle, 7.2, 1.45, 4.1, 0.62, size: 22, color: _navy)
      ..text(title, 5.6, 2.3, 7.3, 2.1,
          size: _fit(title, 76, 14), color: _white, title: true)
      ..text(what, 5.6, 4.55, 7.3, 0.7,
          size: _fit(what, 32, 34), color: _yellow);
    for (var i = 0; i < 3; i++) {
      s.shape('star5', 8.2 + i * 0.75, 5.5, 0.55, 0.55, color: _yellow);
    }
    return s;
  }

  static PptxSlide _cover(CompetitionLevel level, int count) {
    const middle = PptxSlide.width / 2;
    final look = _look(level);
    final s = PptxSlide(look.main);
    _rays(s, middle, 2.7, _white);
    _confetti(s, 2 + level.index, [_white, look.dark, _navy, _sky]);
    _medal(s, middle - 1.5, 0.75, 3, look, '${level.index + 1}');
    s
      ..text(AppStrings.competitionLevelOf(level.label), 1.5, 4.65, 10.333, 1.2,
          size: 88, color: look.onMain, title: true)
      ..shape('roundRect', middle - 1.6, 6, 3.2, 0.72,
          color: _white, adjust: const {'adj': 50000})
      ..text(AppStrings.championsCount(count), middle - 1.6, 6, 3.2, 0.72,
          size: 32, color: _navy);
    return s;
  }

  static PptxSlide _names(
      CompetitionLevel level, String className, List<String> names, int seed) {
    final look = _look(level);
    final s = PptxSlide(_white)
      ..shape('ellipse', -1.6, -1.9, 4.6, 4.6, color: look.tint)
      ..shape('ellipse', 11, 5.2, 4.2, 4.2, color: look.tint);
    _confetti(s, 10 + seed, [look.main, look.dark, _sky, _coral], few: true);
    _medal(s, 0.55, 0.4, 1.25, look, '${level.index + 1}');
    s
      ..text(className, 2.2, 0.4, 8.933, 0.9,
          size: _fit(className, 60, 22), color: _navy, title: true)
      ..text(AppStrings.competitionLevelOf(level.label), 2.2, 1.3, 8.933, 0.5,
          size: 28, color: look.words);

    const gap = 0.28;
    const room = 4.8;
    final columns = names.length <= 3 ? 1 : 2;
    final rows = (names.length / columns).ceil();
    final w = columns == 1 ? 8.6 : 5.75;
    final h = min(columns == 1 ? 1.4 : 1.15, (room - gap * (rows - 1)) / rows);
    final left = (PptxSlide.width - columns * w - (columns - 1) * gap) / 2;
    final top = 2.1 + (room - rows * h - (rows - 1) * gap) / 2;
    for (final (i, name) in names.indexed) {
      // From the right, and a last one alone sits in the middle.
      final alone = columns == 2 && i == names.length - 1 && i.isEven;
      final x = alone
          ? (PptxSlide.width - w) / 2
          : left + (columns - 1 - i % columns) * (w + gap);
      final y = top + (i ~/ columns) * (h + gap);
      final badge = h * 0.62;
      final star = badge * 0.64;
      final badgeLeft = x + w - badge - 0.22;
      s
        ..shape('roundRect', x, y, w, h,
            color: look.tint,
            line: look.main,
            lineWidth: 2.25,
            adjust: const {'adj': 28000})
        ..shape('ellipse', badgeLeft, y + (h - badge) / 2, badge, badge,
            color: look.main)
        ..shape('star5', badgeLeft + (badge - star) / 2, y + (h - star) / 2,
            star, star,
            color: _white)
        ..text(name, x + 0.25, y, w - badge - 0.65, h,
            size: columns == 1 ? _fit(name, 46, 24) : _fit(name, 36, 20),
            color: _navy);
    }
    return s;
  }

  static PptxSlide _closing() {
    final s = PptxSlide(_navy);
    _rays(s, PptxSlide.width / 2, 2.4, _blue);
    _confetti(s, 99, const [_yellow, _coral, _sky, _white]);
    _trophy(s, PptxSlide.width / 2 - 1.3, 0.9, 2.6);
    return s
      ..text(AppStrings.celebrationEnd, 1.5, 4.25, 10.333, 1.4,
          size: 100, color: _yellow, title: true)
      ..text(AppStrings.celebrationEndLine, 1.5, 5.75, 10.333, 0.8,
          size: 40, color: _white);
  }

  /// Smaller letters for words longer than [room] letters.
  static double _fit(String words, double size, int room) =>
      words.length <= room
          ? size
          : max(size * 0.5, size * room / words.length).floorToDouble();

  /// Light coming out of one point, to the slide's edges.
  static void _rays(PptxSlide s, double x, double y, String color) {
    const rays = 12;
    int part(double v, double of) => (v / of * 100).round().clamp(0, 100);
    for (var i = 0; i < rays; i++) {
      final points = [(x, y)];
      for (var step = 0; step <= 4; step++) {
        points.add(_edge(x, y, 2 * pi * (i + step / 8) / rays));
      }
      s.path(
        '${[
          for (final (j, (px, py)) in points.indexed)
            '${j == 0 ? 'M' : 'L'}${part(px, PptxSlide.width)} '
                '${part(py, PptxSlide.height)}',
        ].join(' ')} Z',
        0,
        0,
        PptxSlide.width,
        PptxSlide.height,
        color: color,
        opacity: 22,
      );
    }
  }

  /// Where a line from a point meets the slide's edge.
  static (double, double) _edge(double x, double y, double angle) {
    final dx = cos(angle), dy = sin(angle);
    final toSide = dx.abs() < 1e-9
        ? double.infinity
        : ((dx > 0 ? PptxSlide.width : 0) - x) / dx;
    final toEnd = dy.abs() < 1e-9
        ? double.infinity
        : ((dy > 0 ? PptxSlide.height : 0) - y) / dy;
    final reach = min(toSide, toEnd);
    return (x + dx * reach, y + dy * reach);
  }

  /// Around the edges only, never behind the words.
  static void _confetti(PptxSlide s, int seed, List<String> colors,
      {bool few = false}) {
    const shapes = ['ellipse', 'rect', 'star5', 'triangle'];
    final random = Random(seed);
    final count = few ? 14 : 44;
    for (var i = 0; i < count; i++) {
      final size = 0.12 + random.nextDouble() * (few ? 0.1 : 0.2);
      final along = (i + random.nextDouble()) / count;
      final depth = 0.08 + random.nextDouble() * (few ? 0.1 : 0.5);
      // Along the top, the bottom and both sides in turn.
      final (x, y) = switch (i % 4) {
        0 => (along * 13, depth),
        1 => (along * 13, 7.4 - depth - size),
        2 => (depth, along * 7),
        _ => (13.2 - depth - size, along * 7),
      };
      final shape = shapes[random.nextInt(shapes.length)];
      s.shape(shape, x, y, size, shape == 'rect' ? size * 0.55 : size,
          color: colors[random.nextInt(colors.length)],
          turn: random.nextInt(360).toDouble());
    }
  }

  static void _trophy(PptxSlide s, double x, double y, double size) {
    double at(double part) => part * size / 100;
    s
      // Handles, bowl and its shine.
      ..path('M100 5 C0 0 0 85 100 95', x + at(2), y + at(14), at(24), at(34),
          line: _gold, lineWidth: 11)
      ..path('M0 5 C100 0 100 85 0 95', x + at(74), y + at(14), at(24), at(34),
          line: _gold, lineWidth: 11)
      ..path('M0 0 L100 0 C100 60 80 100 50 100 C20 100 0 60 0 0 Z', x + at(20),
          y + at(8), at(60), at(58),
          color: _yellow)
      ..path('M0 0 L60 0 C55 45 75 80 100 100 C35 90 0 55 0 0 Z', x + at(25),
          y + at(12), at(14), at(44),
          color: 'FFE38F')
      ..shape('roundRect', x + at(16), y + at(4), at(68), at(9),
          color: _gold, adjust: const {'adj': 50000})
      ..shape('star5', x + at(37), y + at(20), at(26), at(26), color: _white)
      // Stem and base.
      ..path('M30 0 L70 0 L85 100 L15 100 Z', x + at(38), y + at(64), at(24),
          at(16),
          color: _gold)
      ..shape('roundRect', x + at(28), y + at(79), at(44), at(8),
          color: _yellow, adjust: const {'adj': 40000})
      ..shape('roundRect', x + at(22), y + at(86), at(56), at(13),
          color: _coral, adjust: const {'adj': 25000});
  }

  static void _medal(
      PptxSlide s, double x, double y, double size, _Look look, String number) {
    const ribbon = 'M0 0 L100 0 L100 100 L50 72 L0 100 Z';
    double at(double part) => part * size / 100;
    s
      ..path(ribbon, x + at(20), y + at(62), at(26), at(50), color: _navy)
      ..path(ribbon, x + at(54), y + at(62), at(26), at(50), color: _navy)
      ..shape('star24', x, y, at(100), at(100),
          color: look.dark, adjust: const {'adj': 43000})
      ..shape('ellipse', x + at(12), y + at(12), at(76), at(76), color: _white)
      ..shape('ellipse', x + at(17), y + at(17), at(66), at(66),
          color: look.main)
      ..text(number, x + at(17), y + at(17), at(66), at(66),
          size: size * 31, color: look.onMain);
  }
}
