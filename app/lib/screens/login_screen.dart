import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/desktop_auth_shell.dart';
import '../state/auth_provider.dart';
import '../services/platform_utils.dart';
import '../services/phone_auth_service.dart';
import '../l10n/app_localizations.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  // Shared
  bool _isLoading = false;

  // Phone OTP (Android)
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  bool _otpSent = false;
  String? _verificationId;
  int? _resendToken;
  int _resendCountdown = 0;
  bool _preferRecaptcha = false;
  fb.ConfirmationResult? _webConfirmationResult;

  // Email + Password (iOS)
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  // ── PHONE OTP FLOW (Android) ──────────────────────────────────

  void _sendOTP() async {
    final l = AppLocalizations.of(context)!;
    final phone = _phoneController.text.trim();
    if (phone.isEmpty || phone.length < 10) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.validMobileError)));
      return;
    }

    final fullPhone = '+91$phone';
    setState(() => _isLoading = true);

    try {
      if (kIsWeb) {
        final confirmationResult = await fb.FirebaseAuth.instance.signInWithPhoneNumber(fullPhone);
        if (mounted) {
          setState(() {
            _isLoading = false;
            _otpSent = true;
            _webConfirmationResult = confirmationResult;
            _resendCountdown = 30;
          });
          _startResendTimer();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('OTP sent. Please check your messages.')),
          );
        }
      } else {
        await PhoneAuthService.verifyPhoneNumber(
          phoneNumber: fullPhone,
          preferRecaptcha: _preferRecaptcha,
          verificationCompleted: (fb.PhoneAuthCredential credential) async {
            await _signInWithCredential(credential);
          },
          verificationFailed:
              (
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
                const SnackBar(content: Text('OTP sent. Please check your messages.')),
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.enterOTPError)));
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
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  Future<void> _signInWithCredential(fb.PhoneAuthCredential credential) async {
    try {
      final userCredential = await fb.FirebaseAuth.instance
          .signInWithCredential(credential);
      final idToken = await userCredential.user?.getIdToken();

      if (idToken != null && mounted) {
        await ref.read(authProvider.notifier).loginWithFirebaseToken(idToken);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  // ── EMAIL + PASSWORD FLOW (iOS) ───────────────────────────────

  void _loginWithPassword() async {
    final l = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.validEmailError)));
      return;
    }
    if (password.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.enterPasswordError)));
      return;
    }

    setState(() => _isLoading = true);

    try {
      await ref.read(authProvider.notifier).loginWithPassword(email, password);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(extractErrorMessage(e))));
      }
    }
  }

  // ──────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final showPasswordAuth = usesPasswordAuth;

    if (isWindowsDesktop) {
      return DesktopAuthShell(
        logoAsset: 'assets/images/rppl.png',
        title: 'Welcome back',
        subtitle:
            'Access projects, tasks, and team activity through a Windows workspace tuned for fast desktop navigation.',
        panelTitle: 'Project operations with a clearer desktop rhythm',
        panelSubtitle:
            'This Windows experience emphasizes calm hierarchy, stronger contrast, and faster movement between the decisions your team makes every day.',
        highlights: const [
          DesktopAuthHighlight(
            icon: Icons.dashboard_customize_rounded,
            title: 'Focused layouts',
            description:
                'Stronger spacing and clearer grouping reduce scan time across dense project screens.',
          ),
          DesktopAuthHighlight(
            icon: Icons.speed_rounded,
            title: 'Faster actions',
            description:
                'Desktop-friendly controls keep common actions obvious without crowding the interface.',
          ),
          DesktopAuthHighlight(
            icon: Icons.visibility_rounded,
            title: 'Better visibility',
            description:
                'More deliberate contrast and surfacing make key information easier to track at a glance.',
          ),
        ],
        form: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _buildEmailPasswordFlow(showForgotPassword: false),
        ),
        footer: Text(
          'Use the email and password provisioned for your account. Password recovery is handled through verified mobile recovery flows.',
          style: AppTheme.body.copyWith(
            color: AppTheme.textSecondary,
            height: 1.45,
          ),
        ),
      );
    }

    final screenHeight = MediaQuery.of(context).size.height;
    final isCompact = screenHeight < 720;
    final logoHeight = isCompact ? 68.0 : 96.0;
    final logoSpacing = isCompact ? 20.0 : 36.0;
    final cardPadding = EdgeInsets.symmetric(
      vertical: isCompact ? 24.0 : 32.0,
      horizontal: isCompact ? 20.0 : 24.0,
    );

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: EdgeInsets.all(isCompact ? 16.0 : 24.0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 450),
              child: AppCard(
                padding: cardPadding,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Image.asset(
                      'assets/images/rppl.png',
                      height: logoHeight,
                      fit: BoxFit.contain,
                    ),
                    SizedBox(height: logoSpacing),

                    if (showPasswordAuth)
                      ..._buildEmailPasswordFlow()
                    else
                      ..._buildPhoneOTPFlow(),
                    if (!showPasswordAuth) ...[
                      const SizedBox(height: 16),
                      Text(
                        'This site is protected by reCAPTCHA and the Google Privacy Policy and Terms of Service apply.',
                        textAlign: TextAlign.center,
                        style: AppTheme.label.copyWith(fontSize: 10),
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

  // ── PHONE OTP UI (Android) ────────────────────────────────────

  List<Widget> _buildPhoneOTPFlow() {
    final l = AppLocalizations.of(context)!;
    if (!_otpSent) {
      return [
        Text(l.mobileNumber, style: AppTheme.label),
        const SizedBox(height: 8),
        TextField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          style: AppTheme.body,
          decoration: InputDecoration(
            prefixText: '+91  ',
            prefixStyle: AppTheme.body.copyWith(fontWeight: FontWeight.bold),
            hintText: l.mobileNumberHint,
            counterText: '',
            filled: true,
            fillColor: AppTheme.background,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
        ),
        const SizedBox(height: 24),
        AppButton(text: l.sendOTP, isLoading: _isLoading, onPressed: _sendOTP),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(l.dontHaveAccount),
            TextButton(
              onPressed: () => context.go('/signup'),
              child: Text(l.signUp),
            ),
          ],
        ),
      ];
    } else {
      return [
        Text(
          'OTP sent to +91 ${_phoneController.text}',
          textAlign: TextAlign.center,
          style: AppTheme.body.copyWith(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 20),
        Text(l.enterOTP, style: AppTheme.label),
        const SizedBox(height: 8),
        TextField(
          controller: _otpController,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textAlign: TextAlign.center,
          style: AppTheme.heading.copyWith(fontSize: 24, letterSpacing: 8),
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: AppTheme.background,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
          ),
        ),
        const SizedBox(height: 24),
        AppButton(
          text: l.verifySignIn,
          isLoading: _isLoading,
          onPressed: _verifyOTP,
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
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
            const SizedBox(width: 16),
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
  }

  // ── EMAIL + PASSWORD UI (iOS) ─────────────────────────────────

  List<Widget> _buildEmailPasswordFlow({bool showForgotPassword = true}) {
    final l = AppLocalizations.of(context)!;
    return [
      Text(l.emailAddress, style: AppTheme.label),
      const SizedBox(height: 8),
      TextField(
        controller: _emailController,
        keyboardType: TextInputType.emailAddress,
        style: AppTheme.body,
        decoration: InputDecoration(
          hintText: l.emailHint,
          filled: true,
          fillColor: AppTheme.background,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(l.password, style: AppTheme.label),
      const SizedBox(height: 8),
      TextField(
        controller: _passwordController,
        obscureText: _obscurePassword,
        style: AppTheme.body,
        decoration: InputDecoration(
          hintText: l.passwordHint,
          filled: true,
          fillColor: AppTheme.background,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
          suffixIcon: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility_off : Icons.visibility,
            ),
            onPressed: () =>
                setState(() => _obscurePassword = !_obscurePassword),
          ),
        ),
      ),
      const SizedBox(height: 8),
      if (showForgotPassword)
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.push('/forgot-password'),
            child: Text(l.forgotPassword),
          ),
        ),
      SizedBox(height: showForgotPassword ? 16 : 12),
      AppButton(
        text: l.signIn,
        isLoading: _isLoading,
        onPressed: _loginWithPassword,
      ),
      const SizedBox(height: 20),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(l.dontHaveAccount),
          TextButton(
            onPressed: () => context.go('/signup'),
            child: Text(l.signUp),
          ),
        ],
      ),
    ];
  }
}
