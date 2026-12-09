import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/desktop_phone_auth_service.dart';
import '../services/phone_auth_service.dart';
import '../services/platform_utils.dart';
import '../state/auth_provider.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/desktop_auth_shell.dart';
import '../widgets/desktop_otp_waiting_card.dart';

class SignupScreen extends ConsumerStatefulWidget {
  const SignupScreen({super.key});

  @override
  ConsumerState<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends ConsumerState<SignupScreen> {
  final _nameController = TextEditingController();
  bool _isLoading = false;

  // Phone OTP (Android)
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  bool _otpSent = false;
  String? _verificationId;
  int? _resendToken;
  int _resendCountdown = 0;
  bool _preferRecaptcha = false;

  // Email + Password (iOS / macOS / Windows)
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  // Desktop Mobile OTP via browser verification
  bool _useMobileOtp = false;
  DesktopPhoneAuthSession? _desktopOtpSession;

  void _sendOTP() async {
    final l = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.enterNameError)),
      );
      return;
    }

    final phone = _phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.validMobileError)),
      );
      return;
    }

    final fullPhone = '+91$phone';
    setState(() => _isLoading = true);

    try {
      await PhoneAuthService.verifyPhoneNumber(
        phoneNumber: fullPhone,
        preferRecaptcha: _preferRecaptcha,
        verificationCompleted: (fb.PhoneAuthCredential credential) async {
          await _signInWithCredential(credential);
        },
        verificationFailed: (
          fb.FirebaseAuthException e, {
          required bool usedRecaptchaFallback,
        }) {
          if (mounted) {
            setState(() => _isLoading = false);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(extractErrorMessage(e))),
            );
          }
        },
        codeSent: (String verificationId, int? resendToken) {
          if (mounted) {
            setState(() {
              _isLoading = false;
              _otpSent = true;
              _verificationId = verificationId;
              _resendToken = resendToken;
              _resendCountdown = 30;
            });
            _startResendTimer();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(l.otpSentNotice)),
            );
          }
        },
        codeAutoRetrievalTimeout: (String verificationId) {
          _verificationId = verificationId;
        },
        forceResendingToken: _resendToken,
        onRecaptchaFallbackEnabled: () {
          if (mounted) {
            setState(() => _preferRecaptcha = true);
          } else {
            _preferRecaptcha = true;
          }
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
    }
  }

  void _startResendTimer() {
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(() => _resendCountdown--);
      return _resendCountdown > 0;
    });
  }

  void _verifyOTP() async {
    final l = AppLocalizations.of(context)!;
    final otp = _otpController.text.trim();
    if (otp.length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.enterOTPError)),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final credential = fb.PhoneAuthProvider.credential(
        verificationId: _verificationId!,
        smsCode: otp,
      );
      await _signInWithCredential(credential);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _signInWithCredential(fb.PhoneAuthCredential credential) async {
    try {
      final userCredential =
          await fb.FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await userCredential.user?.getIdToken();
      final name = _nameController.text.trim();

      if (idToken != null && mounted) {
        await ref
            .read(authProvider.notifier)
            .loginWithFirebaseToken(idToken, name: name);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _startDesktopOTP() async {
    final l = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.enterNameError)),
      );
      return;
    }

    final phone = _phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.validMobileError)),
      );
      return;
    }

    await DesktopPhoneAuthService.runVerificationFlow(
      phoneNumber: '+91$phone',
      mode: 'signup',
      getCurrentSession: () => _desktopOtpSession,
      setSession: (s) => setState(() => _desktopOtpSession = s),
      setLoading: (v) => setState(() => _isLoading = v),
      isMounted: () => mounted,
      onVerified: (idToken) => ref
          .read(authProvider.notifier)
          .loginWithFirebaseToken(idToken, name: name),
      onError: (e) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      },
    );
  }

  Future<void> _cancelDesktopOTP() async {
    final session = _desktopOtpSession;
    _desktopOtpSession = null;
    if (mounted) {
      setState(() => _isLoading = false);
    }
    await session?.cancel();
  }

  void _registerWithPassword() async {
    final l = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.enterNameError)),
      );
      return;
    }
    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.validEmailError)),
      );
      return;
    }
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.passwordMinLength)),
      );
      return;
    }
    if (password != confirm) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.passwordsDoNotMatch)),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ref
          .read(authProvider.notifier)
          .registerWithPassword(email, password, name);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
    }
  }

  @override
  void dispose() {
    _desktopOtpSession?.cancel();
    _nameController.dispose();
    _phoneController.dispose();
    _otpController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final showPasswordAuth = usesPasswordAuth;
    final isDesktop = isDesktopPlatform;
    final showDesktopOtp = isDesktop && _useMobileOtp;
    final isWide = MediaQuery.of(context).size.width >= 640;

    if (isWide || isDesktop) {
      return DesktopAuthShell(
        logoAsset: 'assets/images/rppl.png',
        title: l.createAccount,
        subtitle: l.createAccountSubtitle,
        form: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isDesktop) ...[
              DesktopAuthMethodSelector(
                useMobileOtp: _useMobileOtp,
                onChanged: (useOtp) {
                  if (!useOtp) {
                    _cancelDesktopOTP();
                  }
                  setState(() => _useMobileOtp = useOtp);
                },
              ),
              const SizedBox(height: 20),
            ],
            if (showDesktopOtp)
              ..._buildDesktopPhoneOTPFlow(l)
            else if (showPasswordAuth)
              ..._buildEmailPasswordFlow(l)
            else
              ..._buildPhoneOTPFlow(l),
          ],
        ),
        footer: (!showPasswordAuth || showDesktopOtp)
            ? Text(
                l.recaptchaNotice,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              )
            : null,
      );
    }

    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AppCard(
                padding: const EdgeInsets.symmetric(
                  vertical: 28,
                  horizontal: 22,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      l.createAccount,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.displayLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l.createAccountSubtitle,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (showPasswordAuth)
                      ..._buildEmailPasswordFlow(l)
                    else ...[
                      ..._buildPhoneOTPFlow(l),
                      const SizedBox(height: 16),
                      Text(
                        l.recaptchaNotice,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildDesktopPhoneOTPFlow(AppLocalizations l) {
    final theme = Theme.of(context);
    final session = _desktopOtpSession;

    if (session != null) {
      return [
        DesktopOtpWaitingCard(
          phoneNumber: _phoneController.text.trim(),
          onReopenBrowser: () => launchUrl(
            session.authUri,
            mode: LaunchMode.externalApplication,
          ),
          onCancel: _cancelDesktopOTP,
        ),
      ];
    }

    return [
      AppTextField(
        label: l.fullName,
        hint: l.fullNameHint,
        controller: _nameController,
        textInputAction: TextInputAction.next,
      ),
      const SizedBox(height: 16),
      AppTextField(
        label: l.mobileNumber,
        hint: l.mobileNumberHint,
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        maxLength: 10,
        prefixText: '+91  ',
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _startDesktopOTP(),
      ),
      const SizedBox(height: 8),
      Text(
        l.desktopOtpHint,
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 20),
      AppButton(
        text: l.sendVerificationCode,
        isLoading: _isLoading,
        onPressed: _startDesktopOTP,
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l.alreadyHaveAccount, style: theme.textTheme.bodyMedium),
          TextButton(
            onPressed: () => context.go('/login'),
            child: Text(l.logIn),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildPhoneOTPFlow(AppLocalizations l) {
    final theme = Theme.of(context);

    if (!_otpSent) {
      return [
        AppTextField(
          label: l.fullName,
          hint: l.fullNameHint,
          controller: _nameController,
          textInputAction: TextInputAction.next,
        ),
        const SizedBox(height: 16),
        AppTextField(
          label: l.mobileNumber,
          hint: l.mobileNumberHint,
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          prefixText: '+91  ',
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _sendOTP(),
        ),
        const SizedBox(height: 20),
        AppButton(
          text: l.sendVerificationCode,
          isLoading: _isLoading,
          onPressed: _sendOTP,
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l.alreadyHaveAccount, style: theme.textTheme.bodyMedium),
            TextButton(
              onPressed: () => context.go('/login'),
              child: Text(l.logIn),
            ),
          ],
        ),
      ];
    }

    return [
      Text(
        l.otpSentTo(_phoneController.text.trim()),
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.textTheme.bodySmall?.color,
        ),
      ),
      const SizedBox(height: 16),
      Text(
        l.enterOTP,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: theme.colorScheme.onSurface,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: _otpController,
        keyboardType: TextInputType.number,
        maxLength: 6,
        textAlign: TextAlign.center,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _verifyOTP(),
        style: theme.textTheme.titleLarge?.copyWith(
          fontSize: 22,
          letterSpacing: 8,
        ),
        decoration: const InputDecoration(counterText: ''),
      ),
      const SizedBox(height: 20),
      AppButton(
        text: l.createAccount,
        isLoading: _isLoading,
        onPressed: _verifyOTP,
      ),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            onPressed: () {
              setState(() {
                _otpSent = false;
                _otpController.clear();
              });
            },
            child: Text(l.changeDetails),
          ),
          TextButton(
            onPressed: _resendCountdown > 0 ? null : _sendOTP,
            child: Text(
              _resendCountdown > 0
                  ? l.resendIn(_resendCountdown)
                  : l.resendOTP,
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildEmailPasswordFlow(AppLocalizations l) {
    final theme = Theme.of(context);

    return [
      AppTextField(
        label: l.fullName,
        hint: l.fullNameHint,
        controller: _nameController,
        textInputAction: TextInputAction.next,
      ),
      const SizedBox(height: 14),
      AppTextField(
        label: l.emailAddress,
        hint: l.emailHint,
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
      ),
      const SizedBox(height: 14),
      AppTextField(
        label: l.password,
        hint: l.newPasswordHint,
        controller: _passwordController,
        isPassword: _obscurePassword,
        textInputAction: TextInputAction.next,
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword ? Icons.visibility_off : Icons.visibility,
          ),
          onPressed: () =>
              setState(() => _obscurePassword = !_obscurePassword),
        ),
      ),
      const SizedBox(height: 14),
      AppTextField(
        label: l.confirmPassword,
        hint: l.reenterPasswordHint,
        controller: _confirmPasswordController,
        isPassword: _obscureConfirm,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _registerWithPassword(),
        suffixIcon: IconButton(
          icon: Icon(
            _obscureConfirm ? Icons.visibility_off : Icons.visibility,
          ),
          onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
        ),
      ),
      const SizedBox(height: 20),
      AppButton(
        text: l.createAccount,
        isLoading: _isLoading,
        onPressed: _registerWithPassword,
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l.alreadyHaveAccount, style: theme.textTheme.bodyMedium),
          TextButton(
            onPressed: () => context.go('/login'),
            child: Text(l.logIn),
          ),
        ],
      ),
    ];
  }
}
