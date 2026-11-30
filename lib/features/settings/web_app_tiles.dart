import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/services/web_device_stub.dart'
    if (dart.library.js_interop) '../../core/services/web_device_web.dart';
import '../../core/services/web_pwa_stub.dart'
    if (dart.library.js_interop) '../../core/services/web_pwa_web.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/services/passkey_service.dart';
import '../../state/session_controller.dart';
import '../lock/app_lock.dart';
import 'settings_screen.dart' show SettingsIcon;

/// «أضف للشاشة الرئيسية»: the website, not yet opened from its own icon. Asks
/// the browser to install it, or explains the steps where only the person can.
class InstallTile extends StatelessWidget {
  const InstallTile({
    super.key,
    this.web = kIsWeb,
    this.ios,
    this.installed,
    this.available,
    this.install,
  });

  final bool web;
  final bool? ios;
  final bool? installed;
  final ValueListenable<bool>? available;
  final Future<bool> Function()? install;

  @override
  Widget build(BuildContext context) {
    if (!web || (installed ?? isInstalledWebApp)) {
      return const SizedBox.shrink();
    }
    return ValueListenableBuilder<bool>(
      valueListenable: available ?? installAvailable,
      builder: (context, canPrompt, _) => ListTile(
        leading: const Icon(Icons.add_to_home_screen_rounded,
            color: AppColors.navy),
        title: const Text(AppStrings.installRow),
        onTap: () async {
          if (canPrompt) {
            await (install ?? promptInstall)();
            return;
          }
          await showDialog<void>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: const Text(AppStrings.installRow),
              content: Text((ios ?? isIosBrowser)
                  ? AppStrings.installSteps
                  : AppStrings.installStepsOther),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialog).pop(),
                  child: const Text(AppStrings.close),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// «الأمان»: fingerprint sign-in and the screen lock together, under their
/// own title. Nothing at all where the browser has no fingerprint to use.
class SecurityGroup extends StatefulWidget {
  const SecurityGroup({
    super.key,
    required this.title,
    this.web = kIsWeb,
    this.passkeys,
  });

  final Widget title;
  final bool web;
  final PasskeyService? passkeys;

  @override
  State<SecurityGroup> createState() => _SecurityGroupState();
}

class _SecurityGroupState extends State<SecurityGroup> {
  late final PasskeyService _passkeys =
      widget.passkeys ?? PasskeyService.instance;
  bool _supported = false;

  @override
  void initState() {
    super.initState();
    if (widget.web) _read();
  }

  Future<void> _read() async {
    final supported = await _passkeys.supported();
    if (mounted) setState(() => _supported = supported);
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.title,
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              children: [
                PasskeySignInTile(passkeys: _passkeys, divider: true),
                AppLockTile(
                  web: widget.web,
                  store: _passkeys.lockStore,
                  passkeys: _passkeys,
                  supported: _passkeys.supported,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// «الدخول بالبصمة»: adds or removes this phone's sign-in passkey. Shown only
/// where the browser has one and the server accepts them.
class PasskeySignInTile extends StatefulWidget {
  const PasskeySignInTile({super.key, this.passkeys, this.divider = false});

  final PasskeyService? passkeys;

  /// A line under the row, only while the row is shown.
  final bool divider;

  @override
  State<PasskeySignInTile> createState() => _PasskeySignInTileState();
}

class _PasskeySignInTileState extends State<PasskeySignInTile> {
  late final PasskeyService _passkeys =
      widget.passkeys ?? PasskeyService.instance;
  bool _shown = false;
  bool _on = false;
  bool _busy = false;

  /// Fetched before the tap, so the prompt opens straight from it.
  PasskeyTicket? _ticket;

  String? get _userId => context.read<SessionController>().profile?.id;

  @override
  void initState() {
    super.initState();
    if (_passkeys.web) _read();
  }

  Future<void> _read() async {
    final userId = _userId;
    if (userId == null || !await _passkeys.supported()) return;
    final on = await _passkeys.enrolment(userId) != null;
    var shown = true;
    if (!on) {
      try {
        _ticket = await _passkeys.prepareEnrol();
        shown = _ticket != null;
      } catch (_) {
        // Offline: the tap tries again and says why.
      }
    }
    if (!mounted) return;
    setState(() {
      _shown = shown;
      _on = on;
    });
  }

  Future<void> _change(bool on) async {
    final userId = _userId;
    if (userId == null) return;
    final name = context.read<SessionController>().displayName;
    setState(() => _busy = true);
    String? message;
    try {
      if (on) {
        final ticket = _ticket ?? await _passkeys.prepareEnrol();
        _ticket = null;
        final result = ticket == null
            ? PasskeyResult.failed
            : await _passkeys.enrol(userId, ticket);
        if (result == PasskeyResult.done) {
          await _passkeys.rememberName(userId, name);
        }
        message = result == PasskeyResult.done
            ? AppStrings.passkeyAdded
            : AppStrings.appLockNotChanged;
      } else {
        await _passkeys.remove(userId);
        message = AppStrings.passkeyRemoved;
      }
    } catch (e) {
      if (mounted) Ui.error(context, e);
    }
    if (!mounted) return;
    if (message != null) Ui.info(context, message);
    await _read();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_shown) return const SizedBox.shrink();
    final look = _passkeys.look;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: SettingsIcon(look.icon, AppColors.navy),
          title: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(look.login, style: const TextStyle(fontSize: 14.5)),
              if (_on) const _OnChip(),
            ],
          ),
          subtitle: const Text(
            AppStrings.passkeyHelp,
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          value: _on,
          onChanged: _busy ? null : _change,
        ),
        if (widget.divider) const Divider(height: 1),
      ],
    );
  }
}

/// «متفعّلة», beside a row that is on.
class _OnChip extends StatelessWidget {
  const _OnChip();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration: BoxDecoration(
          color: AppColors.successTint,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text(
          AppStrings.passkeyOn,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.success,
          ),
        ),
      );
}

/// «قفل التطبيق بالبصمة»: the website's screen lock, shown only where the
/// device has a fingerprint, Face ID or screen code the browser can ask for.
class AppLockTile extends StatefulWidget {
  const AppLockTile({
    super.key,
    this.web = kIsWeb,
    this.store = const AppLockStore(),
    this.supported = passkeySupported,
    this.create = createPasskey,
    this.check = checkPasskey,
    this.passkeys,
  });

  final bool web;
  final AppLockStore store;
  final PasskeyService? passkeys;
  final Future<bool> Function() supported;
  final Future<String?> Function(String name) create;
  final Future<bool> Function(String id) check;

  @override
  State<AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<AppLockTile> {
  bool _supported = false;
  bool _on = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.web) _read();
  }

  Future<void> _read() async {
    final supported = await widget.supported();
    final id = await widget.store.passkey();
    if (!mounted) return;
    setState(() {
      _supported = supported;
      _on = id != null;
    });
  }

  Future<void> _change(bool on) async {
    final session = context.read<SessionController>();
    setState(() => _busy = true);
    if (on) {
      // A phone with a sign-in passkey uses it for the lock too; two would
      // both be offered at sign-in, and only one would work there.
      final userId = session.profile?.id;
      final signIn = userId == null
          ? null
          : await (widget.passkeys ?? PasskeyService.instance)
              .lockCredential(userId);
      final String? id;
      if (signIn == null) {
        id = await widget.create(
            '${session.displayName} (${AppStrings.appLockPasskeyName})');
      } else {
        id = await widget.check(signIn) ? signIn : null;
      }
      if (id != null) await widget.store.save(id);
    } else {
      // Only whoever can open the lock may remove it.
      final id = await widget.store.passkey();
      if (id == null || await widget.check(id)) await widget.store.clear();
    }
    final now = await widget.store.passkey() != null;
    if (!mounted) return;
    setState(() {
      _busy = false;
      _on = now;
    });
    if (now != on) Ui.info(context, AppStrings.appLockNotChanged);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.web || !_supported) return const SizedBox.shrink();
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: const SettingsIcon(Icons.lock_rounded, AppColors.olive),
      title: const Text(AppStrings.appLockRow,
          style: TextStyle(fontSize: 14.5)),
      subtitle: const Text(
        AppStrings.appLockHelp,
        style: TextStyle(fontSize: 12, color: AppColors.muted),
      ),
      value: _on,
      onChanged: _busy ? null : _change,
    );
  }
}
