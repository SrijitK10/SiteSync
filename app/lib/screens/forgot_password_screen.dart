import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/api_client.dart';
import '../services/desktop_phone_auth_service.dart';
import '../services/phone_auth_service.dart';
import '../services/platform_utils.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_text_field.dart';
import '../widgets/desktop_auth_shell.dart';
import '../widgets/desktop_otp_waiting_card.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  int _step = 1; // 1: enter phone, 2: verify OTP, 3: new password
  bool _isLoading = false;

  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  String? _verificationId;
  int? _resendToken;
  int _resendCountdown = 0;
  String? _firebaseIdToken;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _preferRecaptcha = false;
  DesktopPhoneAuthSession? _desktopOtpSession;

  void _sendPhoneOTP() async {
    final l = AppLocalizations.of(context)!;
    final phone = _phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.validMobileError)),
      );
      return;
    }

    final fullPhone = '+91$phone';
    if (isDesktopPlatform) {
      await _startDesktopResetOTP(fullPhone);
      return;
    }

    setState(() => _isLoading = true);

    try {
      await PhoneAuthService.verifyPhoneNumber(
        phoneNumber: fullPhone,
        preferRecaptcha: _preferRecaptcha,
        verificationCompleted: (fb.PhoneAuthCredential credential) async {
          await _onCredentialObtained(credential);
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
              _step = 2;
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

  Future<void> _startDesktopResetOTP(String fullPhone) async {
    await DesktopPhoneAuthService.runVerificationFlow(
      phoneNumber: fullPhone,
      mode: 'reset',
      getCurrentSession: () => _desktopOtpSession,
      setSession: (s) => setState(() => _desktopOtpSession = s),
      setLoading: (v) => setState(() => _isLoading = v),
      isMounted: () => mounted,
      onVerified: (idToken) async {
        setState(() {
          _firebaseIdToken = idToken;
          _isLoading = false;
          _step = 3;
        });
      },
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
      await _onCredentialObtained(credential);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(extractErrorMessage(e))),
        );
      }
    }
  }

  Future<void> _onCredentialObtained(fb.PhoneAuthCredential credential) async {
    try {
      final userCredential =
          await fb.FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await userCredential.user?.getIdToken();

      if (idToken != null && mounted) {
        setState(() {
          _firebaseIdToken = idToken;
          _isLoading = false;
          _step = 3;
        });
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

  void _resetPassword() async {
    final l = AppLocalizations.of(context)!;
    final password = _passwordController.text;
    final confirm = _confirmController.text;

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
      await apiClient.post(
        '/auth/reset-password',
        data: {'firebaseIdToken': _firebaseIdToken, 'newPassword': password},
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l.passwordResetSuccess)),
        );
        context.go('/login');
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

  @override
  void dispose() {
    _desktopOtpSession?.cancel();
    _phoneController.dispose();
    _otpController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    final heading = _step == 1
        ? l.enterPhonePrompt
        : _step == 2
        ? l.verifyIdentityPrompt
        : l.setNewPasswordPrompt;

    final subtitle = _step == 1
        ? l.sendSmsPrompt
        : _step == 2
        ? l.otpSentPrompt(_phoneController.text.trim())
        : l.choosePasswordPrompt;
    final isWide = MediaQuery.of(context).size.width >= 640;

    if (isWide || isDesktopPlatform) {
      return DesktopAuthShell(
        logoAsset: 'assets/images/rppl.png',
        title: heading,
        subtitle: subtitle,
        leadingAction: TextButton.icon(
          onPressed: () => context.go('/login'),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: Text(l.logIn),
        ),
        form: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_step == 1) ..._buildPhoneStep(l),
            if (_step == 2) ..._buildOtpStep(l),
            if (_step == 3) ..._buildPasswordStep(l),
          ],
        ),
        footer: Text(
          l.recaptchaNotice,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/login'),
        ),
        title: Text(l.resetPassword),
      ),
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
                      heading,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.textTheme.bodySmall?.color,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (_step == 1) ..._buildPhoneStep(l),
                    if (_step == 2) ..._buildOtpStep(l),
                    if (_step == 3) ..._buildPasswordStep(l),
                    const SizedBox(height: 16),
                    Text(
                      l.recaptchaNotice,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPhoneStep(AppLocalizations l) {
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
        label: l.mobileNumber,
        hint: l.mobileNumberHint,
        controller: _phoneController,
        keyboardType: TextInputType.phone,
        maxLength: 10,
        prefixText: '+91  ',
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _sendPhoneOTP(),
      ),
      if (isDesktopPlatform) ...[
        const SizedBox(height: 8),
        Text(
          l.desktopOtpHint,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      const SizedBox(height: 20),
      AppButton(
        text: l.sendVerificationCode,
        isLoading: _isLoading,
        onPressed: _sendPhoneOTP,
      ),
    ];
  }

  List<Widget> _buildOtpStep(AppLocalizations l) {
    final theme = Theme.of(context);
    return [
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
      AppButton(text: l.verify, isLoading: _isLoading, onPressed: _verifyOTP),
      const SizedBox(height: 12),
      Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        children: [
          TextButton(
            onPressed: () {
              setState(() {
                _step = 1;
                _otpController.clear();
              });
            },
            child: Text(l.changeNumber),
          ),
          TextButton(
            onPressed: _resendCountdown > 0 ? null : _sendPhoneOTP,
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

  List<Widget> _buildPasswordStep(AppLocalizations l) {
    return [
      AppTextField(
        label: l.newPassword,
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
      const SizedBox(height: 16),
      AppTextField(
        label: l.confirmNewPassword,
        hint: l.reenterPasswordHint,
        controller: _confirmController,
        isPassword: _obscureConfirm,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _resetPassword(),
        suffixIcon: IconButton(
          icon: Icon(
            _obscureConfirm ? Icons.visibility_off : Icons.visibility,
          ),
          onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
        ),
      ),
      const SizedBox(height: 20),
      AppButton(
        text: l.resetPassword,
        isLoading: _isLoading,
        onPressed: _resetPassword,
      ),
    ];
  }
}
