import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/tayio_fair.dart';

const _soft = Color(0xCCFFFFFF);

/// The top of a معرض's page: its Saturday as a calendar leaf, how far it is,
/// the طايو that counts, how many came, what they used (opens the log), and
/// what whoever runs it can do.
class FairHeader extends StatelessWidget {
  const FairHeader({
    super.key,
    required this.fair,
    required this.today,
    required this.came,
    required this.total,
    required this.used,
    required this.spends,
    required this.onLog,
    this.onEdit,
    this.onClose,
    this.onReopen,
  });

  final TayioFair fair;
  final DateTime today;
  final int came;

  /// How many children could come; null for an earlier year, when it isn't
  /// known any more.
  final int? total;
  final int used;
  final int spends;
  final VoidCallback onLog;

  /// Null when it can't be done now, or not by the reader.
  final VoidCallback? onEdit;
  final VoidCallback? onClose;
  final VoidCallback? onReopen;

  @override
  Widget build(BuildContext context) {
    final status = fair.statusOn(today);
    final day = fair.dayToShow(today);
    final others = [
      for (final d in fair.openDays)
        if (d != day) _short(d),
    ];
    final (headline, color) = switch (status) {
      FairStatus.open => (AppStrings.fairOpenToday, const Color(0xFF8BE5B1)),
      FairStatus.upcoming => (
          AppStrings.fairDaysLeft(fair.daysToOpen(today)),
          const Color(0xFFFFD27A)
        ),
      FairStatus.finished => (AppStrings.fairOver, Colors.white),
    };
    final total = this.total;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppGradients.navyHeader,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _DateLeaf(day: day),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: TextStyle(
                          fontSize: 19,
                          height: 1.4,
                          fontWeight: FontWeight.w900,
                          color: color),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      AppStrings.fairRangeLine(
                          _short(fair.startsOn), _short(fair.endsOn)),
                      style: const TextStyle(fontSize: 12.5, color: _soft),
                    ),
                    if (others.isNotEmpty)
                      Text(
                        AppStrings.fairAlsoOn(others.join(' و')),
                        style: const TextStyle(fontSize: 12.5, color: _soft),
                      ),
                  ],
                ),
              ),
            ],
          ),
          // Nothing to count before the first time it is held.
          if (status != FairStatus.upcoming || spends > 0) ...[
            const SizedBox(height: 14),
            if (total != null && total > 0) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: (came / total).clamp(0, 1).toDouble(),
                  minHeight: 7,
                  color: AppColors.gold,
                  backgroundColor: Colors.white.withValues(alpha: 0.18),
                ),
              ),
              const SizedBox(height: 10),
            ],
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _Fact(
                      value: total == null
                          ? '$came'
                          : AppStrings.fairCameOf(came, total),
                      label: AppStrings.fairBoxCame,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Fact(
                      value: AppStrings.fairUsedTotal(used),
                      label: AppStrings.fairSpendLog(spends),
                      onTap: onLog,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (onEdit != null || onClose != null || onReopen != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (onReopen != null)
                  _action(Icons.lock_open_rounded, AppStrings.fairReopen,
                      onReopen!),
                if (onEdit != null)
                  _action(Icons.edit_rounded, AppStrings.fairEdit, onEdit!),
                if (onEdit != null && onClose != null) const SizedBox(width: 8),
                if (onClose != null)
                  _action(
                      Icons.lock_rounded, AppStrings.fairCloseNow, onClose!),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _short(DateTime d) =>
      '${d.day} ${AppDateUtils.monthName(d.month)}';

  Widget _action(IconData icon, String label, VoidCallback onPressed) =>
      Expanded(
        child: OutlinedButton.icon(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(64, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            foregroundColor: Colors.white,
            side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
          ),
          icon: Icon(icon, size: 18),
          // One line on a narrow phone too.
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
        ),
      );
}

/// The Saturday as a leaf of a calendar.
class _DateLeaf extends StatelessWidget {
  const _DateLeaf({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppDateUtils.formatDayDate(day),
      excludeSemantics: true,
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(16),
        // A picture of a date: it keeps its size with large text.
        child: MediaQuery.withNoTextScaling(
          child: Column(
            children: [
              Container(
                width: 76,
                color: AppColors.gold,
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  AppDateUtils.monthName(day.month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.navyDark),
                ),
              ),
              Text(
                '${day.day}',
                style: const TextStyle(
                    fontSize: 28,
                    height: 1.35,
                    fontWeight: FontWeight.w900,
                    color: AppColors.navy),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  AppDateUtils.weekdayName(day),
                  style: const TextStyle(
                      fontSize: 12,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: AppColors.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A number over its name on the navy card.
class _Fact extends StatelessWidget {
  const _Fact({required this.value, required this.label, this.onTap});

  final String value;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    Widget line(String text, TextStyle style) =>
        FittedBox(fit: BoxFit.scaleDown, child: Text(text, style: style));
    return Material(
      color: Colors.white.withValues(alpha: onTap == null ? 0.08 : 0.16),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              line(
                value,
                const TextStyle(
                    fontSize: 17,
                    height: 1.4,
                    fontWeight: FontWeight.w900,
                    color: Colors.white),
              ),
              line(
                label,
                TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: onTap == null ? _soft : Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
