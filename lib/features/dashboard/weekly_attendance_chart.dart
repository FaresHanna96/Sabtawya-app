import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../data/models/reports.dart';

/// The dashboard's "الحضور كل سبت".
///
/// - The big numbers are about one named Saturday: the latest one recorded
///   and finished (today only once every class has recorded).
/// - One bar per Saturday, oldest on the left: % on top, date below. A
///   Saturday nobody recorded shows «—», a week with no lesson «إجازة», so a
///   gap is seen instead of vanishing. A dashed line marks the 60% target.
/// - Tapping a bar shows that Saturday: its numbers, each class lowest first
///   (when there is more than one), and the classes that did not record as
///   buttons that open their attendance ([onRecord]). A class servant, with
///   one class, gets a sentence about it and one wide button instead.
/// - [benchmark] (the servant's page) adds the whole service's % to compare.
class WeeklyAttendanceChart extends StatefulWidget {
  const WeeklyAttendanceChart({
    super.key,
    required this.weeks,
    this.classNames = const {},
    this.benchmark = const {},
    this.onRecord,
    this.showHeadline = true,
  });

  /// The big numbers on top («حضروا سبت 14/11», «6 من 80», the %, the change).
  /// Off on the home pages, where the status card above already says them.
  final bool showHeadline;

  final List<WeeklyAttendance> weeks;

  /// Class id to name, in the usual class order.
  final Map<String, String> classNames;

  /// The whole service's % per Saturday; empty hides the comparison.
  final Map<DateTime, double> benchmark;

  /// Opens attendance for a class that did not record that Saturday.
  final void Function(String classId, DateTime date)? onRecord;

  /// The target the dashed line marks; also where a bar turns green.
  static const goal = 60.0;

  /// The last [count] Saturdays, oldest first.
  static List<WeeklyAttendance> lastWeeks(
    List<WeeklyAttendance> all, {
    int count = 10,
  }) =>
      all.length <= count ? all : all.sublist(all.length - count);

  /// Green from 60%, amber from 40%, red below.
  static Color levelColor(double pct) => pct >= goal
      ? AppColors.success
      : pct >= 40
          ? AppColors.warning
          : AppColors.danger;

  @override
  State<WeeklyAttendanceChart> createState() => _WeeklyAttendanceChartState();
}

class _WeeklyAttendanceChartState extends State<WeeklyAttendanceChart> {
  /// The bar tapped; null shows the newest Saturday.
  int? _picked;

  static String _date(DateTime d) => '${d.day}/${d.month}';

  double? _bench(DateTime d) =>
      widget.benchmark[DateTime(d.year, d.month, d.day)];

  /// [ids] in the usual class order, any unknown ones last.
  List<String> _ordered(Iterable<String> ids) {
    final set = ids.toSet();
    return [
      for (final id in widget.classNames.keys)
        if (set.contains(id)) id,
      for (final id in set)
        if (!widget.classNames.containsKey(id)) id,
    ];
  }

  /// A class servant's page: everything here is about their one class.
  bool get _ownClass =>
      widget.classNames.length == 1 && widget.onRecord != null;

  String _name(String id) => widget.classNames[id] ?? '—';

  @override
  Widget build(BuildContext context) {
    final shown = WeeklyAttendanceChart.lastWeeks(widget.weeks);
    final head = WeeklyAttendance.headline(shown);
    if (head == null) return const SizedBox.shrink();
    final prev = WeeklyAttendance.previous(shown, head);
    final missed = WeeklyAttendance.missedAfter(shown, head);
    final today = shown.last.inProgress ? shown.last : null;
    final picked = (_picked ?? shown.length - 1).clamp(0, shown.length - 1);

    return SectionCard(
      title: AppStrings.weeklyAttendance,
      icon: Icons.bar_chart_rounded,
      accent: AppColors.sky,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeadline) ...[
            _headline(head),
            if (prev != null) _trend(head, prev),
          ],
          // The box below says it too, with the button, to a class servant.
          if (missed.isNotEmpty &&
              !(_ownClass && shown.indexOf(missed.last) == picked))
            _note(
              icon: Icons.warning_amber_rounded,
              color: AppColors.warning,
              text: AppStrings.saturdaysMissed(
                  [for (final w in missed) _date(w.date)]),
              onTap: () => setState(() => _picked = shown.indexOf(missed.last)),
            ),
          // Said once: not here while the box below already shows today.
          if (today != null && picked != shown.length - 1)
            _note(
              icon: Icons.schedule_rounded,
              color: AppColors.muted,
              text: today.recorded
                  ? AppStrings.todayProgress(
                      today.perClass.where((c) => c.recorded).length,
                      today.perClass.length,
                    )
                  : AppStrings.todayNoneYet,
              onTap: () => setState(() => _picked = shown.length - 1),
            ),
          SizedBox(height: widget.showHeadline ? 14 : 4),
          // Bars read left to right: oldest Saturday on the left.
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < shown.length; i++)
                  Expanded(
                    child: _Bar(
                      week: shown[i],
                      date: _date(shown[i].date),
                      selected: i == picked,
                      latest: identical(shown[i], head),
                      onTap: () => setState(() => _picked = i),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const _Legend(),
          const SizedBox(height: 10),
          // The tapped Saturday (the newest until one is tapped).
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: KeyedSubtree(
              key: ValueKey(picked),
              child: _detail(shown[picked]),
            ),
          ),
        ],
      ),
    );
  }

  /// «حضروا سبت 7/11» over «84 من 165 مخدوم», the % beside it.
  Widget _headline(WeeklyAttendance w) {
    final level = WeeklyAttendanceChart.levelColor(w.percentage);
    final bench = _bench(w.date);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                AppStrings.attendedOn(_date(w.date)),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 2),
              Text(
                AppStrings.attendedOf(w.present, w.children),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              // Some classes did not record: the numbers are theirs only,
              // not the whole service.
              if (w.missingClassIds.isNotEmpty && w.perClass.isNotEmpty)
                Text(
                  AppStrings.onlyRecordedClasses(
                    w.perClass.where((c) => c.recorded).length,
                    w.perClass.length,
                  ),
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              if (bench != null)
                Text(
                  AppStrings.serviceWide(bench.round()),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: level.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${w.percentage.round()}%',
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.readable(level),
            ),
          ),
        ),
      ],
    );
  }

  /// Up or down from the recorded Saturday before, in points.
  Widget _trend(WeeklyAttendance w, WeeklyAttendance prev) {
    final diff = WeeklyAttendance.pointsChange(w, prev);
    final color = diff > 0
        ? AppColors.success
        : diff < 0
            ? AppColors.danger
            : AppColors.muted;
    return _note(
      icon: diff > 0
          ? Icons.trending_up_rounded
          : diff < 0
              ? Icons.trending_down_rounded
              : Icons.trending_flat_rounded,
      color: color,
      text: AppStrings.pointsChange(
        diff,
        prev.percentage.round(),
        w.percentage.round(),
      ),
    );
  }

  Widget _note({
    required IconData icon,
    required Color color,
    required String text,
    VoidCallback? onTap,
  }) {
    final row = Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.readable(color),
              ),
            ),
          ),
        ],
      ),
    );
    return onTap == null
        ? row
        : InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: row,
          );
  }

  /// The class servant's own class did not record: that, and the button.
  Widget _ownClassMissing(WeeklyAttendance w, VoidCallback onRecord) {
    final date = _date(w.date);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.goldTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline_rounded,
                  size: 18, color: AppColors.warningText),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  w.isToday
                      ? AppStrings.ownClassNotRecordedToday
                      : AppStrings.ownClassNotRecorded(date),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: onRecord,
            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
            label: Text(AppStrings.recordSaturday(
                w.isToday ? AppStrings.todayBar : 'سبت $date')),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(46),
              textStyle: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 14,
                  fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }

  /// One Saturday in full: what happened, each class, who did not record.
  Widget _detail(WeeklyAttendance w) {
    final date = _date(w.date);
    final String line;
    if (!w.recorded) {
      line = w.isBreak
          ? AppStrings.weekBreak(date)
          : w.isToday
              ? AppStrings.todayNoneYet
              : AppStrings.weekNotRecorded(date);
    } else {
      line = AppStrings.saturdayDetail(
        date,
        w.present,
        w.children,
        w.percentage.round(),
      );
    }
    final bench = w.recorded ? _bench(w.date) : null;
    final recordedClasses = [
      for (final c in w.perClass)
        if (c.recorded) c,
    ]..sort((a, b) => a.percentage.compareTo(b.percentage));
    // On a Saturday nobody recorded, every class is missing; a holiday
    // nobody recorded needs no reminder.
    final missing = w.isBreak && !w.recorded
        ? const <String>[]
        : _ordered(w.missingClassIds);
    final record = widget.onRecord;
    if (_ownClass && missing.length == 1 && !w.recorded) {
      return _ownClassMissing(w, () => record!(missing.single, w.date));
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.sky.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.touch_app_outlined,
                  size: 16, color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  line,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (bench != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 22, top: 2),
              child: Text(
                AppStrings.serviceWide(bench.round()),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          // Each class, lowest first, when there is more than one.
          if (recordedClasses.length > 1) ...[
            const SizedBox(height: 8),
            _ClassGrid(
              lines: [
                for (final c in recordedClasses)
                  (name: _name(c.classId), pct: c.percentage),
              ],
            ),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              w.isToday
                  ? AppStrings.stillRecording
                  : AppStrings.notRecordedLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: w.isToday ? AppColors.muted : AppColors.warning,
              ),
            ),
            if (record != null)
              const Text(
                AppStrings.tapClassToRecord,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            const SizedBox(height: 6),
            // Many: a column for each year, boys over girls, as in the class
            // filter. A few stay chips.
            if (record != null && missing.length > 3)
              ClassFilterGrid(
                classes: [
                  for (final id in missing)
                    ClassFilterOption(id: id, name: _name(id)),
                ],
                selectedIds: const {},
                showAll: false,
                onToggle: (id) => record(id!, w.date),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final id in missing)
                    record == null
                        ? Chip(
                            label: Text(_name(id)),
                            visualDensity: VisualDensity.compact,
                          )
                        : ActionChip(
                            avatar: const Icon(Icons.edit_calendar_outlined,
                                size: 16),
                            label: Text(_name(id)),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => record(id, w.date),
                          ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}

/// One class on the tapped Saturday.
typedef ClassPct = ({String name, double pct});

/// The classes of the tapped Saturday, lowest first, two to a row: the name
/// and its % on one line, a thin bar under it. Eight classes take four rows,
/// not eight. One class (or a very narrow card) is a single column.
class _ClassGrid extends StatelessWidget {
  const _ClassGrid({required this.lines});

  final List<ClassPct> lines;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 14.0;
        final two = lines.length > 1 && box.maxWidth >= 240;
        final width = two ? (box.maxWidth - gap) / 2 : box.maxWidth;
        return Wrap(
          spacing: gap,
          runSpacing: 8,
          children: [
            for (final l in lines)
              SizedBox(width: width, child: _ClassCell(line: l)),
          ],
        );
      },
    );
  }
}

class _ClassCell extends StatelessWidget {
  const _ClassCell({required this.line});

  final ClassPct line;

  @override
  Widget build(BuildContext context) {
    final color = WeeklyAttendanceChart.levelColor(line.pct);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                line.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '${line.pct.round()}%',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: AppColors.readable(color),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: (line.pct / 100).clamp(0, 1),
            minHeight: 5,
            color: color,
            backgroundColor: AppColors.muted.withValues(alpha: 0.14),
          ),
        ),
      ],
    );
  }
}

/// ● 60% وأكثر  ● 40–59%  ● أقل من 40%  ┄ الهدف 60%
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 8, color: c),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        dot(AppColors.success, AppStrings.legendHigh),
        dot(AppColors.warning, AppStrings.legendMid),
        dot(AppColors.danger, AppStrings.legendLow),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 8,
              child: CustomPaint(painter: _DashPainter(atBottom: 4)),
            ),
            const SizedBox(width: 4),
            const Text(AppStrings.goalLine,
                style: TextStyle(fontSize: 11, color: AppColors.muted)),
          ],
        ),
      ],
    );
  }
}

/// One Saturday: the bar growing from the bottom with its % (or «—», or
/// «إجازة») on top, the date below; the 60% line drawn behind it.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.week,
    required this.date,
    required this.selected,
    required this.latest,
    required this.onTap,
  });

  /// The newest recorded Saturday: framed and in full color, whichever bar is
  /// tapped.
  final bool latest;

  final WeeklyAttendance week;
  final String date;
  final bool selected;
  final VoidCallback onTap;

  static const maxBar = 84.0;

  /// Room above a full bar for its label.
  static const _region = maxBar + 18;

  @override
  Widget build(BuildContext context) {
    final recorded = week.recorded;
    final pct = recorded ? week.percentage.clamp(0, 100).toDouble() : 0.0;
    final color =
        recorded ? WeeklyAttendanceChart.levelColor(pct) : AppColors.muted;
    final label = recorded
        ? '${pct.round()}%'
        : week.isBreak
            ? AppStrings.breakShort
            : '—';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        // Every bar has the same box, so the framed one stays level.
        padding: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(
          color: latest ? color.withValues(alpha: 0.12) : null,
          border: Border.all(
              color: latest ? color : Colors.transparent, width: 1.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              height: _region,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: pct / 100),
                duration: const Duration(milliseconds: 700),
                curve: Curves.easeOutCubic,
                builder: (_, v, __) {
                  final h = recorded ? (maxBar * v).clamp(4.0, maxBar) : 10.0;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _DashPainter(
                            atBottom: maxBar * WeeklyAttendanceChart.goal / 100,
                          ),
                        ),
                      ),
                      Positioned(
                        left: 3,
                        right: 3,
                        bottom: 0,
                        height: h,
                        child: Container(
                          decoration: BoxDecoration(
                            color: recorded
                                ? (selected || latest
                                    ? color
                                    : color.withValues(
                                        alpha: week.isToday ? 0.25 : 0.45))
                                : week.isBreak
                                    ? AppColors.muted.withValues(alpha: 0.25)
                                    : null,
                            border: recorded || week.isBreak
                                ? null
                                : Border.all(
                                    color: selected
                                        ? AppColors.warning
                                        : AppColors.muted
                                            .withValues(alpha: 0.5),
                                  ),
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6)),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: h + 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: latest ? 14 : 12,
                              fontWeight: FontWeight.w800,
                              color:
                                  selected || latest ? color : AppColors.muted,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                week.isToday ? AppStrings.todayBar : date,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight:
                      selected || latest ? FontWeight.w800 : FontWeight.w500,
                  color: selected || latest ? AppColors.navy : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A dashed line [atBottom] pixels above the bottom edge.
class _DashPainter extends CustomPainter {
  const _DashPainter({required this.atBottom});

  final double atBottom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.muted.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    final y = size.height - atBottom;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + 4).clamp(0, size.width), y),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.atBottom != atBottom;
}
