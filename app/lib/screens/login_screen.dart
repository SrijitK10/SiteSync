import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart' show kIsWeb;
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

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _isLoading = false;

  // Phone OTP (Android & Web)
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  bool _otpSent = false;
  String? _verificationId;
  int? _resendToken;
  int _resendCountdown = 0;
  bool _preferRecaptcha = false;
  fb.ConfirmationResult? _webConfirmationResult;

  // Email + Password (iOS / macOS / Windows)
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  // Desktop Mobile OTP via browser verification
  bool _useMobileOtp = false;
  DesktopPhoneAuthSession? _desktopOtpSession;

  void _sendOTP() async {
    final l = AppLocalizations.of(context)!;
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
      if (kIsWeb) {
        final confirmationResult =
            await fb.FirebaseAuth.instance.signInWithPhoneNumber(fullPhone);
        if (mounted) {
          setState(() {
            _isLoading = false;
            _otpSent = true;
            _webConfirmationResult = confirmationResult;
            _resendCountdown = 30;
          });
          _startResendTimer();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l.otpSentNotice)),
          );
        }
      } else {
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
      if (kIsWeb && _webConfirmationResult != null) {
        final userCredential = await _webConfirmationResult!.confirm(otp);
        final idToken = await userCredential.user?.getIdToken();
        if (idToken != null && mounted) {
          await ref.read(authProvider.notifier).loginWithFirebaseToken(idToken);
        } else if (mounted) {
          setState(() => _isLoading = false);
        }
      } else {
        final credential = fb.PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: otp,
        );
        await _signInWithCredential(credential);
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

  Future<void> _signInWithCredential(fb.PhoneAuthCredential credential) async {
    try {
      final userCredential =
          await fb.FirebaseAuth.instance.signInWithCredential(credential);
      final idToken = await userCredential.user?.getIdToken();

      if (idToken != null && mounted) {
        await ref.read(authProvider.notifier).loginWithFirebaseToken(idToken);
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
    final phone = _phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.validMobileError)),
      );
      return;
    }

    await DesktopPhoneAuthService.runVerificationFlow(
      phoneNumber: '+91$phone',
      mode: 'login',
      getCurrentSession: () => _desktopOtpSession,
      setSession: (s) => setState(() => _desktopOtpSession = s),
      setLoading: (v) => setState(() => _isLoading = v),
      isMounted: () => mounted,
      onVerified: (idToken) =>
          ref.read(authProvider.notifier).loginWithFirebaseToken(idToken),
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

  void _loginWithPassword() async {
    final l = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.validEmailError)),
      );
      return;
    }
    if (password.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l.enterPasswordError)),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ref.read(authProvider.notifier).loginWithPassword(email, password);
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
    _emailController.dispose();
    _passwordController.dispose();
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
        title: l.welcomeBack,
        subtitle: l.signInToContinue,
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
              ..._buildEmailPasswordFlow(l, showForgotPassword: true)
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
    final isCompact = MediaQuery.of(context).size.height < 720;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(isCompact ? 16 : 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AppCard(
                padding: EdgeInsets.symmetric(
                  vertical: isCompact ? 24 : 28,
                  horizontal: isCompact ? 20 : 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Image.asset(
                        'assets/images/rppl.png',
                        height: isCompact ? 64 : 80,
                        fit: BoxFit.contain,
                      ),
                    ),
                    SizedBox(height: isCompact ? 20 : 28),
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
        text: l.sendOTP,
        isLoading: _isLoading,
        onPressed: _startDesktopOTP,
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l.dontHaveAccount, style: theme.textTheme.bodyMedium),
          TextButton(
            onPressed: () => context.go('/signup'),
            child: Text(l.signUp),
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
        AppButton(text: l.sendOTP, isLoading: _isLoading, onPressed: _sendOTP),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l.dontHaveAccount, style: theme.textTheme.bodyMedium),
            TextButton(
              onPressed: () => context.go('/signup'),
              child: Text(l.signUp),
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
        text: l.verifySignIn,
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
            child: Text(l.changeNumber),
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

  List<Widget> _buildEmailPasswordFlow(
    AppLocalizations l, {
    bool showForgotPassword = true,
  }) {
    final theme = Theme.of(context);

    return [
      AppTextField(
        label: l.emailAddress,
        hint: l.emailHint,
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        textInputAction: TextInputAction.next,
      ),
      const SizedBox(height: 16),
      AppTextField(
        label: l.password,
        hint: l.passwordHint,
        controller: _passwordController,
        isPassword: _obscurePassword,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _loginWithPassword(),
        suffixIcon: IconButton(
          icon: Icon(
            _obscurePassword ? Icons.visibility_off : Icons.visibility,
          ),
          onPressed: () =>
              setState(() => _obscurePassword = !_obscurePassword),
        ),
      ),
      if (showForgotPassword) ...[
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.push('/forgot-password'),
            child: Text(l.forgotPassword),
          ),
        ),
      ],
      const SizedBox(height: 16),
      AppButton(
        text: l.signIn,
        isLoading: _isLoading,
        onPressed: _loginWithPassword,
      ),
      const SizedBox(height: 16),
      Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(l.dontHaveAccount, style: theme.textTheme.bodyMedium),
          TextButton(
            onPressed: () => context.go('/signup'),
            child: Text(l.signUp),
          ),
        ],
      ),
    ];
  }
}
