import 'dart:math';

import 'pptx_file.dart';

/// Drawing shared by the PowerPoint files the app makes.
class SlideArt {
  const SlideArt._();

  static const _perSlide = 5;

  /// What fits on one slide each, evenly, so none is left with one name after
  /// a full one.
  static List<List<T>> split<T>(List<T> names) {
    final slides = (names.length / _perSlide).ceil();
    final each = names.length ~/ slides;
    final extra = names.length % slides;
    var from = 0;
    return [
      for (var i = 0; i < slides; i++)
        names.sublist(from, from += each + (i < extra ? 1 : 0)),
    ];
  }

  /// Places for up to five name cards, one under another below the title.
  static List<(double x, double y, double w, double h)> cards(int count) {
    const gap = 0.22;
    const room = 4.8;
    const w = 8.2;
    final h = min(1.3, (room - gap * (count - 1)) / count);
    final top = 2.15 + (room - count * h - (count - 1) * gap) / 2;
    return [
      for (var i = 0; i < count; i++)
        ((PptxSlide.width - w) / 2, top + i * (h + gap), w, h),
    ];
  }

  /// The letters' size on one of [count] cards.
  static double nameSize(String name, int count) =>
      fit(name, count <= 3 ? 44 : 36, count <= 3 ? 23 : 28);

  /// Smaller letters for words longer than [room] letters.
  static double fit(String words, double size, int room) => words.length <= room
      ? size
      : max(size * 0.5, size * room / words.length).floorToDouble();

  /// Arial Bold's letters in the middle of a word and at its end, against the
  /// letters' size. A phone has no Arial to measure with.
  static const _inside = {
    ' ': .22, '/': .26, 'أ': .27, 'إ': .25, 'آ': .27, 'ا': .24, 'ؤ': .43, //
    'ئ': .25, 'ب': .29, 'ت': .28, 'ث': .27, 'ج': .54, 'ح': .54, 'خ': .55,
    'د': .37, 'ذ': .37, 'ر': .42, 'ز': .46, 'س': .6, 'ش': .6, 'ص': .79,
    'ض': .77, 'ط': .55, 'ظ': .55, 'ع': .48, 'غ': .58, 'ف': .31, 'ق': .3,
    'ك': .38, 'ل': .24, 'م': .42, 'ن': .27, 'ه': .48, 'و': .45, 'ي': .28,
  };
  static const _atEnd = {
    'ا': .25, 'ب': .6, 'ة': .43, 'ت': .68, 'ث': .68, 'ج': .68, 'ح': .63, //
    'خ': .63, 'د': .42, 'ذ': .42, 'ر': .46, 'ز': .47, 'س': .91, 'ش': .9,
    'ص': 1.08, 'ض': 1.08, 'ع': .55, 'غ': .55, 'ف': .81, 'ق': .64, 'ك': .61,
    'ل': .45, 'م': .36, 'ن': .55, 'ه': .35, 'و': .44, 'ى': .61, 'ي': .63,
  };

  /// About how many inches [words] take in letters of [size].
  static double widthOf(String words, double size) {
    var all = 0.0;
    for (var i = 0; i < words.length; i++) {
      final ends = i + 1 == words.length || words[i + 1] == ' ';
      all += (ends ? _atEnd[words[i]] : null) ?? _inside[words[i]] ?? .6;
    }
    return all * size / 72;
  }

  /// [size], or what makes [words] no wider than [room] inches.
  static double fitWidth(String words, double size, double room) =>
      min(size, size * room / max(widthOf(words, size), 0.01)).floorToDouble();

  /// Light coming out of one point, to the slide's edges.
  static void rays(PptxSlide s, double x, double y, String color,
      {int opacity = 22}) {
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
        opacity: opacity,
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
  static void confetti(PptxSlide s, int seed, List<String> colors,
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
        0 => (along * PptxSlide.width, depth),
        1 => (along * PptxSlide.width, 7.4 - depth - size),
        2 => (depth, along * 7),
        _ => (PptxSlide.width - 0.12 - depth - size, along * 7),
      };
      final shape = shapes[random.nextInt(shapes.length)];
      s.shape(shape, x, y, size, shape == 'rect' ? size * 0.55 : size,
          color: colors[random.nextInt(colors.length)],
          turn: random.nextInt(360).toDouble());
    }
  }
}
