import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/services/caller_id_service.dart';
import 'settings_row.dart';

/// The "show caller name" switch row; a tap on it explains the feature. On the
/// website, where it cannot work, the row says where it does.
class CallerIdTile extends StatefulWidget {
  const CallerIdTile({super.key});

  @override
  State<CallerIdTile> createState() => _CallerIdTileState();
}

class _CallerIdTileState extends State<CallerIdTile> {
  bool _on = false;
  bool _busy = true;
  bool _onScreen = true;

  /// The permission is given on an Android page: looked at again on return.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _checkScreen);
    _checkScreen();
    CallerIdService.isEnabled().then((v) {
      if (!mounted) return;
      setState(() {
        _on = v;
        _busy = false;
      });
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _checkScreen() async {
    final allowed = await CallerIdService.canShowOnScreen();
    if (mounted) setState(() => _onScreen = allowed);
  }

  Future<void> _toggle(bool value) async {
    setState(() => _busy = true);
    var now = false;
    if (value) {
      now = await CallerIdService.enable();
      if (!now && mounted) Ui.info(context, AppStrings.callerIdDenied);
    } else {
      await CallerIdService.disable(byUser: true);
    }
    if (mounted) {
      setState(() {
        _on = now;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Where it cannot work (the website) the row stays and says where it
    // does, so the setting is always findable.
    if (!CallerIdService.supported) {
      return const SettingsRow(
        icon: Icons.phone_callback_rounded,
        color: AppColors.coral,
        title: AppStrings.callerIdSwitch,
        help: AppStrings.callerIdAndroidOnly,
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading:
              const SettingsIcon(Icons.phone_callback_rounded, AppColors.coral),
          title:
              const Text(AppStrings.callerIdSwitch, style: settingsTitleStyle),
          subtitle:
              const Text(AppStrings.callerIdHelp, style: settingsHelpStyle),
          trailing: Semantics(
            label: AppStrings.callerIdSwitch,
            child: Switch(value: _on, onChanged: _busy ? null : _toggle),
          ),
          onTap: () => showSettingsSheet(
            context,
            title: AppStrings.callerIdSwitch,
            builder: (_) => const Text(
              AppStrings.callerIdBody,
              style: TextStyle(fontSize: 14.5, height: 1.8),
            ),
          ),
        ),
        if (_on && !_onScreen)
          const Padding(
            padding: EdgeInsetsDirectional.fromSTEB(64, 0, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(AppStrings.callerIdScreenHint, style: settingsHelpStyle),
                SizedBox(height: 6),
                OutlinedButton(
                  onPressed: CallerIdService.openScreenSettings,
                  child: Text(AppStrings.callerIdScreenAllow),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
