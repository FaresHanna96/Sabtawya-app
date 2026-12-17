import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// The title and help styles of every settings row.
const settingsTitleStyle =
    TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.5);
const settingsHelpStyle =
    TextStyle(fontSize: 12.5, height: 1.5, color: AppColors.muted);

/// The coloured icon badge shared by every settings row.
class SettingsIcon extends StatelessWidget {
  const SettingsIcon(this.icon, this.color, {super.key});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 21, color: AppColors.readable(color)),
      );
}

/// One settings row: icon, title, a short help text, and what the row says at
/// its end. An arrow shows only when a tap opens something.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    this.help,
    this.pill,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String? help;
  final SettingsPill? pill;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final end = [
      if (pill != null) pill!,
      if (onTap != null)
        const Icon(AppIcons.forward, size: 20, color: AppColors.muted),
    ];
    return ListTile(
      leading: SettingsIcon(icon, color),
      title: Text(title, style: settingsTitleStyle),
      subtitle: help == null ? null : Text(help!, style: settingsHelpStyle),
      trailing: end.isEmpty
          ? null
          : Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: end),
      onTap: onTap,
    );
  }
}

/// A short state at the end of a row: «شغّالة», «مقفولة»…
class SettingsPill extends StatelessWidget {
  const SettingsPill(this.text, {super.key, this.color = AppColors.muted});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: statusTint(color),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.readable(color),
          ),
        ),
      );
}

/// The line between two rows of a [SettingsGroup].
class SettingsDivider extends StatelessWidget {
  const SettingsDivider({super.key});

  @override
  Widget build(BuildContext context) =>
      const Divider(height: 1, indent: 14, endIndent: 14);
}

/// Rows in one white card, under their title when they have one. The caller
/// places each [SettingsDivider], as some rows hide themselves.
class SettingsGroup extends StatelessWidget {
  const SettingsGroup({super.key, this.title, required this.children});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Semantics(
              header: true,
              child: Text(
                title!,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
            ),
          ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: ListTileTheme.merge(
            contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            horizontalTitleGap: 12,
            minVerticalPadding: 10,
            minTileHeight: 60,
            child: Column(children: children),
          ),
        ),
      ],
    );
  }
}

/// A sheet opened from a settings row: its title, then its content.
Future<void> showSettingsSheet(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) =>
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
              const SizedBox(height: 10),
              Builder(builder: builder),
            ],
          ),
        ),
      ),
    );
