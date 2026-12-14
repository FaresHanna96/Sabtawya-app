import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';

/// The thin bar that fills with the share of children present.
class AttendanceBar extends StatelessWidget {
  const AttendanceBar({
    super.key,
    required this.present,
    required this.total,
    this.color = AppColors.success,
  });

  final int present;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(3),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: total == 0 ? 0.0 : present / total),
        duration: reduceMotion(context)
            ? Duration.zero
            : const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        builder: (_, v, __) => LinearProgressIndicator(
          value: v,
          minHeight: 5,
          backgroundColor: AppColors.navy.withValues(alpha: 0.07),
          valueColor: AlwaysStoppedAnimation(color),
        ),
      ),
    );
  }
}

/// «حضر 8 من 13» and the status over a thin bar.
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
    // Green from three quarters, gold from half, coral below: the bar says
    // how the day is going before the number is read.
    final barColor = total == 0 || recorded == 0
        ? AppColors.muted
        : ratio >= 0.75
            ? AppColors.success
            : ratio >= 0.5
                ? AppColors.gold
                : AppColors.coral;
    final countDuration = reduceMotion(context)
        ? Duration.zero
        : const Duration(milliseconds: 350);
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
              duration: countDuration,
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => Text(
                '${v.round()}',
                style: const TextStyle(
                  fontSize: 20,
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            // The status drops under the count on a narrow phone.
            Expanded(
              child: Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: count),
                  Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.readable(statusColor),
                    ),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 2),
        AttendanceBar(present: present, total: total, color: barColor),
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
    this.notStarted = false,
  });

  final AttendancePresence value;
  final Map<AttendancePresence, int> counts;
  final ValueChanged<AttendancePresence> onChanged;

  /// Nothing saved or ticked on the sheet yet: the children are not absent,
  /// just not marked, so the last segment says «لسه» instead of «ما حضرش».
  final bool notStarted;

  String _label(AttendancePresence p) =>
      notStarted && p == AttendancePresence.absent
          ? AppStrings.notMarkedYetChip
          : p.label;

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
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(23),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.navy.withValues(alpha: 0.14),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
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
          constraints: const BoxConstraints(minHeight: 34),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Center(
              heightFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${_label(p)}  ${counts[p] ?? 0}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: on ? AppColors.navy : AppColors.muted,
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

/// One thing «اختصارات» offers.
class AttendanceAction {
  const AttendanceAction({
    required this.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.enabled = true,
    this.danger = false,
  });

  final Key key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool enabled;
  final bool danger;
}

/// The bar fixed under the list, «اختصارات» and «حفظ الحضور»: it covers no
/// child.
class AttendanceDock extends StatelessWidget {
  const AttendanceDock({
    super.key,
    required this.actions,
    required this.showSave,
    this.onSave,
    this.note,
  });

  final List<AttendanceAction> actions;

  /// Off for who may not write this sheet.
  final bool showSave;

  /// Null while there is nothing to save.
  final VoidCallback? onSave;

  /// Lines to read under the choices (the recorded count and points).
  final String? note;

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<AttendanceAction>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final a in actions)
                ListTile(
                  key: a.key,
                  enabled: a.enabled,
                  leading: Icon(a.icon),
                  title: Text(a.label),
                  iconColor: a.danger ? AppColors.danger : AppColors.navy,
                  textColor: a.danger ? AppColors.danger : null,
                  onTap: () => Navigator.of(sheet).pop(a),
                ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Text(
                    note!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    picked?.onTap();
  }

  @override
  Widget build(BuildContext context) {
    const toggle = ValueKey('attendanceActions');
    const height = Size(52, 52);
    return Material(
      color: AppColors.card,
      elevation: 6,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              if (!showSave)
                Expanded(
                  child: OutlinedButton.icon(
                    key: toggle,
                    style: OutlinedButton.styleFrom(minimumSize: height),
                    onPressed: () => _open(context),
                    icon: const Icon(Icons.more_horiz_rounded),
                    label: const Text(AppStrings.sheetActions),
                  ),
                )
              else ...[
                if (actions.isNotEmpty) ...[
                  IconButton.outlined(
                    key: toggle,
                    tooltip: AppStrings.sheetActions,
                    style: IconButton.styleFrom(fixedSize: height),
                    onPressed: () => _open(context),
                    icon: const Icon(Icons.more_horiz_rounded),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: height),
                    onPressed: onSave,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text(AppStrings.saveAttendance),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Colour spreading from the middle of a pill: [progress] 0 shows none of it,
/// 1 covers it to the corners.
class AttendanceRipple extends CustomPainter {
  const AttendanceRipple({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final area = Offset.zero & size;
    canvas.clipRRect(
      RRect.fromRectAndRadius(area, Radius.circular(size.height / 2)),
    );
    // Half the diagonal reaches the corners.
    final full = area.bottomRight.distance / 2;
    canvas.drawCircle(area.center, full * progress, Paint()..color = color);
  }

  @override
  bool shouldRepaint(AttendanceRipple old) =>
      old.progress != progress || old.color != color;
}
