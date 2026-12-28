import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_widgets.dart';

/// One number in the card's bottom row, with a small line under its label
/// («40 أولاد · 40 بنات»).
class HomeTotal {
  const HomeTotal({
    this.value,
    this.text,
    required this.label,
    this.sub,
    this.icon,
  }) : assert(value != null || text != null);

  /// The number, or [text] when the cell says a word (a class name).
  final int? value;
  final String? text;
  final String label;
  final String? sub;

  /// Drawn on a small tinted disc beside the number; none draws just the text.
  final IconData? icon;
}

/// The top of a home page in one card: who is looking, a gold «سجّل الحضور»
/// button while a class still has to record, and the totals as one row of up
/// to three small tiles. How the last Saturday went is not here: the weekly
/// chart below says it, once.
class HomeStatusCard extends StatelessWidget {
  const HomeStatusCard({
    super.key,
    required this.name,
    this.yearName,
    this.totals = const [],
    this.onRecord,
  });

  final String name;
  final String? yearName;
  final List<HomeTotal> totals;

  /// Set while a class still has to record: shows «سجّل الحضور».
  final VoidCallback? onRecord;

  static const _soft = Color(0xFFDCE4F2);

  static (String, String) _greetingFor(int hour) {
    if (hour < 12) return ('صباح الخير', '☀️');
    if (hour < 18) return ('مساء النور', '🌤️');
    return ('مساء الخير', '🌙');
  }

  @override
  Widget build(BuildContext context) {
    final (greeting, emoji) = _greetingFor(DateTime.now().hour);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        gradient: AppGradients.navyHeader,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _who(greeting, emoji),
          if (onRecord != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: onRecord,
              icon: const Icon(Icons.edit_calendar_rounded, size: 18),
              label: const Text(AppStrings.homeRecordNow),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.navyDark,
                minimumSize: const Size.fromHeight(40),
                textStyle: const TextStyle(
                    fontFamily: AppTheme.fontFamily,
                    fontSize: 13,
                    fontWeight: FontWeight.w800),
              ),
            ),
          ],
          if (totals.isNotEmpty) ...[
            const SizedBox(height: 8),
            _totalsRow(),
          ],
        ],
      ),
    );
  }

  /// Logo beside two lines: the greeting with the year as a small pill at the
  /// end, then the name on a line of its own, so it is never cut by the pill
  /// (a long name wraps to a second line).
  Widget _who(String greeting, String emoji) => Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              shape: BoxShape.circle,
            ),
            child: const AppLogo(size: 28),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$greeting $emoji',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _soft,
                          fontSize: 12.5,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (yearName != null) _yearPill(),
                  ],
                ),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    height: 1.2,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ],
      );

  Widget _yearPill() => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        ),
        child: Text(
          yearName!,
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            color: _soft,
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  /// The totals as one soft strip split by thin dividers, not separate boxes.
  Widget _totalsRow() {
    final cells = totals.take(3).toList();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < cells.length; i++) ...[
              if (i > 0)
                Container(
                  width: 1,
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  color: Colors.white.withValues(alpha: 0.14),
                ),
              Expanded(child: _cell(cells[i])),
            ],
          ],
        ),
      ),
    );
  }

  /// One total: a big number, its label (with a tiny icon) under it, and the
  /// small line («39 أولاد • 40 بنات») shrunk to fit instead of cut.
  Widget _cell(HomeTotal t) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                t.text ?? '${t.value}',
                maxLines: 1,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  height: 1.1,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (t.icon != null) ...[
                    Icon(t.icon, size: 13, color: _soft),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    t.label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: _soft,
                      fontSize: 11.5,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (t.sub != null) ...[
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  t.sub!,
                  maxLines: 1,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.62),
                    fontSize: 10,
                    height: 1.15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
}
