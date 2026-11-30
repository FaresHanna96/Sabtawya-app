import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_failure.dart';
import '../../core/utils/haptics.dart';
import '../../core/utils/ui.dart';
import '../../core/widgets/app_widgets.dart';
import '../../core/widgets/motion.dart';
import '../../data/services/passkey_service.dart';
import '../../state/session_controller.dart';
import 'biometric_widgets.dart';
import 'forgot_password_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.passkeys});

  /// Tests replace it.
  final PasskeyService? passkeys;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _busy = false;

  late final PasskeyService _passkeys =
      widget.passkeys ?? PasskeyService.instance;

  /// Who to greet; null where no fingerprint was added on this phone.
  String? _greeting;

  /// Asked for the password form instead of the fingerprint.
  bool _usePassword = false;
  BiometricState _passkeyState = BiometricState.idle;
  String? _passkeyMessage;

  bool get _passkeyBusy => _passkeyState == BiometricState.waiting;

  late final AnimationController _ctrl;
  late final Animation<Offset> _slideAnim;
  late final Animation<double> _fadeAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.18),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));
    _fadeAnim = CurvedAnimation(parent: _ctrl, curve: Curves.easeIn);
    _ctrl.forward();
    _preparePasskey();
  }

  /// Shows the fingerprint from what this phone knows, then gets the
  /// challenge ready and hides it again if the server takes no passkeys.
  Future<void> _preparePasskey() async {
    final greeting = await _passkeys.greeting();
    if (!mounted) return;
    setState(() => _greeting = greeting);
    if (greeting == null) return;
    final usable = await _passkeys.prepareSignIn();
    if (mounted && !usable) setState(() => _greeting = null);
  }

  Future<void> _passkeySignIn() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _usePassword = false;
      _passkeyState = BiometricState.waiting;
      _passkeyMessage = null;
    });
    var state = BiometricState.problem;
    String? message;
    var gone = false;
    try {
      // On success the auth listener swaps this screen, as with a password.
      switch (await _passkeys.signIn()) {
        case PasskeyResult.done:
          state = BiometricState.done;
          message = AppStrings.passkeyDone;
        case PasskeyResult.cancelled:
          state = BiometricState.idle;
          message = AppStrings.passkeyCancelled;
        case PasskeyResult.gone:
          gone = true;
          message = AppStrings.passkeyGone;
        case PasskeyResult.notThisOne:
          message = AppStrings.passkeyNotThisOne;
        case PasskeyResult.failed:
          message = AppStrings.passkeyFailed;
      }
    } catch (e) {
      message = AppFailure.from(e).message;
    }
    if (!mounted) return;
    if (state == BiometricState.done) Haptics.success();
    if (state == BiometricState.problem) Haptics.warn();
    setState(() {
      _passkeyState = state;
      _passkeyMessage = message;
      // Forgotten here: the password is the way in, with the reason above it.
      if (gone) _usePassword = true;
    });
    // Ready for the next tap.
    if (state != BiometricState.done) await _preparePasskey();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || _passkeyBusy) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();

    setState(() => _busy = true);
    try {
      await context.read<SessionController>().signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );
      // The auth listener in SessionController takes over from here and the
      // gate swaps this screen for the dashboard.
    } catch (e) {
      if (mounted) Ui.error(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: Column(
        children: [
          // Gradient header with logos
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: AppGradients.navyHeader,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(32),
              ),
            ),
            padding: EdgeInsets.fromLTRB(
                24, MediaQuery.paddingOf(context).top + 20, 24, 20),
            child: Column(
              children: [
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const AppLogo(size: 48),
                      ),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const ChurchLogo(size: 48),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  AppStrings.churchName,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.4,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  AppStrings.appTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ),
          // Animated form area
          Expanded(
            child: SlideTransition(
              position: _slideAnim,
              child: FadeTransition(
                opacity: _fadeAnim,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 28),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: FadeSlideIn(
                        child: AnimatedSwitcher(
                          duration: reduceMotion(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 250),
                          child: _greeting != null && !_usePassword
                              ? _biometrics()
                              : Form(
                                  key: _formKey,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_passkeyMessage != null &&
                                          _passkeyState ==
                                              BiometricState.problem) ...[
                                        BiometricStatus(_passkeyMessage,
                                            problem: true),
                                        const SizedBox(height: 14),
                                      ],
                                      TextFormField(
                                        controller: _emailController,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        autofillHints: const [
                                          AutofillHints.email
                                        ],
                                        decoration: const InputDecoration(
                                          labelText: AppStrings.email,
                                          prefixIcon:
                                              Icon(Icons.alternate_email),
                                        ),
                                        validator: _validateEmail,
                                      ),
                                      const SizedBox(height: 14),
                                      TextFormField(
                                        controller: _passwordController,
                                        obscureText: _obscure,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const [
                                          AutofillHints.password
                                        ],
                                        onFieldSubmitted: (_) => _submit(),
                                        decoration: InputDecoration(
                                          labelText: AppStrings.password,
                                          prefixIcon:
                                              const Icon(Icons.lock_outline),
                                          suffixIcon: IconButton(
                                            tooltip: _obscure
                                                ? AppStrings.showPassword
                                                : AppStrings.hidePassword,
                                            icon: Icon(
                                              _obscure
                                                  ? Icons.visibility_off
                                                  : Icons.visibility,
                                            ),
                                            onPressed: () => setState(
                                                () => _obscure = !_obscure),
                                          ),
                                        ),
                                        validator: (value) =>
                                            (value == null || value.isEmpty)
                                                ? AppStrings.passwordRequired
                                                : null,
                                      ),
                                      const SizedBox(height: 24),
                                      FilledButton(
                                        onPressed: _busy || _passkeyBusy
                                            ? null
                                            : _submit,
                                        child: _busy
                                            ? const SizedBox(
                                                height: 22,
                                                width: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.4,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const Text(AppStrings.login),
                                      ),
                                      if (_greeting != null) ...[
                                        const SizedBox(height: 12),
                                        OutlinedButton.icon(
                                          onPressed:
                                              _busy ? null : _passkeySignIn,
                                          icon: Icon(_passkeys.look.icon,
                                              size: 26),
                                          label: Text(_passkeys.look.login),
                                        ),
                                      ],
                                      const SizedBox(height: 8),
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => Navigator.of(context).push(
                                                  MaterialPageRoute<void>(
                                                    builder: (_) =>
                                                        ForgotPasswordScreen(
                                                      initialEmail:
                                                          _emailController.text,
                                                    ),
                                                  ),
                                                ),
                                        child: const Text(
                                            AppStrings.forgotPassword),
                                      ),
                                      TextButton(
                                        onPressed: _busy
                                            ? null
                                            : () => Navigator.of(context).push(
                                                  MaterialPageRoute<void>(
                                                    builder: (_) =>
                                                        const SignUpScreen(),
                                                  ),
                                                ),
                                        child:
                                            const Text(AppStrings.noAccountYet),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _biometrics() {
    final look = _passkeys.look;
    final name = _greeting ?? '';
    final done = _passkeyState == BiometricState.done;
    final canTap = !_passkeyBusy && !done;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name.isEmpty
              ? AppStrings.passkeyHelloNoName
              : AppStrings.passkeyHello(name),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.w800,
            color: AppColors.navyDark,
          ),
        ),
        const SizedBox(height: 8),
        BiometricButton(
          look: look,
          state: _passkeyState,
          onPressed: canTap ? _passkeySignIn : null,
        ),
        Text(
          look.login,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.navy,
          ),
        ),
        const SizedBox(height: 8),
        BiometricStatus(
          _passkeyBusy ? look.waiting : _passkeyMessage,
          problem: _passkeyState == BiometricState.problem,
        ),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: canTap
              ? () => setState(() {
                    _usePassword = true;
                    _passkeyState = BiometricState.idle;
                    _passkeyMessage = null;
                  })
              : null,
          icon: const Icon(Icons.password_rounded),
          label: const Text(AppStrings.passkeyUsePassword),
        ),
      ],
    );
  }

  static String? _validateEmail(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return AppStrings.emailRequired;
    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text);
    return valid ? null : AppStrings.emailInvalid;
  }
}

/// Reused by the forgot-password screen and the teacher invite form.
String? validateEmailField(String? value) =>
    _LoginScreenState._validateEmail(value);
