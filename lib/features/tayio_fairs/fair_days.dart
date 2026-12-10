import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/date_picker.dart';
import '../../data/models/attendance.dart';
import '../../data/models/tayio_fair.dart';

/// When a معرض is held, in words: today, the Saturday ahead, or the ones it
/// was held on.
String fairDayText(TayioFair fair, DateTime today) =>
    switch (fair.statusOn(today)) {
      FairStatus.open => AppStrings.fairOpenToday,
      FairStatus.upcoming => '${_day(fair.dayToShow(today))} · '
          '${AppStrings.fairDaysLeft(fair.daysToOpen(today))}',
      FairStatus.finished =>
        AppStrings.fairHeldOn(fair.openDays.map(_day).join(' و')),
    };

String _day(DateTime d) => AppDateUtils.formatDayDate(d);

/// Picks the Saturday a معرض is held on, from today to the year's last day.
/// Null when nothing was picked, or no Saturday is left (and says so).
Future<DateTime?> pickFairSaturday(
  BuildContext context, {
  required DateTime today,
  AttendanceYear? year,
  DateTime? initial,
}) async {
  final start = DateTime(today.year, today.month, today.day);
  final first = AppDateUtils.nextSaturday(
      year != null && year.startDate.isAfter(start) ? year.startDate : start);
  final last = year?.endDate ?? first.add(const Duration(days: 365));
  if (first.isAfter(last)) {
    Ui.info(context, AppStrings.fairNoSaturdayLeft);
    return null;
  }
  final asked = initial == null ? first : AppDateUtils.nextSaturday(initial);
  return pickDate(
    context: context,
    initialDate: asked.isBefore(first) || asked.isAfter(last) ? first : asked,
    firstDate: first,
    lastDate: last,
    helpText: AppStrings.fairDay,
    selectable: (d) => d.weekday == DateTime.saturday,
  );
}
