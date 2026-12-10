import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../utils/app_date_utils.dart';
import '../utils/haptics.dart';

/// The app's date picker: tap a day and it is chosen, with no OK / Cancel to
/// press afterwards (outside the dialog or the X closes it without a pick).
/// «النهارده» picks today, and is off when today is outside the allowed dates.
///
/// The same named parameters as [showDatePicker], so it is a drop-in.
/// [selectable] leaves out the days it refuses; [initialDate] must be one it allows.
Future<DateTime?> pickDate({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
  String? helpText,
  DatePickerMode initialDatePickerMode = DatePickerMode.day,
  bool Function(DateTime)? selectable,
}) {
  return showGeneralDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 320),
    // The dialog springs up and fades in.
    transitionBuilder: (context, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.85, end: 1).animate(curved),
          child: child,
        ),
      );
    },
    pageBuilder: (_, __, ___) => _PickDateDialog(
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      title: helpText ?? AppStrings.pickDateTitle,
      mode: initialDatePickerMode,
      selectable: selectable,
    ),
  );
}

class _PickDateDialog extends StatefulWidget {
  const _PickDateDialog({
    required this.initialDate,
    required this.firstDate,
    required this.lastDate,
    required this.title,
    required this.mode,
    this.selectable,
  });

  final DateTime initialDate;
  final DateTime firstDate;
  final DateTime lastDate;
  final String title;
  final DatePickerMode mode;
  final bool Function(DateTime)? selectable;

  @override
  State<_PickDateDialog> createState() => _PickDateDialogState();
}

class _PickDateDialogState extends State<_PickDateDialog> {
  /// Picking a year in the calendar also reports a date, but that is a step
  /// on the way to a day, not the answer: ignore it.
  bool _monthJustChanged = false;
  late bool _awaitingYear = widget.mode == DatePickerMode.year;

  /// The day in the header: where the calendar opened, then the one tapped.
  late DateTime _shown = widget.initialDate;

  /// Set by «النهارده», to move the calendar to today.
  DateTime? _jumpedTo;

  /// A day was chosen and the dialog is about to close.
  bool _picked = false;
  Timer? _closing;

  /// Long enough to see the choice land before the dialog goes.
  static const _settle = Duration(milliseconds: 280);

  @override
  void dispose() {
    _closing?.cancel();
    super.dispose();
  }

  void _onDate(DateTime day) {
    if (_monthJustChanged || _awaitingYear) {
      _awaitingYear = false;
      return;
    }
    _choose(day);
  }

  void _choose(DateTime day) {
    if (_picked) return;
    final result = DateUtils.dateOnly(day);
    Haptics.select();
    if (MediaQuery.disableAnimationsOf(context)) {
      Navigator.of(context).pop(result);
      return;
    }
    setState(() {
      _picked = true;
      _shown = result;
    });
    _closing = Timer(_settle, () {
      // Not if the X or the barrier already closed it.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.of(context).pop(result);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final todayAllowed =
        !today.isBefore(DateUtils.dateOnly(widget.firstDate)) &&
            !today.isAfter(DateUtils.dateOnly(widget.lastDate)) &&
            (widget.selectable?.call(today) ?? true);
    return Dialog(
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              color: AppColors.navy,
              padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        // The new date slides up into place.
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(
                            opacity: animation,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.6),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                          child: Text(
                            AppDateUtils.formatDayDate(_shown),
                            key: ValueKey(_shown),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: AppStrings.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                // CalendarDatePicker keeps its own month, so moving it to
                // today means a new one, cross-faded in.
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: CalendarDatePicker(
                    key: ValueKey(_jumpedTo),
                    initialDate: _jumpedTo ?? widget.initialDate,
                    firstDate: widget.firstDate,
                    lastDate: widget.lastDate,
                    selectableDayPredicate: widget.selectable,
                    initialCalendarMode:
                        _jumpedTo == null ? widget.mode : DatePickerMode.day,
                    onDisplayedMonthChanged: (_) {
                      _monthJustChanged = true;
                      Future.microtask(() => _monthJustChanged = false);
                    },
                    onDateChanged: _onDate,
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(12),
              // One small pulse once the dialog has landed, to say "tap me".
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1100),
                builder: (context, t, child) {
                  final pulse = !todayAllowed ||
                          MediaQuery.disableAnimationsOf(context)
                      ? 0.0
                      : math.sin(math.pi * ((t - 0.4) / 0.6).clamp(0.0, 1.0));
                  return Transform.scale(scale: 1 + 0.05 * pulse, child: child);
                },
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      foregroundColor: Colors.white,
                      elevation: 3,
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: todayAllowed
                        ? () {
                            if (_picked) return;
                            setState(() => _jumpedTo = today);
                            _choose(today);
                          }
                        : null,
                    icon: const Icon(Icons.touch_app_rounded, size: 20),
                    // Says which day it picks, or why it cannot.
                    label: Text(
                      todayAllowed
                          ? '${AppStrings.pickDateChooseToday} · ${today.day} '
                              '${AppDateUtils.monthName(today.month)}'
                          : AppStrings.pickDateTodayOutside,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
