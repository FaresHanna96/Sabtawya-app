import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/class_filter_chips.dart';
import '../../data/models/announcement.dart';
import '../../data/models/profile.dart';

/// The icon each audience is shown with, when choosing and in the sent list.
IconData audienceIcon(AnnouncementAudience audience) => switch (audience) {
      AnnouncementAudience.all => Icons.groups_rounded,
      AnnouncementAudience.servants => Icons.diversity_3_rounded,
      AnnouncementAudience.general => Icons.public_rounded,
      AnnouncementAudience.boys => Icons.man_rounded,
      AnnouncementAudience.girls => Icons.woman_rounded,
      AnnouncementAudience.classes => Icons.class_rounded,
      AnnouncementAudience.people => Icons.person_search_rounded,
    };

/// «يوصل لمين؟»: one audience per row; the chosen one opens its own control
/// under it (the general servants switch, the classes, or the names).
class AudienceSelector extends StatelessWidget {
  const AudienceSelector({
    super.key,
    required this.audience,
    required this.onAudience,
    required this.includeGeneral,
    required this.onIncludeGeneral,
    required this.classes,
    required this.classIds,
    required this.onToggleClass,
    required this.people,
    required this.onRemovePerson,
    required this.onPickPeople,
  });

  final AnnouncementAudience audience;
  final ValueChanged<AnnouncementAudience> onAudience;

  /// General servants too (boys / girls only).
  final bool includeGeneral;
  final ValueChanged<bool> onIncludeGeneral;

  final List<ClassFilterOption> classes;
  final Set<String> classIds;
  final ValueChanged<String> onToggleClass;

  /// The servants chosen by name.
  final List<Profile> people;
  final ValueChanged<String> onRemovePerson;
  final VoidCallback onPickPeople;

  Widget? _controlFor(AnnouncementAudience a) {
    if (a.isByGender) {
      return SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: const Text(AppStrings.includeGeneral),
        value: includeGeneral,
        onChanged: onIncludeGeneral,
      );
    }
    if (a == AnnouncementAudience.classes) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: ClassFilterGrid(
          classes: classes,
          selectedIds: classIds,
          showAll: false,
          onToggle: (id) {
            if (id != null) onToggleClass(id);
          },
        ),
      );
    }
    if (a == AnnouncementAudience.people) {
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final p in people)
            InputChip(
              label: Text(p.fullName),
              onDeleted: () => onRemovePerson(p.id),
            ),
          ActionChip(
            avatar: const Icon(Icons.person_search_rounded, size: 18),
            label: const Text(AppStrings.pickPeople),
            onPressed: onPickPeople,
          ),
        ],
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return RadioGroup<AnnouncementAudience>(
      groupValue: audience,
      onChanged: (a) {
        if (a != null) onAudience(a);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final a in AnnouncementAudience.values)
            _AudienceRow(
              audience: a,
              selected: a == audience,
              onTap: () => onAudience(a),
              control: a == audience ? _controlFor(a) : null,
            ),
        ],
      ),
    );
  }
}

class _AudienceRow extends StatelessWidget {
  const _AudienceRow({
    required this.audience,
    required this.selected,
    required this.onTap,
    this.control,
  });

  final AnnouncementAudience audience;
  final bool selected;
  final VoidCallback onTap;
  final Widget? control;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(12));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? AppColors.oliveTint : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: AppColors.navy.withValues(alpha: selected ? 0.45 : 0.12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 6, 12, 6),
                child: Row(
                  children: [
                    Radio<AnnouncementAudience>(value: audience),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            audience.label,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navy,
                            ),
                          ),
                          Text(
                            audience.hint,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(audienceIcon(audience),
                        size: 20, color: AppColors.muted),
                  ],
                ),
              ),
            ),
            if (control != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: control,
              ),
          ],
        ),
      ),
    );
  }
}
