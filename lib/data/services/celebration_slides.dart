import '../../core/l10n/app_strings.dart';
import '../models/competition.dart';
import 'competition_board.dart';
import 'pptx_file.dart';
import 'slide_art.dart';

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

  /// Null while nobody has earned a level. Out of [papers] alone when given,
  /// else of the stages [stageIds], else of the whole competition so far.
  static List<int>? build(
    CompetitionBoard board, {
    required String competition,
    required String year,
    Set<String> stageIds = const {},
    List<Competition>? papers,
  }) {
    final counted = papers ?? board.papersIn(stageIds);
    final slides = <PptxSlide>[];
    for (final level in CompetitionLevel.values) {
      if (level == CompetitionLevel.none) continue;
      final classes = <String, List<BoardChild>>{};
      for (final c in board.children) {
        if (board.scoreIn(c.id, counted).level != level) continue;
        (classes[c.classId] ??= []).add(c);
      }
      if (classes.isEmpty) continue;
      slides.add(_cover(
          level, classes.values.fold(0, (total, c) => total + c.length)));
      for (final children in classes.values) {
        for (final some in SlideArt.split(children)) {
          slides.add(_names(level, some.first.className,
              [for (final c in some) c.name], slides.length));
        }
      }
    }
    if (slides.isEmpty) return null;
    final what = papers != null
        ? papers.length == 1
            ? papers.single.title
            : AppStrings.papersCountLabel(papers.length)
        : stageIds.isEmpty
            ? AppStrings.competitionWhole
            : AppStrings.stagesNamed([
                for (final s in board.stages)
                  if (stageIds.contains(s.id)) s.name,
              ]);
    final title = AppStrings.celebrationTitle(competition);
    return PptxFile.pack(
      [
        _opening(title, '$what • $year'),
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

  static PptxSlide _opening(String title, String what) {
    const middle = PptxSlide.width / 2;
    final s = PptxSlide(_navy);
    SlideArt.rays(s, middle, 2.2, _blue);
    SlideArt.confetti(s, 1, const [_yellow, _coral, _sky, _white]);
    s.shape('ellipse', middle - 1.65, 0.6, 3.3, 3.3, color: _blue);
    _trophy(s, middle - 1.2, 0.9, 2.4);
    return s
      ..text(title, 0.75, 4.1, 8.5, 1.3,
          size: SlideArt.fit(title, 72, 14), color: _white, title: true)
      ..text(what, 0.75, 5.4, 8.5, 0.7,
          size: SlideArt.fit(what, 32, 34), color: _yellow)
      ..shape('roundRect', middle - 2.05, 6.3, 4.1, 0.62,
          color: _yellow, adjust: const {'adj': 50000})
      ..text(AppStrings.appTitle, middle - 2.05, 6.3, 4.1, 0.62,
          size: 22, color: _navy);
  }

  static PptxSlide _cover(CompetitionLevel level, int count) {
    const middle = PptxSlide.width / 2;
    final look = _look(level);
    final s = PptxSlide(look.main);
    SlideArt.rays(s, middle, 2.7, _white);
    SlideArt.confetti(s, 2 + level.index, [_white, look.dark, _navy, _sky]);
    _medal(s, middle - 1.5, 0.75, 3, look, '${level.index + 1}');
    s
      ..text(AppStrings.competitionLevelOf(level.label), 0.75, 4.65, 8.5, 1.2,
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
      ..shape('ellipse', PptxSlide.width - 2.3, 5.2, 4.2, 4.2,
          color: look.tint);
    SlideArt.confetti(s, 10 + seed, [look.main, look.dark, _sky, _coral],
        few: true);
    _medal(s, 0.55, 0.4, 1.25, look, '${level.index + 1}');
    s
      ..text(className, 2, 0.4, 6, 0.9,
          size: SlideArt.fit(className, 56, 15), color: _navy, title: true)
      ..text(AppStrings.competitionLevelOf(level.label), 2, 1.3, 6, 0.5,
          size: 28, color: look.words);

    final cards = SlideArt.cards(names.length);
    for (final (i, name) in names.indexed) {
      final (x, y, w, h) = cards[i];
      final badge = h * 0.62;
      final star = badge * 0.64;
      final badgeLeft = x + w - badge - 0.22;
      s.comeIn(x, y, w, h, () {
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
              size: SlideArt.nameSize(name, names.length), color: _navy);
      });
    }
    return s;
  }

  static PptxSlide _closing() {
    final s = PptxSlide(_navy);
    SlideArt.rays(s, PptxSlide.width / 2, 2.4, _blue);
    SlideArt.confetti(s, 99, const [_yellow, _coral, _sky, _white]);
    _trophy(s, PptxSlide.width / 2 - 1.5, 1, 3);
    return s
      ..text(AppStrings.celebrationEnd, 0.75, 4.75, 8.5, 1.4,
          size: 100, color: _yellow, title: true);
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
