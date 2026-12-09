import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/whatsapp.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/whatsapp_icon.dart';
import '../../data/models/child.dart';
import 'asked_log.dart';
import 'ask_family.dart';
import 'missing_info.dart';

/// The pieces «بيانات ناقصة» shows inside «متابعة المخدومين».

/// "اكتمل 12 من 20": how far the filled-in part is, as a bar.
class MissingProgress extends StatelessWidget {
  const MissingProgress({
    super.key,
    required this.field,
    required this.total,
    required this.missing,
  });

  final MissingField? field;
  final int total;
  final int missing;

  @override
  Widget build(BuildContext context) {
    final done = total - missing;
    final ratio = total == 0 ? 1.0 : done / total;
    final color = ratio >= 0.9
        ? AppColors.success
        : ratio >= 0.6
            ? AppColors.warning
            : AppColors.danger;
    return SectionCard(
      icon: Icons.rule_rounded,
      title: field == null
          ? AppStrings.missingProgressAll
          : AppStrings.missingProgressField(field!.label),
      accent: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                AppStrings.missingCount(missing),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: missing == 0 ? AppColors.success : color,
                ),
              ),
              const Spacer(),
              Text(
                AppStrings.missingDoneOf(done, total),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              color: color,
              backgroundColor: color.withValues(alpha: 0.15),
            ),
          ),
        ],
      ),
    );
  }
}

/// What to look for: anything, or one field, each with how many children miss it.
class MissingFieldChips extends StatelessWidget {
  const MissingFieldChips({
    super.key,
    required this.counts,
    required this.anyMissing,
    required this.selected,
    required this.onSelected,
  });

  final Map<MissingField, int> counts;
  final int anyMissing;
  final MissingField? selected;
  final ValueChanged<MissingField?> onSelected;

  @override
  Widget build(BuildContext context) {
    // One row that scrolls sideways: seven wrapped chips took half the screen.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          FieldChip(
            label: AppStrings.missingAny,
            count: anyMissing,
            isSelected: selected == null,
            onTap: () => onSelected(null),
          ),
          for (final f in MissingField.values) ...[
            const SizedBox(width: 8),
            FieldChip(
              label: f.label,
              count: counts[f] ?? 0,
              icon: f.icon,
              isSelected: selected == f,
              onTap: () => onSelected(f),
            ),
          ],
        ],
      ),
    );
  }
}

/// One filter: its icon and name, and a small badge with how many children
/// miss it. A filter with nothing missing is quieter and shows a tick instead
/// of "0", so the eye goes to what still needs work.
@visibleForTesting
class FieldChip extends StatelessWidget {
  const FieldChip({
    super.key,
    required this.label,
    required this.count,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final int count;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final done = count == 0;
    final fg = isSelected ? Colors.white : AppColors.navy;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '$label, $count',
      child: Opacity(
        opacity: done && !isSelected ? 0.6 : 1,
        child: Material(
          color: isSelected ? AppColors.navy : AppColors.card,
          shape: StadiumBorder(
            side: BorderSide(
              color: isSelected
                  ? AppColors.navy
                  : AppColors.navy.withValues(alpha: 0.15),
            ),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: const StadiumBorder(),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    constraints:
                        const BoxConstraints(minWidth: 24, minHeight: 22),
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? Colors.white.withValues(alpha: 0.22)
                          : done
                              ? AppColors.success.withValues(alpha: 0.14)
                              : AppColors.coral.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: done
                        ? Icon(
                            Icons.check_rounded,
                            size: 14,
                            color:
                                isSelected ? Colors.white : AppColors.success,
                          )
                        : Text(
                            '$count',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color:
                                  isSelected ? Colors.white : AppColors.coral,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One child with what is missing from the record, and a way to ask for it.
@visibleForTesting
class MissingInfoTile extends StatelessWidget {
  const MissingInfoTile({
    super.key,
    required this.child,
    required this.servantName,
    required this.onTap,
    this.askedAt,
    this.onAsked,
  });

  final Child child;
  final String servantName;
  final VoidCallback onTap;

  /// When this family was last asked (on this phone); null when never.
  final DateTime? askedAt;

  /// Called after WhatsApp was opened, so the list can show it.
  final VoidCallback? onAsked;

  @override
  Widget build(BuildContext context) {
    final missing = MissingInfo.of(child);
    final number = WhatsApp.numberFor(child);
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 6, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.fullName,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final f in missing)
                          _GapChip(
                            label: f.label,
                            // The birthday is the one that matters most.
                            strong: f == MissingField.birthDate,
                          ),
                      ],
                    ),
                    if (askedAt != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.done_all_rounded,
                              size: 14, color: AppColors.success),
                          const SizedBox(width: 4),
                          Text(
                            AppStrings.askedAlready(
                              AskedLog.daysAgo(askedAt, DateTime.now())!,
                            ),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (number != null)
                IconButton(
                  tooltip: AppStrings.missingAskFamily,
                  icon: const WhatsAppIcon(size: 24),
                  onPressed: () async {
                    final opened = await askFamilyOnWhatsApp(
                      context,
                      child,
                      servantName: servantName,
                    );
                    if (opened) onAsked?.call();
                  },
                ),
              const Icon(AppIcons.forward, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _GapChip extends StatelessWidget {
  const _GapChip({required this.label, required this.strong});

  final String label;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final color = strong ? AppColors.danger : AppColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: strong ? 0.12 : 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          color: AppColors.readable(color),
        ),
      ),
    );
  }
}
