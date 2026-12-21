import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../utils/app_date_utils.dart';
import '../utils/haptics.dart';

/// A birth date in three taps: the year, then the month by name, then the
/// day. The bar on top shows what is chosen so far, and tapping a part of it
/// goes back to that step. With a date already set, «تمام» keeps it after
/// changing only the year or the month (the day is kept when the new month
/// has it).
///
/// [suggestedYear] is where the years open when there is no date yet (about
/// the age of a child or a servant). Days after [lastDate] cannot be picked.
Future<DateTime?> pickBirthDate({
  required BuildContext context,
  DateTime? initialDate,
  required int suggestedYear,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
}) =>
    showDialog<DateTime>(
      context: context,
      builder: (_) => _BirthDateDialog(
        initial: initialDate,
        suggestedYear: suggestedYear,
        firstDate: DateUtils.dateOnly(firstDate),
        lastDate: DateUtils.dateOnly(lastDate),
        title: helpText ?? AppStrings.pickBirthDate,
      ),
    );

enum _Step { year, month, day }

class _BirthDateDialog extends StatefulWidget {
  const _BirthDateDialog({
    required this.initial,
    required this.suggestedYear,
    required this.firstDate,
    required this.lastDate,
    required this.title,
  });

  final DateTime? initial;
  final int suggestedYear;
  final DateTime firstDate;
  final DateTime lastDate;
  final String title;

  @override
  State<_BirthDateDialog> createState() => _BirthDateDialogState();
}

class _BirthDateDialogState extends State<_BirthDateDialog> {
  late int? _year = widget.initial?.year;
  late int? _month = widget.initial?.month;
  late int? _day = widget.initial?.day;
  _Step _step = _Step.year;

  static int _daysIn(int year, int month) => DateTime(year, month + 1, 0).day;

  /// A month can be picked when one of its days is allowed.
  bool _monthAllowed(int year, int month) {
    final lastDay = DateTime(year, month, _daysIn(year, month));
    final firstDay = DateTime(year, month);
    return !lastDay.isBefore(widget.firstDate) &&
        !firstDay.isAfter(widget.lastDate);
  }

  bool _dayAllowed(int day) {
    final d = DateTime(_year!, _month!, day);
    return !d.isBefore(widget.firstDate) && !d.isAfter(widget.lastDate);
  }

  /// The full date, when all three parts are chosen and allowed.
  DateTime? get _date {
    final y = _year, m = _month, d = _day;
    if (y == null || m == null || d == null) return null;
    if (d > _daysIn(y, m) || !_dayAllowed(d)) return null;
    return DateTime(y, m, d);
  }

  void _pickYear(int year) {
    Haptics.select();
    setState(() {
      _year = year;
      if (_month != null && !_monthAllowed(year, _month!)) _month = null;
      _step = _Step.month;
    });
  }

  void _pickMonth(int month) {
    Haptics.select();
    setState(() {
      _month = month;
      if (_day != null && _day! > _daysIn(_year!, month)) _day = null;
      _step = _Step.day;
    });
  }

  void _pickDay(int day) {
    Haptics.select();
    setState(() => _day = day);
    Navigator.of(context).pop(DateTime(_year!, _month!, day));
  }

  @override
  Widget build(BuildContext context) {
    final date = _date;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: AppColors.navy,
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: AppStrings.close,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // What is chosen so far; each part goes back to its step.
                  Row(
                    children: [
                      _Part(
                        key: const ValueKey('birth-part-year'),
                        label: AppStrings.birthYear,
                        value: _year?.toString(),
                        active: _step == _Step.year,
                        onTap: () => setState(() => _step = _Step.year),
                      ),
                      const SizedBox(width: 8),
                      _Part(
                        key: const ValueKey('birth-part-month'),
                        label: AppStrings.birthMonth,
                        value: _month == null
                            ? null
                            : AppDateUtils.monthName(_month!),
                        active: _step == _Step.month,
                        onTap: _year == null
                            ? null
                            : () => setState(() => _step = _Step.month),
                      ),
                      const SizedBox(width: 8),
                      _Part(
                        key: const ValueKey('birth-part-day'),
                        label: AppStrings.birthDay,
                        value: _day?.toString(),
                        active: _step == _Step.day,
                        onTap: _year == null || _month == null
                            ? null
                            : () => setState(() => _step = _Step.day),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Text(
                switch (_step) {
                  _Step.year => AppStrings.birthPickYear,
                  _Step.month => AppStrings.birthPickMonth,
                  _Step.day => AppStrings.birthPickDay,
                },
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
            ),
            Flexible(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: KeyedSubtree(
                  key: ValueKey(_step),
                  child: switch (_step) {
                    _Step.year => _years(),
                    _Step.month => _months(),
                    _Step.day => _days(),
                  },
                ),
              ),
            ),
            if (date != null) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.all(12),
                child: FilledButton.icon(
                  key: const ValueKey('birth-done'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.navy,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(date),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                      '${AppStrings.birthDone} · ${AppDateUtils.formatDate(date)}'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _grid({
    required int count,
    required int columns,
    required double aspect,
    required Widget Function(int i) cell,
    int? scrollTo,
  }) {
    final controller = ScrollController(
      initialScrollOffset: scrollTo == null ? 0 : (scrollTo ~/ columns) * 52.0,
    );
    return GridView.builder(
      controller: controller,
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: aspect,
      ),
      itemCount: count,
      itemBuilder: (_, i) => cell(i),
    );
  }

  /// The years, the latest first, opened on the chosen or suggested one.
  Widget _years() {
    final last = widget.lastDate.year;
    final years = [
      for (var y = last; y >= widget.firstDate.year; y--) y,
    ];
    final focus = years.indexOf(_year ?? widget.suggestedYear);
    return _grid(
      count: years.length,
      columns: 4,
      aspect: 1.9,
      // Two rows of later years stay above the one in focus.
      scrollTo: focus < 12 ? null : focus - 8,
      cell: (i) => _Cell(
        key: ValueKey('birth-year-${years[i]}'),
        label: '${years[i]}',
        selected: years[i] == _year,
        suggested: _year == null && years[i] == widget.suggestedYear,
        onTap: () => _pickYear(years[i]),
      ),
    );
  }

  Widget _months() => _grid(
        count: 12,
        columns: 3,
        aspect: 2.3,
        cell: (i) {
          final m = i + 1;
          return _Cell(
            key: ValueKey('birth-month-$m'),
            label: AppDateUtils.monthName(m),
            selected: m == _month,
            onTap: _monthAllowed(_year!, m) ? () => _pickMonth(m) : null,
          );
        },
      );

  Widget _days() => _grid(
        count: _daysIn(_year!, _month!),
        columns: 7,
        aspect: 1,
        cell: (i) {
          final d = i + 1;
          return _Cell(
            key: ValueKey('birth-day-$d'),
            label: '$d',
            selected: d == _day,
            round: true,
            onTap: _dayAllowed(d) ? () => _pickDay(d) : null,
          );
        },
      );
}

/// One part of the chosen date in the header: its name over its value.
class _Part extends StatelessWidget {
  const _Part({
    super.key,
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final String label;
  final String? value;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: active
            ? Colors.white
            : Colors.white.withValues(alpha: onTap == null ? 0.06 : 0.14),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
            child: Column(
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: active ? AppColors.muted : Colors.white70,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: active ? AppColors.navy : Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.suggested = false,
    this.round = false,
  });

  final String label;
  final bool selected;
  final bool suggested;
  final bool round;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final radius = BorderRadius.circular(round ? 999 : 12);
    return Material(
      color: selected ? AppColors.navy : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: suggested
            ? const BorderSide(color: AppColors.gold, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected
                  ? Colors.white
                  : enabled
                      ? AppColors.navy
                      : AppColors.muted.withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}
