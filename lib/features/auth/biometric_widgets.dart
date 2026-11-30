import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/motion.dart';

/// How this device's biometrics are named and drawn: the face on iPhone and
/// iPad (older Touch ID ones too, which a browser cannot tell apart), the
/// fingerprint elsewhere.
class BiometricLook {
  const BiometricLook({required this.ios});

  final bool ios;

  IconData get icon =>
      ios ? Icons.face_unlock_rounded : Icons.fingerprint_rounded;
  String get login =>
      ios ? AppStrings.passkeyLoginFace : AppStrings.passkeyLogin;
  String get waiting =>
      ios ? AppStrings.passkeyWaitingFace : AppStrings.passkeyWaiting;
  String get staysPrivate => ios
      ? AppStrings.passkeyBenefitPrivateFace
      : AppStrings.passkeyBenefitPrivate;
  String get unlock =>
      ios ? AppStrings.appLockOpenFace : AppStrings.appLockOpen;
}

enum BiometricState { idle, waiting, done, problem }

/// The big round button: two soft rings invite the first tap, a spinning ring
/// while the phone asks, then a tick or a red mark.
class BiometricButton extends StatelessWidget {
  const BiometricButton({
    super.key,
    required this.look,
    this.state = BiometricState.idle,
    this.onPressed,
    this.size = 96,
  });

  final BiometricLook look;
  final BiometricState state;

  /// Null where it only illustrates, or while it cannot be pressed.
  final VoidCallback? onPressed;
  final double size;

  static const ringsKey = Key('biometric-rings');

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color ink, IconData icon) = switch (state) {
      BiometricState.done => (
          AppColors.success,
          Colors.white,
          Icons.check_rounded
        ),
      BiometricState.problem => (
          AppColors.dangerTint,
          AppColors.danger,
          look.icon
        ),
      _ => (AppColors.navy, Colors.white, look.icon),
    };
    final still = reduceMotion(context);
    final changeIn = still ? Duration.zero : const Duration(milliseconds: 220);

    return SizedBox.square(
      dimension: size * 1.6,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (state == BiometricState.idle && onPressed != null && !still)
            _Rings(size: size),
          if (state == BiometricState.waiting)
            SizedBox.square(
              dimension: size + 16,
              child: const CircularProgressIndicator(strokeWidth: 3),
            ),
          Semantics(
            button: onPressed != null,
            label: look.login,
            child: AnimatedContainer(
              duration: changeIn,
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: fill,
                shape: BoxShape.circle,
                border: state == BiometricState.problem
                    ? Border.all(color: AppColors.danger, width: 2)
                    : null,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onPressed,
                  child: AnimatedSwitcher(
                    duration: changeIn,
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(icon,
                        key: ValueKey(icon), color: ink, size: size * 0.56),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Two rings spreading from the button, once. They do not loop: a screen that
/// keeps moving distracts, and costs battery.
class _Rings extends StatelessWidget {
  const _Rings({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 2),
      duration: const Duration(milliseconds: 3200),
      builder: (_, t, __) {
        if (t >= 2) return const SizedBox.shrink();
        final phase = t % 1;
        return IgnorePointer(
          key: BiometricButton.ringsKey,
          child: Container(
            width: size * (1 + 0.55 * phase),
            height: size * (1 + 0.55 * phase),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.navy.withValues(alpha: 0.35 * (1 - phase)),
                width: 3,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// One line under the button saying what is happening. Read out by screen
/// readers when it changes.
class BiometricStatus extends StatelessWidget {
  const BiometricStatus(this.message, {super.key, this.problem = false});

  final String? message;
  final bool problem;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: Text(
          message ?? '',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: problem ? AppColors.danger : AppColors.muted,
          ),
        ),
      ),
    );
  }
}
