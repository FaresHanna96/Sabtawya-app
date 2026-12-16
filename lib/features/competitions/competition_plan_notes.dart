import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/widgets/date_picker.dart';
import '../../data/models/attendance.dart';
import '../../data/services/competition_planner.dart';

/// «19 ديسمبر».
String dayMonth(DateTime d) => '${d.day} ${AppDateUtils.monthName(d.month)}';

/// What a planned change means, before it is saved: no free Saturday, the
/// other papers that move, and a last paper after the year's end.
class PlanNotes extends StatelessWidget {
  const PlanNotes({super.key, required this.planned, required this.year});

  final PlannedChange? planned;
  final AttendanceYear year;

  static const _shown = 5;

  @override
  Widget build(BuildContext context) {
    final planned = this.planned;
    if (planned == null) {
      return _box(AppColors.danger, Icons.event_busy_outlined,
          [AppStrings.competitionNoRoom]);
    }
    final moved = planned.moved;
    final last = planned.lastDay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (moved.isNotEmpty)
          _box(AppColors.warning, Icons.event_repeat_rounded, [
            AppStrings.competitionWillMove,
            for (final m in moved.take(_shown))
              '${m.paper.title}: ${AppDateUtils.formatWeekdayMonth(m.to)}',
            if (moved.length > _shown)
              AppStrings.competitionsMore(moved.length - _shown),
          ]),
        if (last.isAfter(year.endDate))
          _box(AppColors.danger, Icons.event_busy_outlined, [
            AppStrings.competitionAfterYear(
              AppDateUtils.formatWeekdayMonth(last),
              AppDateUtils.formatWeekdayMonth(year.endDate),
            ),
          ]),
      ],
    );
  }

  Widget _box(Color color, IconData icon, List<String> lines) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in lines)
                    Text(l, style: const TextStyle(fontSize: 14, height: 1.5)),
                ],
              ),
            ),
          ],
        ),
      );
}

/// A Saturday, changed by tapping it. Not when [onPick] is null.
class SaturdayField extends StatelessWidget {
  const SaturdayField({
    super.key,
    required this.label,
    required this.day,
    required this.year,
    required this.selectable,
    required this.onPick,
  });

  final String label;
  final DateTime day;
  final AttendanceYear year;
  final bool Function(DateTime day) selectable;
  final ValueChanged<DateTime>? onPick;

  Future<void> _pick(BuildContext context) async {
    final picked = await pickDate(
      context: context,
      initialDate: day,
      firstDate: day.isBefore(year.startDate) ? day : year.startDate,
      lastDate: day.isAfter(year.endDate) ? day : year.endDate,
      helpText: label,
      selectable: (d) => AppDateUtils.isSameDay(d, day) || selectable(d),
    );
    if (picked != null && context.mounted) onPick!(picked);
  }

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onPick == null ? null : () => _pick(context),
        borderRadius: BorderRadius.circular(12),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: onPick == null
                ? const Icon(Icons.lock_outline_rounded, size: 20)
                : const Icon(Icons.edit_calendar_outlined, size: 20),
          ),
          child: Text(
            AppDateUtils.formatWeekdayMonth(day),
            style: const TextStyle(fontSize: 15),
          ),
        ),
      );
}
