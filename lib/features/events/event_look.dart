import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/avatar_initial.dart';
import '../../data/models/event.dart';
import '../../data/models/event_hub.dart';

/// The icon and colour of each kind of activity.
extension EventKindLook on EventKind {
  IconData get icon => switch (this) {
        EventKind.trip => Icons.directions_bus_rounded,
        EventKind.activity => Icons.sports_soccer_rounded,
        EventKind.conference => Icons.holiday_village_rounded,
        EventKind.spiritual => Icons.church_rounded,
      };

  Color get color => switch (this) {
        EventKind.trip => AppColors.sky,
        EventKind.activity => AppColors.olive,
        EventKind.conference => AppColors.coral,
        EventKind.spiritual => AppColors.gold,
      };

  Color get tint => color.withValues(alpha: 0.14);
}

/// Whole days from [today] to [day] (negative once it is over).
int daysUntil(DateTime day, {DateTime? today}) {
  final from = AppDateUtils.dateOnly(today ?? DateTime.now());
  return AppDateUtils.dateOnly(day).difference(from).inDays;
}

/// «النهارده!», «بكرة», «باقي 5 أيام», or how long ago it was.
String countdownLabel(DateTime day, {DateTime? today}) {
  final d = daysUntil(day, today: today);
  if (d == 0) return AppStrings.eventToday;
  if (d == 1) return AppStrings.eventTomorrow;
  if (d > 1) return AppStrings.eventDaysLeft(d);
  return AppStrings.eventDaysAgo(-d);
}

/// The trip day screen is open from the day before the start to the day
/// after the end ([until], for a conference that stays over).
bool isTripDayWindow(DateTime day, {DateTime? until, DateTime? today}) {
  return daysUntil(day, today: today) <= 1 &&
      daysUntil(until ?? day, today: today) >= -1;
}

/// Started and not over yet: a conference on its second day.
bool isOngoing(Event e, {DateTime? today}) =>
    daysUntil(e.eventDate, today: today) < 0 &&
    daysUntil(e.endDate, today: today) >= 0;

/// The countdown of an activity: «شغّال دلوقتي» while a stay-over is on,
/// and «من N يوم» counted from the day it came back.
String eventCountdown(Event e, {DateTime? today}) {
  if (isOngoing(e, today: today)) return AppStrings.eventOngoing;
  final end = daysUntil(e.endDate, today: today);
  return end < 0
      ? countdownLabel(e.endDate, today: today)
      : countdownLabel(e.eventDate, today: today);
}

/// «9 يناير 2027», or «9 ← 11 يناير 2027» / «30 ديسمبر ← 2 يناير 2027» when
/// it stays over.
String eventDateText(Event e) {
  final a = e.eventDate;
  if (!e.isMultiDay) return AppDateUtils.formatDate(a);
  final b = e.endDate;
  final start = a.year != b.year
      ? AppDateUtils.formatDate(a)
      : a.month != b.month
          ? '${a.day} ${AppDateUtils.monthName(a.month)}'
          : '${a.day}';
  return '$start ← ${AppDateUtils.formatDate(b)}';
}

/// «07:30» → «7:30 ص», «16:00» → «4:00 م».
String formatTime(String? hhmm) {
  if (hhmm == null) return '';
  final parts = hhmm.split(':');
  if (parts.length < 2) return hhmm;
  final h = int.tryParse(parts[0]) ?? 0;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${parts[1]} ${h < 12 ? 'ص' : 'م'}';
}

/// How ready an activity is, 0..1: the average of its jobs done, preps
/// accepted and booked children paid, over the parts that exist. Null when
/// there is nothing to measure yet.
double? readiness(EventHubSummary? hub, EventPaymentSummary? money) {
  final parts = <double>[
    if (hub != null && hub.jobsTotal > 0) hub.jobsDone / hub.jobsTotal,
    if (hub != null && hub.prepsTotal > 0) hub.prepsAccepted / hub.prepsTotal,
    if (money != null && money.booked > 0)
      (money.booked - money.unpaid) / money.booked,
  ];
  if (parts.isEmpty) return null;
  return parts.reduce((a, b) => a + b) / parts.length;
}

/// A ring that fills from empty to [value] when it first shows, with a
/// [label] under it. Used in the activity's header.
class AnimatedRing extends StatelessWidget {
  const AnimatedRing({
    super.key,
    required this.value,
    required this.color,
    required this.center,
    this.size = 40,
    this.stroke = 5,
    this.track = Colors.white24,
    this.centerColor = Colors.white,
    this.partial = 0,
  });

  final double value;
  final Color color;

  /// A lighter stretch after [value]: started but not finished (children
  /// who paid part of the cost).
  final double partial;
  final String center;
  final double size;
  final double stroke;
  final Color track;
  final Color centerColor;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final full = value.clamp(0.0, 1.0);
    final upTo = (value + partial).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? 1 : 0, end: 1),
      duration: const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, t, _) => SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (upTo > full)
              SizedBox.square(
                dimension: size,
                child: CircularProgressIndicator(
                  value: upTo * t,
                  strokeWidth: stroke,
                  strokeCap: StrokeCap.round,
                  backgroundColor: track,
                  color: color.withValues(alpha: 0.45),
                ),
              ),
            SizedBox.square(
              dimension: size,
              child: CircularProgressIndicator(
                value: full * t,
                strokeWidth: stroke,
                strokeCap: StrokeCap.round,
                backgroundColor: upTo > full ? Colors.transparent : track,
                color: color,
              ),
            ),
            Text(
              center,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontSize: size < 44 ? 10.5 : 12,
                fontWeight: FontWeight.w800,
                color: centerColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A thin bar that fills from empty to [value] when it first shows.
class AnimatedBar extends StatelessWidget {
  const AnimatedBar({
    super.key,
    required this.value,
    required this.color,
    this.track = Colors.white24,
    this.height = 7,
  });

  final double value;
  final Color color;
  final Color track;
  final double height;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduce ? value : 0, end: value.clamp(0.0, 1.0)),
      duration: const Duration(milliseconds: 1200),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
          value: v,
          minHeight: height,
          backgroundColor: track,
          color: color,
        ),
      ),
    );
  }
}

/// A small rounded label: an icon and a short text on a tint.
class EventChip extends StatelessWidget {
  const EventChip({
    super.key,
    required this.label,
    required this.color,
    this.icon,
    this.background,
  });

  final String label;
  final Color color;
  final IconData? icon;
  final Color? background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: background ?? color.withValues(alpha: 0.13),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      );
}

/// «النهارده» / «باقي يومين» / «متأخر يومين» for something due on [due];
/// nothing once it is done or when the day is far.
class DueTag extends StatelessWidget {
  const DueTag({super.key, required this.due, this.open = true, this.today});

  final DateTime due;

  /// Still waiting on someone; a done item shows no tag.
  final bool open;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    if (!open) return const SizedBox.shrink();
    final d = daysUntil(due, today: today);
    if (d > 7) return const SizedBox.shrink();
    final late = d < 0;
    final color = late
        ? AppColors.danger
        : d <= 1
            ? AppColors.orange
            : AppColors.gold;
    return EventChip(
      label: late ? AppStrings.prepLateBy(-d) : AppStrings.prepDueIn(d),
      icon: late ? Icons.warning_amber_rounded : Icons.schedule_rounded,
      color: AppColors.readable(color),
    );
  }
}

/// Where a spiritual prep stands, in words.
String eventPrepStatusLabel(EventPrepStatus s) => switch (s) {
      EventPrepStatus.assigned => AppStrings.prepStatusAssigned,
      EventPrepStatus.pending => AppStrings.prepPending,
      EventPrepStatus.commented => AppStrings.prepCommented,
      EventPrepStatus.accepted => AppStrings.prepAccepted,
    };

Color eventPrepStatusColor(EventPrepStatus s) => switch (s) {
      EventPrepStatus.assigned => AppColors.muted,
      EventPrepStatus.pending => AppColors.gold,
      EventPrepStatus.commented => AppColors.sky,
      EventPrepStatus.accepted => AppColors.success,
    };

IconData eventPrepStatusIcon(EventPrepStatus s) => switch (s) {
      EventPrepStatus.assigned => Icons.hourglass_empty_rounded,
      EventPrepStatus.pending => Icons.pending_actions_rounded,
      EventPrepStatus.commented => Icons.chat_bubble_outline_rounded,
      EventPrepStatus.accepted => Icons.verified_rounded,
    };

/// A round avatar with the first letter of [name].
class InitialAvatar extends StatelessWidget {
  const InitialAvatar({
    super.key,
    required this.name,
    this.color = AppColors.navy,
    this.size = 34,
  });

  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13),
          shape: BoxShape.circle,
        ),
        child: Text(
          avatarInitial(name),
          style: TextStyle(
            fontSize: size * 0.42,
            fontWeight: FontWeight.w800,
            color: AppColors.readable(color),
          ),
        ),
      );
}

/// A row of filter chips that scrolls sideways instead of squeezing.
class FilterChipsRow<T> extends StatelessWidget {
  const FilterChipsRow({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final v in values)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(label(v)),
                  selected: v == selected,
                  showCheckmark: false,
                  onSelected: (_) => onSelected(v),
                  selectedColor: AppColors.navy,
                  labelStyle: TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontWeight: FontWeight.w700,
                    color: v == selected ? Colors.white : AppColors.navy,
                  ),
                  shape: const StadiumBorder(),
                ),
              ),
          ],
        ),
      );
}
