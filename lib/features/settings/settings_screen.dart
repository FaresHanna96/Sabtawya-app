import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/sync_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_date_utils.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/motion.dart';
import '../../core/utils/avatar_initial.dart';
import '../../state/session_controller.dart';
import '../auth/change_password_screen.dart';
import '../profile/my_profile_screen.dart';
import 'absence_alert_tile.dart';
import 'caller_id_tile.dart';
import 'notifications_tile.dart';
import 'settings_row.dart';
import 'web_app_tiles.dart';

/// Asks first (warning about changes still waiting to sync), then signs out.
/// Shared by Settings and the profile header on المزيد.
Future<void> confirmLogout(BuildContext context) async {
  final waiting = context.read<SyncService>().pendingCount;
  final confirmed = await Ui.confirm(
    context,
    title: AppStrings.logout,
    message: waiting > 0
        ? AppStrings.confirmLogoutPending(waiting)
        : AppStrings.confirmLogout,
    confirmLabel: AppStrings.logout,
    destructive: true,
  );
  if (!confirmed || !context.mounted) return;
  await context.read<SessionController>().signOut();
}

/// Settings in clear groups: the profile on top, then notifications and calls,
/// sign-in and security, the app, the admin's own group, and logout alone at
/// the bottom where it is not tapped by mistake.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static void _push(BuildContext context, Widget screen) =>
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => screen),
      );

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final profile = session.profile;
    final year = session.currentYear;
    final name = profile?.fullName ?? session.displayName;
    final email = profile?.email;

    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.settingsTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: staggerAll([
            _ProfileCard(
              name: name,
              role: profile?.roleLabel,
              email: email,
              onTap: () => _push(context, const MyProfileScreen()),
            ),
            const SettingsGroup(
              title: kIsWeb
                  ? AppStrings.notificationsAndCallsGroup
                  : AppStrings.callsGroup,
              children: [NotificationsTile(), CallerIdTile()],
            ),
            SettingsGroup(title: AppStrings.securityGroup, children: [
              SettingsRow(
                icon: Icons.key_rounded,
                color: AppColors.gold,
                title: AppStrings.changePassword,
                onTap: () => _push(context, const ChangePasswordScreen()),
              ),
              const SecurityGroup(),
            ]),
            const InstallTile(title: AppStrings.moreApp),
            if (session.isAdmin)
              SettingsGroup(title: AppStrings.adminGroup, children: [
                const AbsenceAlertRow(),
                if (year != null) ...[
                  const SettingsDivider(),
                  SettingsRow(
                    icon: Icons.calendar_month_rounded,
                    color: AppColors.sky,
                    title: '${AppStrings.attendanceYear} ${year.name}',
                    help: '${AppDateUtils.formatDate(year.startDate)}'
                        ' ← ${AppDateUtils.formatDate(year.endDate)}\n'
                        '${year.sessionCount} سبت • ${AppStrings.maxPoints}'
                        ' ${year.maxPointsPerSession}',
                  ),
                ],
              ]),
            const SizedBox(height: 24),
            SettingsGroup(children: [
              ListTile(
                title: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.logout_rounded,
                        size: 21, color: AppColors.danger),
                    SizedBox(width: 8),
                    Flexible(
                        child: Text(
                      AppStrings.logout,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.danger,
                      ),
                    )),
                  ],
                ),
                onTap: () => confirmLogout(context),
              ),
            ]),
            const SizedBox(height: 20),
            const Center(
              child: Text(
                AppStrings.appTitle,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.name,
    required this.role,
    required this.email,
    required this.onTap,
  });

  final String name;
  final String? role;
  final String? email;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppColors.navy,
                child: Text(
                  avatarInitial(name),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    for (final line in [role, email])
                      if (line != null && line.isNotEmpty)
                        Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.muted,
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const SettingsPill(AppStrings.edit, color: AppColors.navy),
            ],
          ),
        ),
      ),
    );
  }
}
