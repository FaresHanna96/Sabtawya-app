import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../data/models/tayio_fair.dart';

const _soft = Color(0xCCFFFFFF);

/// The top of a معرض's page, kept short so the children show at once: where it
/// stands and its Saturday, the طايو that counts, how many came, and what
/// whoever runs it can do.
class FairHeader extends StatelessWidget {
  const FairHeader({
    super.key,
    required this.fair,
    required this.today,
    required this.came,
    required this.total,
    required this.spends,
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
  final int spends;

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
    final small = [
      AppStrings.fairRangeLine(_short(fair.startsOn), _short(fair.endsOn)),
      if (others.isNotEmpty) AppStrings.fairAlsoOn(others.join(' و')),
    ].join(' · ');
    final hasActions = onEdit != null || onClose != null || onReopen != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        gradient: AppGradients.navyHeader,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // «● مفتوح النهارده بس · السبت 19 ديسمبر»
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(headline,
                        style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w900,
                            color: color)),
                    Text(
                      '${AppDateUtils.weekdayName(day)} ${_short(day)}',
                      style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(small, style: const TextStyle(fontSize: 12, color: _soft)),
          // Nothing to count before the first time it is held.
          if (status != FairStatus.upcoming || spends > 0) ...[
            const SizedBox(height: 10),
            _Fact(
              label: AppStrings.fairBoxCame,
              value:
                  total == null ? '$came' : AppStrings.fairCameOf(came, total),
            ),
          ],
          if (hasActions) ...[
            const SizedBox(height: 4),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 4,
              children: [
                if (onReopen != null)
                  _action(Icons.lock_open_rounded, AppStrings.fairReopen,
                      onReopen!),
                if (onEdit != null)
                  _action(Icons.edit_rounded, AppStrings.fairEdit, onEdit!),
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
      TextButton.icon(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(44, 40),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
}

/// A name and its number, side by side on the navy card.
class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          children: [
            Text(label, style: const TextStyle(fontSize: 12.5, color: _soft)),
            const SizedBox(width: 6),
            Text(value,
                style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white)),
          ],
        ),
      ),
    );
  }
}
