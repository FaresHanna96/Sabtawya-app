import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';

/// A ring that fills with the share of children present.
class AttendanceRing extends StatelessWidget {
  const AttendanceRing({
    super.key,
    required this.present,
    required this.total,
    this.size = 28,
    this.color = AppColors.success,
    this.showPercent = false,
  });

  final int present;
  final int total;
  final double size;
  final Color color;

  /// The percent written inside (the header's large ring).
  final bool showPercent;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : present / total;
    final percent = '${(share * 100).round()}%';
    return Semantics(
      label: percent,
      excludeSemantics: true,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: share),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 400),
              curve: Curves.easeOutCubic,
              builder: (_, value, __) => CircularProgressIndicator(
                value: value,
                strokeWidth: size > 40 ? 5 : 4,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: color.withValues(alpha: 0.16),
              ),
            ),
            if (showPercent)
              Padding(
                padding: const EdgeInsets.all(9),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    percent,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.readable(color),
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

/// The ring, «حضر 8 من 13» over the status, and the ⋮ menu.
class AttendanceSummary extends StatelessWidget {
  const AttendanceSummary({
    super.key,
    required this.present,
    required this.recorded,
    required this.total,
    this.trailing,
  });

  final int present;
  final int recorded;
  final int total;
  final Widget? trailing;

  /// The status words and colour for [recorded] out of [total].
  static (String, Color) status(int recorded, int total) => recorded == 0
      ? (AppStrings.notTakenYet, AppColors.warning)
      : recorded < total
          ? (AppStrings.partlyTaken, AppColors.coral)
          : (AppStrings.takenDone, AppColors.success);

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : present / total;
    final (statusText, statusColor) = status(recorded, total);
    // Green from three quarters, gold from half, coral below: the ring says
    // how the day is going before the number is read.
    final ringColor = total == 0 || recorded == 0
        ? AppColors.muted
        : ratio >= 0.75
            ? AppColors.success
            : ratio >= 0.5
                ? AppColors.gold
                : AppColors.coral;
    final statusIcon = recorded == 0
        ? Icons.hourglass_empty_rounded
        : recorded < total
            ? Icons.timelapse_rounded
            : Icons.check_circle_rounded;
    final count = Text.rich(
      TextSpan(
        style: const TextStyle(fontSize: 14, color: AppColors.muted),
        children: [
          const TextSpan(text: '${AppStrings.presentOf} '),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: present.toDouble()),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Text(
                '${v.round()}',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ),
          ),
          TextSpan(text: ' ${AppStrings.ofWord} $total'),
        ],
      ),
    );
    return Row(
      children: [
        AttendanceRing(
          present: present,
          total: total,
          size: 52,
          color: ringColor,
          showPercent: true,
        ),
        const SizedBox(width: 12),
        // Shrinks rather than overflows on a narrow phone.
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(fit: BoxFit.scaleDown, child: count),
              Row(
                children: [
                  Icon(statusIcon,
                      size: 14, color: AppColors.readable(statusColor)),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      statusText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.readable(statusColor),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Which children the sheet lists, by whether any activity is ticked.
enum AttendancePresence {
  all(AppStrings.all),
  attended(AppStrings.attendedChip),
  absent(AppStrings.notAttendedChip);

  const AttendancePresence(this.label);

  final String label;
}

/// «الكل / حضر / ما حضرش» as one pill, each with how many it lists; the
/// highlight slides to the chosen one.
class AttendancePresenceBar extends StatelessWidget {
  const AttendancePresenceBar({
    super.key,
    required this.value,
    required this.counts,
    required this.onChanged,
  });

  final AttendancePresence value;
  final Map<AttendancePresence, int> counts;
  final ValueChanged<AttendancePresence> onChanged;

  @override
  Widget build(BuildContext context) {
    const all = AttendancePresence.values;
    // -1 is the first segment's side, 1 the last's (mirrored in Arabic).
    final side = value.index * 2 / (all.length - 1) - 1;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: AlignmentDirectional(side, 0),
              duration: reduceMotion(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / all.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(23),
                  ),
                ),
              ),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: Row(
              children: [for (final p in all) Expanded(child: _segment(p))],
            ),
          ),
        ],
      ),
    );
  }

  Widget _segment(AttendancePresence p) {
    final on = p == value;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: ValueKey('presence-${p.name}'),
        borderRadius: BorderRadius.circular(23),
        onTap: () => onChanged(p),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${p.label}  ${counts[p] ?? 0}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: on ? Colors.white : AppColors.navy,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing «إجراءات» offers.
class AttendanceAction {
  const AttendanceAction({
    required this.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Key key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// The floating «إجراءات» button: open, its actions rise above it and the plus
/// turns into a close mark.
class AttendanceActions extends StatelessWidget {
  const AttendanceActions({
    super.key,
    required this.open,
    required this.mini,
    required this.actions,
    required this.onOpenChanged,
  });

  final bool open;

  /// A small round button, when it sits above «حفظ الحضور».
  final bool mini;
  final List<AttendanceAction> actions;
  final ValueChanged<bool> onOpenChanged;

  @override
  Widget build(BuildContext context) {
    final still = reduceMotion(context);
    final icon = AnimatedRotation(
      // An eighth of a turn makes the plus a cross.
      turns: open ? 0.125 : 0,
      duration: still ? Duration.zero : const Duration(milliseconds: 200),
      child: const Icon(Icons.add_rounded),
    );
    void toggle() => onOpenChanged(!open);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (open)
          for (var i = 0; i < actions.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              // The one nearest the button arrives first.
              child: _rise(
                still,
                actions.length - 1 - i,
                FloatingActionButton.extended(
                  key: actions[i].key,
                  heroTag: null,
                  backgroundColor: AppColors.card,
                  foregroundColor: AppColors.navy,
                  onPressed: () {
                    onOpenChanged(false);
                    actions[i].onTap();
                  },
                  icon: Icon(actions[i].icon),
                  label: Text(actions[i].label),
                ),
              ),
            ),
        if (mini)
          FloatingActionButton.small(
            key: const ValueKey('attendanceActions'),
            heroTag: null,
            tooltip: AppStrings.sheetActions,
            onPressed: toggle,
            child: icon,
          )
        else
          FloatingActionButton.extended(
            key: const ValueKey('attendanceActions'),
            heroTag: null,
            tooltip: AppStrings.sheetActions,
            onPressed: toggle,
            icon: icon,
            label: const Text(AppStrings.sheetActions),
          ),
      ],
    );
  }

  Widget _rise(bool still, int order, Widget child) {
    if (still) return child;
    final delay = 40 * order;
    final total = 180 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (_, t, child) => Opacity(
        opacity: t,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
