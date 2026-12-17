import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/class_health.dart';

/// How a class's health is coloured, worded and drawn. The list that used to
/// live here is gone: the class page and the classes tab draw their own rows.
abstract final class ClassHealthSection {
  static Color colorOf(HealthLevel level) => switch (level) {
        HealthLevel.red => AppColors.danger,
        HealthLevel.amber => AppColors.warning,
        HealthLevel.green => AppColors.success,
      };

  static String labelOf(HealthLevel level) => switch (level) {
        HealthLevel.red => AppStrings.healthNeedsSupport,
        HealthLevel.amber => AppStrings.healthToFollow,
        HealthLevel.green => AppStrings.healthGood,
      };

  static IconData areaIcon(HealthArea area) => switch (area) {
        HealthArea.servants => Icons.person_off_outlined,
        HealthArea.attendance => Icons.fact_check_outlined,
        HealthArea.late => Icons.schedule_rounded,
        HealthArea.prep => Icons.menu_book_outlined,
        HealthArea.followUp => Icons.phone_in_talk_outlined,
        HealthArea.presence => Icons.groups_outlined,
      };
}

/// A class's whole picture: what to look at, then each measure as a bar, and
/// its page. In a sheet on tap, or straight in «متابعة فصلي» for a servant
/// with one class.
class ClassHealthDetail extends StatelessWidget {
  const ClassHealthDetail({
    super.key,
    required this.health,
    this.onOpenClass,
    this.inClass = false,
  });

  /// On the class's own page: the name and counts are already in its header,
  /// so the card opens with the verdict in big words instead.
  final bool inClass;

  final ClassHealth health;

  /// «فتح الفصل»; null hides it (the class is already the next sub-tab).
  final VoidCallback? onOpenClass;

  @override
  Widget build(BuildContext context) {
    final c = health;
    final color = ClassHealthSection.colorOf(c.level);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (inClass)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: statusTint(color),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(HealthLevelIcon.of(c.level), color: color, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    ClassHealthSection.labelOf(c.level),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.readable(color),
                    ),
                  ),
                ),
                if (c.score != null)
                  Text(
                    '${c.score}%',
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.readable(color),
                    ),
                  ),
              ],
            ),
          )
        else ...[
          Row(
            children: [
              Icon(Icons.circle, size: 12, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  c.className,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                c.score == null
                    ? ClassHealthSection.labelOf(c.level)
                    : '${c.score}% • ${ClassHealthSection.labelOf(c.level)}',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.readable(color)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${AppStrings.healthServants}: ${c.servantsCount} • '
            '${AppStrings.healthChildren}: ${c.activeChildren}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ],
        const SizedBox(height: 12),
        for (final r in c.reasons)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Icon(ClassHealthSection.areaIcon(r.area),
                    size: 16, color: ClassHealthSection.colorOf(r.level)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(r.text, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
        if (c.reasons.isNotEmpty && !inClass) const Divider(height: 24),
        // On the class page the verdict and reasons are enough at a glance;
        // the four measures open under «التفاصيل».
        if (inClass)
          _Fold(children: _bars(c))
        else ...[
          const Text(
            AppStrings.healthFrom,
            style: TextStyle(fontSize: 13, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          ..._bars(c),
        ],
        if (onOpenClass != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onOpenClass,
            icon: const Icon(Icons.class_outlined, size: 18),
            label: const Text(AppStrings.openClass),
          ),
        ],
      ],
    );
  }

  List<Widget> _bars(ClassHealth c) => [
        _Bar(
          label: AppStrings.healthPresent,
          value: c.childrenAttendance == null
              ? '—'
              : '${c.childrenAttendance!.toStringAsFixed(0)}%',
          share:
              c.childrenAttendance == null ? null : c.childrenAttendance! / 100,
          good: ClassHealth.scoreGreen / 100,
        ),
        _Bar(
          label: AppStrings.healthTaken,
          value: AppStrings.outOf(c.taken, c.held),
          share: ClassHealth.share(c.taken, c.held),
          good: ClassHealth.takenAmber,
        ),
        _Bar(
          label: AppStrings.healthPrep,
          value: c.prepExpected == 0
              ? '—'
              : AppStrings.outOf(c.prepSubmitted, c.prepExpected),
          share: ClassHealth.share(c.prepSubmitted, c.prepExpected),
          good: ClassHealth.prepAmber,
        ),
        _Bar(
          label: AppStrings.healthFollowUp,
          value: c.absent2plus == 0
              ? AppStrings.healthNoAbsent
              : AppStrings.outOf(c.absentFollowed, c.absent2plus),
          share: c.absent2plus == 0
              ? 1
              : ClassHealth.share(c.absentFollowed, c.absent2plus),
          good: 1,
        ),
      ];
}

/// «التفاصيل»: a quiet toggle that opens [children] under it, and closes
/// them again.
class _Fold extends StatefulWidget {
  const _Fold({required this.children});

  final List<Widget> children;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSize(
          duration: Duration(milliseconds: still ? 0 : 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: widget.children,
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _open = !_open),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.navy,
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 6),
            ),
            icon: AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: Duration(milliseconds: still ? 0 : 200),
              child: const Icon(Icons.expand_more_rounded, size: 20),
            ),
            label: Text(
              _open ? AppStrings.hideDetails : AppStrings.showDetails,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}

/// "التحضير المرفوع   6 من 14" over a thin bar, green at or above [good].
class _Bar extends StatelessWidget {
  const _Bar({
    required this.label,
    required this.value,
    required this.share,
    required this.good,
  });

  final String label;
  final String value;

  /// 0..1; null when there is nothing to measure yet.
  final double? share;
  final double good;

  @override
  Widget build(BuildContext context) {
    final s = share;
    final color = s == null
        ? AppColors.muted
        : s >= good
            ? AppColors.success
            : s >= good * 0.6
                ? AppColors.warning
                : AppColors.danger;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13)),
              ),
              Text(
                value,
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: s ?? 0,
              minHeight: 5,
              color: color,
              backgroundColor: color.withValues(alpha: 0.12),
            ),
          ),
        ],
      ),
    );
  }
}

/// A face for each health level, so the colour is not the only signal.
class HealthLevelIcon {
  const HealthLevelIcon._();

  static IconData of(HealthLevel level) => switch (level) {
        HealthLevel.green => Icons.sentiment_satisfied_alt_rounded,
        HealthLevel.amber => Icons.visibility_outlined,
        HealthLevel.red => Icons.volunteer_activism_outlined,
      };
}
