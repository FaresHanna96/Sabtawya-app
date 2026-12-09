import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../utils/app_date_utils.dart';
import 'date_picker.dart';

/// The period as two dates: «من» and «إلى». Each one says what it is when
/// it is not set (from the start of the year, up to today), so the numbers
/// always say what they cover; a tap opens the calendar, × clears both.
class PeriodRange extends StatelessWidget {
  const PeriodRange({
    super.key,
    required this.from,
    required this.to,
    required this.onChanged,
    this.yearStart,
    this.yearEnd,
  });

  final DateTime? from;
  final DateTime? to;
  final DateTime? yearStart;
  final DateTime? yearEnd;

  /// Both null for the whole year.
  final void Function(DateTime? from, DateTime? to) onChanged;

  DateTime get _first => yearStart ?? DateTime(DateTime.now().year - 1);
  DateTime get _last {
    final l = yearEnd ?? DateTime.now();
    return l.isBefore(_first) ? _first : l;
  }

  DateTime _clamp(DateTime d, DateTime low, DateTime high) =>
      d.isBefore(low) ? low : (d.isAfter(high) ? high : d);

  Future<void> _pickFrom(BuildContext context) async {
    final high = to ?? _last;
    final day = await pickDate(
      context: context,
      initialDate: _clamp(from ?? _first, _first, high),
      firstDate: _first,
      lastDate: high,
      helpText: AppStrings.periodFrom,
    );
    if (day != null) onChanged(day, to);
  }

  Future<void> _pickTo(BuildContext context) async {
    final low = from ?? _first;
    final day = await pickDate(
      context: context,
      initialDate: _clamp(to ?? DateTime.now(), low, _last),
      firstDate: low,
      lastDate: _last,
      helpText: AppStrings.periodTo,
    );
    if (day != null) onChanged(from, day);
  }

  @override
  Widget build(BuildContext context) {
    final set = from != null || to != null;
    return FilterLine(
      label: AppStrings.periodFilter,
      child: Row(
        children: [
          Expanded(
            child: _DateButton(
              caption: AppStrings.periodFrom,
              value: from,
              unset: AppStrings.periodYearStart,
              onTap: () => _pickFrom(context),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Icon(Icons.arrow_forward_rounded,
                size: 16, color: AppColors.muted),
          ),
          Expanded(
            child: _DateButton(
              caption: AppStrings.periodTo,
              value: to,
              unset: AppStrings.periodToday,
              onTap: () => _pickTo(context),
            ),
          ),
          if (set)
            IconButton(
              tooltip: AppStrings.periodAllYear,
              visualDensity: VisualDensity.compact,
              onPressed: () => onChanged(null, null),
              icon: const Icon(Icons.close_rounded,
                  size: 18, color: AppColors.muted),
            ),
        ],
      ),
    );
  }
}

/// «من» or «إلى»: a small caption over the date, or over what it means when
/// no date is set.
class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.caption,
    required this.value,
    required this.unset,
    required this.onTap,
  });

  final String caption;
  final DateTime? value;
  final String unset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = value != null;
    return Material(
      color: on
          ? AppColors.navy.withValues(alpha: 0.08)
          : AppColors.navy.withValues(alpha: 0.03),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: AppColors.navy.withValues(alpha: on ? 0.35 : 0.15),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.calendar_today_rounded,
                  size: 15, color: on ? AppColors.navy : AppColors.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(caption,
                        style: const TextStyle(
                            fontSize: 10.5, color: AppColors.muted)),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        on ? AppDateUtils.toIsoDate(value!) : unset,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: on ? AppColors.navy : AppColors.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One filter on its own line: what it filters on the start side, in a fixed
/// width so the lines under each other line up, and its control after it.
class FilterLine extends StatelessWidget {
  const FilterLine({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
        child: Row(
          children: [
            SizedBox(
              width: 52,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );
}
