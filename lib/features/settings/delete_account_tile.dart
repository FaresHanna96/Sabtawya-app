import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/ui.dart';
import '../../data/repositories/account_deletion_repository.dart';
import 'settings_screen.dart' show SettingsIcon;

/// «حذف حسابي» in Settings: sends a request أمين الخدمة approves, or takes a
/// waiting one back. Apple requires a way to ask from inside the app.
class DeleteAccountTile extends StatefulWidget {
  const DeleteAccountTile({super.key, this.load, this.save});

  /// Tests replace the database.
  final Future<DateTime?> Function()? load;
  final Future<DateTime?> Function(bool wanted)? save;

  @override
  State<DeleteAccountTile> createState() => _DeleteAccountTileState();
}

class _DeleteAccountTileState extends State<DeleteAccountTile> {
  static const _repository = AccountDeletionRepository();

  DateTime? _since;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Offline or unreadable: the row stays, and asking says what went wrong.
    (widget.load ?? _repository.requestedAt)().then((since) {
      if (mounted) setState(() => _since = since);
    }, onError: (Object _) {});
  }

  Future<void> _tap() async {
    final pending = _since != null;
    final yes = await Ui.confirm(
      context,
      title: pending ? AppStrings.deletionPending : AppStrings.deleteMyAccount,
      message: pending
          ? AppStrings.deletionWithdrawBody
          : AppStrings.deleteMyAccountBody,
      confirmLabel: pending
          ? AppStrings.deletionWithdraw
          : AppStrings.deleteMyAccountSend,
      destructive: !pending,
    );
    if (!yes || !mounted) return;

    setState(() => _busy = true);
    DateTime? result;
    final ok = await Ui.runGuarded(
      context,
      () async =>
          result = await (widget.save ?? _repository.setRequest)(!pending),
      successMessage: AppStrings.saved,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) _since = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pending = _since != null;
    final color = pending ? AppColors.warning : AppColors.danger;
    return InkWell(
      onTap: _busy ? null : _tap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            SettingsIcon(
              pending ? Icons.hourglass_top_rounded : Icons.person_off_rounded,
              color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                pending
                    ? AppStrings.deletionPending
                    : AppStrings.deleteMyAccount,
                style: TextStyle(fontSize: 14.5, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
