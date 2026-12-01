import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/models/profile.dart';
import '../../data/repositories/servant_repository.dart';
import '../notifications/notifications_screen.dart' show notificationLook;

/// A خادم's extra rights, in a sheet of its own over the servants list.
/// True when something was saved.
Future<bool> showServantPermissionsSheet(
  BuildContext context, {
  required Profile servant,
  required ServantRepository repository,
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _PermissionsSheet(
      servant: servant,
      repository: repository,
    ),
  );
  return saved ?? false;
}

class _PermissionsSheet extends StatefulWidget {
  const _PermissionsSheet({required this.servant, required this.repository});

  final Profile servant;
  final ServantRepository repository;

  @override
  State<_PermissionsSheet> createState() => _PermissionsSheetState();
}

class _PermissionsSheetState extends State<_PermissionsSheet> {
  late Set<ServantPermission> _selected = widget.servant.permissions;
  bool _saving = false;

  bool get _changed => !setEquals(_selected, widget.servant.permissions);

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await Ui.runGuarded(
      context,
      () => widget.repository.savePermissions(widget.servant.id, _selected),
      successMessage: AppStrings.saved,
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            widget.servant.fullName,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.navy,
            ),
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            child: ServantPermissionsCard(
              selected: _selected,
              onChanged: (next) => setState(() => _selected = next),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                AppStrings.permissionsNotice,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _changed && !_saving ? _save : null,
                icon: const Icon(Icons.check_rounded),
                label: const Text(AppStrings.save),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The switches, grouped, each with the icon its notice carries.
class ServantPermissionsCard extends StatelessWidget {
  const ServantPermissionsCard({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final Set<ServantPermission> selected;
  final ValueChanged<Set<ServantPermission>> onChanged;

  @override
  Widget build(BuildContext context) {
    bool classes(ServantPermission p) =>
        p == ServantPermission.viewAllClasses || p.needsViewAll;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.permissionsCount(
                      selected.length, ServantPermission.values.length),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
              ),
              // Keeps the row's height when there is nothing to clear.
              SizedBox(
                height: 40,
                child: selected.isEmpty
                    ? null
                    : TextButton(
                        onPressed: () => onChanged(<ServantPermission>{}),
                        child: const Text(AppStrings.permissionsClear),
                      ),
              ),
            ],
          ),
          _title(AppStrings.permissionsGroupClasses),
          for (final p in ServantPermission.values)
            if (classes(p)) _tile(p),
          _title(AppStrings.permissionsGroupService),
          for (final p in ServantPermission.values)
            if (!classes(p)) _tile(p),
        ],
      ),
    );
  }

  Widget _title(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: AppColors.navy,
          ),
        ),
      );

  Widget _tile(ServantPermission p) {
    final (icon, color) = notificationLook('permission_${p.wire}');
    final on = selected.contains(p);
    final opensViewAll = p.needsViewAll &&
        !selected.contains(ServantPermission.viewAllClasses);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? color.withValues(alpha: 0.10) : Colors.transparent,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: on
                ? color.withValues(alpha: 0.6)
                : AppColors.navy.withValues(alpha: 0.12),
          ),
        ),
        child: SwitchListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 8),
          secondary: CircleAvatar(
            radius: 19,
            backgroundColor: color.withValues(alpha: 0.16),
            child: Icon(icon, size: 20, color: AppColors.readable(color)),
          ),
          title: Text(
            p.label,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.hint, style: const TextStyle(fontSize: 12)),
              if (opensViewAll)
                const Text(
                  AppStrings.permissionOpensViewAll,
                  style: TextStyle(fontSize: 11.5, color: AppColors.skyText),
                ),
            ],
          ),
          value: on,
          onChanged: (next) => onChanged(togglePermission(selected, p, next)),
        ),
      ),
    );
  }
}
