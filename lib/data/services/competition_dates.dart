import '../../core/utils/app_date_utils.dart';

/// A paper as the date rules see it.
class DatedPaper {
  const DatedPaper({required this.key, this.date, this.hasMarks = false});

  final String key;

  /// Null for a paper that has no date yet.
  final DateTime? date;

  /// A paper with marks never moves.
  final bool hasMarks;
}

/// When each paper is held: one every Saturday, skipping [blocked].
class CompetitionDates {
  const CompetitionDates(this.blocked);

  /// Saturdays no paper can take: holidays and activities, and the papers
  /// outside this year's stages.
  final Set<DateTime> blocked;

  static DateTime _weeks(DateTime date, int weeks) =>
      DateTime(date.year, date.month, date.day + 7 * weeks);

  static DateTime _later(DateTime a, DateTime b) => a.isAfter(b) ? a : b;

  /// The first free Saturday on or after [from].
  DateTime nextFree(DateTime from) {
    var day = AppDateUtils.nextSaturday(from);
    while (blocked.contains(day)) {
      day = _weeks(day, 1);
    }
    return day;
  }

  /// The last free Saturday on or before [from].
  DateTime _lastFree(DateTime from) {
    var day = AppDateUtils.lastSaturday(from);
    while (blocked.contains(day)) {
      day = _weeks(day, -1);
    }
    return day;
  }

  /// A date for each of [inOrder]. A paper keeps its date unless one before it
  /// pushes it later; papers that changed places swap dates. A paper without a
  /// date is never put before [notBefore]. [restart] forgets the dates and
  /// starts again from [first].
  ///
  /// Null when a paper has no free Saturday before the next one with marks.
  Map<String, DateTime>? layOut(
    List<DatedPaper> inOrder, {
    required DateTime first,
    DateTime? notBefore,
    bool restart = false,
  }) {
    // The dates that can move, dealt out again in the new order.
    final movable = [
      for (final p in inOrder)
        if (!p.hasMarks && p.date != null) p.date!,
    ]..sort();
    var dealt = 0;

    final result = <String, DateTime>{};
    DateTime? previous;
    for (final p in inOrder) {
      final DateTime day;
      if (p.hasMarks) {
        day = p.date!;
        if (previous != null && !day.isAfter(previous)) return null;
      } else {
        final earliest =
            nextFree(previous == null ? first : _weeks(previous, 1));
        if (restart) {
          day = earliest;
        } else if (p.date != null) {
          // An old paper may be on another day.
          final own = AppDateUtils.nextSaturday(movable[dealt++]);
          day = previous == null ? own : _later(own, earliest);
        } else {
          day = notBefore == null
              ? earliest
              : nextFree(_later(earliest, notBefore));
        }
      }
      result[p.key] = day;
      previous = day;
    }
    return result;
  }

  /// [papers] from [fromKey] on, in date order; null when one has marks.
  List<DatedPaper>? _from(List<DatedPaper> papers, String fromKey) {
    final from = papers.firstWhere((p) => p.key == fromKey).date!;
    final rest = [
      for (final p in papers)
        if (!p.date!.isBefore(from)) p,
    ]..sort((a, b) => a.date!.compareTo(b.date!));
    return rest.any((p) => p.hasMarks) ? null : rest;
  }

  /// The new dates when [fromKey] and every later paper wait a week.
  Map<String, DateTime>? postpone(List<DatedPaper> papers, String fromKey) {
    final rest = _from(papers, fromKey);
    if (rest == null) return null;
    final result = <String, DateTime>{};
    DateTime? previous;
    for (final p in rest) {
      final base = previous == null ? p.date! : _later(p.date!, previous);
      result[p.key] = previous = nextFree(_weeks(base, 1));
    }
    return result;
  }

  /// The new dates when [fromKey] and every later paper come a week earlier;
  /// null when the Saturday before is taken.
  Map<String, DateTime>? advance(List<DatedPaper> papers, String fromKey) {
    final rest = _from(papers, fromKey);
    if (rest == null) return null;
    final start = rest.first.date!;
    final earlier = [
      for (final p in papers)
        if (p.date!.isBefore(start)) p.date!,
    ]..sort();

    final result = <String, DateTime>{};
    var previous = earlier.isEmpty ? null : earlier.last;
    for (final p in rest) {
      var day = _lastFree(_weeks(p.date!, -1));
      if (previous != null && !day.isAfter(previous)) {
        if (result.isEmpty) return null;
        day = nextFree(_weeks(previous, 1));
      }
      result[p.key] = previous = day;
    }
    return result;
  }

  /// The first Saturday that puts the last of [gradedCount] papers on the last
  /// free Saturday up to [today]. With none graded, the coming Saturday.
  DateTime firstFor(int gradedCount, DateTime today) {
    if (gradedCount == 0) return nextFree(today);
    var day = _lastFree(today);
    for (var i = 1; i < gradedCount; i++) {
      day = _lastFree(_weeks(day, -1));
    }
    return day;
  }
}
