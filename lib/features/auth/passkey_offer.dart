import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/haptics.dart';
import '../../data/services/passkey_service.dart';
import '../../state/session_controller.dart';
import 'biometric_widgets.dart';

/// Asks, once per account on this phone, whether to sign in with a fingerprint
/// next time: after a password sign-in, and the first time someone already
/// signed in opens the updated app. Run on every opening of the home screen: it
/// also keeps the name the login screen greets.
Future<void> offerPasskey(
  BuildContext context, {
  PasskeyService? passkeys,
}) async {
  final service = passkeys ?? PasskeyService.instance;
  final session = context.read<SessionController>();
  final userId = session.profile?.id;
  if (userId == null) return;
  final name = session.displayName;
  await service.rememberName(userId, name);

  final PasskeyTicket? ticket;
  try {
    if (!await service.supported() ||
        await service.enrolment(userId) != null ||
        await service.store.asked(userId)) {
      return;
    }
    // Fetched first: nothing is asked where the server takes no passkeys, and
    // the prompt can open straight from the «yes» tap.
    ticket = await service.prepareEnrol();
    if (ticket == null || !context.mounted) return;
    await service.store.markAsked(userId);
  } catch (_) {
    return; // Offline: asked at a later opening.
  }
  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _OfferSheet(
      passkeys: service,
      userId: userId,
      name: name,
      ticket: ticket!,
    ),
  );
}

class _OfferSheet extends StatefulWidget {
  const _OfferSheet({
    required this.passkeys,
    required this.userId,
    required this.name,
    required this.ticket,
  });

  final PasskeyService passkeys;
  final String userId;
  final String name;
  final PasskeyTicket ticket;

  @override
  State<_OfferSheet> createState() => _OfferSheetState();
}

class _OfferSheetState extends State<_OfferSheet> {
  late PasskeyTicket? _ticket = widget.ticket;
  BiometricState _state = BiometricState.idle;
  String? _message;

  /// False while the next try's challenge is being fetched.
  bool _ready = true;

  Future<void> _add() async {
    setState(() {
      _state = BiometricState.waiting;
      _message = null;
    });
    var state = BiometricState.problem;
    String? message;
    try {
      // A ticket in hand goes straight to the prompt, still inside the tap.
      final ticket = _ticket ?? await widget.passkeys.prepareEnrol();
      _ticket = null;
      final result = ticket == null
          ? PasskeyResult.failed
          : await widget.passkeys.enrol(widget.userId, ticket);
      switch (result) {
        case PasskeyResult.done:
          await widget.passkeys.rememberName(widget.userId, widget.name);
          state = BiometricState.done;
          message = AppStrings.passkeyAdded;
        case PasskeyResult.cancelled:
          state = BiometricState.idle;
          message = AppStrings.passkeyCancelled;
          _ticket = ticket; // not used up
        default:
          message = AppStrings.passkeyFailed;
      }
    } catch (e) {
      message = AppFailure.from(e).message;
    }
    if (!mounted) return;
    state == BiometricState.done ? Haptics.success() : Haptics.warn();
    final retry = state != BiometricState.done && _ticket == null;
    setState(() {
      _state = state;
      _message = message;
      _ready = !retry;
    });
    if (!retry) return;
    try {
      _ticket = await widget.passkeys.prepareEnrol();
    } catch (_) {
      // The retry tap fetches it, and says why if it cannot.
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.passkeys.look;
    final done = _state == BiometricState.done;
    final waiting = _state == BiometricState.waiting;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: BiometricButton(look: look, state: _state, size: 76),
            ),
            const Text(
              AppStrings.passkeySheetTitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
            if (!done) ...[
              const SizedBox(height: 14),
              const _Benefit(AppStrings.passkeyBenefitNoPassword),
              _Benefit(look.staysPrivate),
            ],
            const SizedBox(height: 10),
            BiometricStatus(
              waiting ? look.waiting : _message,
              problem: _state == BiometricState.problem,
            ),
            const SizedBox(height: 10),
            if (done)
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text(AppStrings.passkeySheetClose),
              )
            else ...[
              FilledButton(
                onPressed: waiting || !_ready ? null : _add,
                child: Text(
                  _state == BiometricState.problem
                      ? AppStrings.passkeyRetry
                      : AppStrings.passkeyOfferYes,
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: waiting ? null : () => Navigator.of(context).pop(),
                child: const Text(AppStrings.passkeyOfferNo),
              ),
              const Text(
                AppStrings.passkeyLater,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_rounded,
                size: 18, color: AppColors.success),
            const SizedBox(width: 8),
            Flexible(child: Text(text, style: const TextStyle(fontSize: 14))),
          ],
        ),
      );
}
