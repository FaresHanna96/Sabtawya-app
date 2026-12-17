import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/push_service.dart';
import '../../core/services/web_device_stub.dart'
    if (dart.library.js_interop) '../../core/services/web_device_web.dart';
import '../../core/theme/app_theme.dart';
import 'push_diagnostics_screen.dart';
import 'settings_row.dart';

/// The website's notifications row in الإعدادات, with its state. A tap asks
/// the browser when it was never asked; otherwise it opens a sheet with the
/// steps to allow them and the diagnostics. Hidden in the phone app, which
/// asks by itself.
class NotificationsTile extends StatelessWidget {
  const NotificationsTile({
    super.key,
    this.web = kIsWeb,
    this.permission,
    this.enable,
  });

  final bool web;
  final ValueListenable<PushPermission>? permission;
  final Future<void> Function()? enable;

  static List<String> get _steps {
    if (isIosBrowser) return AppStrings.notificationsStepsIos;
    if (isInstalledWebApp && defaultTargetPlatform == TargetPlatform.android) {
      return AppStrings.notificationsStepsInstalled;
    }
    return AppStrings.notificationsStepsBrowser;
  }

  void _openSheet(BuildContext context, PushPermission state) {
    showSettingsSheet(
      context,
      title: switch (state) {
        PushPermission.granted => AppStrings.notificationsOn,
        PushPermission.denied => AppStrings.notificationsBlockedTitle,
        _ => AppStrings.notificationsNoneTitle,
      },
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state == PushPermission.denied)
            for (final (i, step) in _steps.indexed) _Step(i + 1, step),
          if (state == PushPermission.unknown)
            const Text(
              AppStrings.notificationsNoneBody,
              style: TextStyle(fontSize: 14.5),
            ),
          const SizedBox(height: 8),
          PushDiagnosticsTile(
            web: web,
            onTap: () {
              Navigator.of(sheet).pop();
              PushDiagnosticsTile.open(context);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!web) return const SizedBox.shrink();
    final listen = permission ?? PushService.instance.permission;
    return ValueListenableBuilder<PushPermission>(
      valueListenable: listen,
      builder: (context, state, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SettingsRow(
            icon: state == PushPermission.granted
                ? Icons.notifications_active_rounded
                : Icons.notifications_off_rounded,
            color: AppColors.maroon,
            title: AppStrings.notificationsTitle,
            help: switch (state) {
              PushPermission.denied => AppStrings.notificationsHowTo,
              PushPermission.notAsked => AppStrings.notificationsTapToEnable,
              _ => null,
            },
            pill: switch (state) {
              PushPermission.granted => const SettingsPill(
                  AppStrings.notificationsPillOn,
                  color: AppColors.success,
                ),
              PushPermission.unknown =>
                const SettingsPill(AppStrings.notificationsPillNone),
              _ => const SettingsPill(
                  AppStrings.notificationsPillOff,
                  color: AppColors.danger,
                ),
            },
            onTap: () async {
              if (state != PushPermission.notAsked) {
                _openSheet(context, state);
                return;
              }
              await (enable ?? PushService.instance.enableFromTap)();
              if (context.mounted && listen.value == PushPermission.denied) {
                _openSheet(context, PushPermission.denied);
              }
            },
          ),
          const SettingsDivider(),
        ],
      ),
    );
  }
}

/// One numbered step.
class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: AppColors.navyTint,
              child: Text(
                '$number',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.navy,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 14.5))),
          ],
        ),
      );
}
