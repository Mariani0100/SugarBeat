import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';
import '../providers/theme_provider.dart';
import '../services/auth_service.dart';
import '../utils/ui_helpers.dart';
import '../widgets/sugarbeat_logo.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback? onToggleView;
  const LoginScreen({super.key, this.onToggleView});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final AuthService _authService = AuthService();

  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isGoogleLoading = false;
  String? _unverifiedEmail;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signInWithEmail(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final bool invalidEmail = email.isEmpty || !email.contains('@');
    final bool emptyPassword = password.isEmpty;

    if (invalidEmail && emptyPassword) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan alamat e-mel dan kata laluan yang sah.'
            : 'Please enter your valid email address and password.',
      );
      return;
    }

    if (invalidEmail) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan alamat e-mel yang sah.'
            : 'Please enter a valid email address.',
      );
      return;
    }

    if (emptyPassword) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Sila masukkan kata laluan anda.'
            : 'Please enter your password.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _unverifiedEmail = null;
    });

    try {
      await _authService.signInWithEmail(email, password);
    } on EmailNotVerifiedException catch (e) {
      if (mounted) {
        setState(() => _unverifiedEmail = e.email);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        String msg = e.message ?? 'Sign in failed.';
        if (e.code == 'invalid-credential' ||
            e.code == 'wrong-password' ||
            e.code == 'user-not-found') {
          msg = isMalay
              ? 'E-mel atau kata laluan tidak tepat.'
              : 'Incorrect email or password.';
        } else if (e.code == 'too-many-requests') {
          msg = isMalay
              ? 'Terlalu banyak percubaan. Sila cuba sebentar lagi.'
              : 'Too many attempts. Please try again shortly.';
        }
        UIHelpers.showError(context, msg);
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Sign in failed: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resendVerification(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      UIHelpers.showError(
        context,
        isMalay
            ? 'Masukkan e-mel dan kata laluan anda dahulu.'
            : 'Enter your email and password first.',
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      await _authService.resendVerificationEmail(email, password);
      if (mounted) {
        UIHelpers.showSuccess(
          context,
          isMalay
              ? 'E-mel pengesahan telah dihantar semula ke $email.'
              : 'Verification email resent to $email.',
        );
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Could not resend email: $e');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _forgotPassword(LanguageProvider lang) async {
    final isMalay = lang.isMalay;
    final dark = UIHelpers.isDark(context);
    final controller =
    TextEditingController(text: _emailController.text.trim());

    final sentEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: dark ? const Color(0xFF14103B) : UIHelpers.cleanWhite,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: UIHelpers.inputBorderColor(context)),
        ),
        title: Text(
          lang.tr('forgot_password'),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: UIHelpers.textMain(context),
          ),
        ),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.emailAddress,
          style: TextStyle(color: UIHelpers.textMain(context)),
          decoration: InputDecoration(
            hintText: lang.tr('enter_email'),
            hintStyle: TextStyle(color: UIHelpers.textMuted(context)),
            filled: true,
            fillColor: dark ? const Color(0xFF1B164A) : UIHelpers.softGrey,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide:
              BorderSide(color: UIHelpers.inputBorderColor(context)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide:
              BorderSide(color: UIHelpers.inputBorderColor(context)),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(lang.tr('cancel'),
                style: TextStyle(color: UIHelpers.textMuted(context))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
              dark ? UIHelpers.rosePink : UIHelpers.deepNavy,
              foregroundColor: UIHelpers.cleanWhite,
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(isMalay ? 'Hantar' : 'Send Reset'),
          ),
        ],
      ),
    );

    if (sentEmail == null || sentEmail.isEmpty) return;
    try {
      await _authService.sendPasswordResetEmail(sentEmail);
      if (mounted) {
        UIHelpers.showSuccess(
          context,
          isMalay
              ? 'Pautan tetapan semula kata laluan telah dihantar ke $sentEmail.'
              : 'Password reset link sent to $sentEmail.',
        );
      }
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(context, 'Reset failed: $e');
      }
    }
  }

  Future<void> _signInWithGoogle(LanguageProvider lang) async {
    setState(() => _isGoogleLoading = true);
    try {
      await _authService.signInWithGoogle();
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(
          context,
          lang.isMalay
              ? 'Log masuk Google gagal. Sila cuba lagi.'
              : 'Google Sign-In failed. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isGoogleLoading = false);
    }
  }

  void _openSignUp() {
    if (widget.onToggleView != null) {
      widget.onToggleView!();
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const RegisterScreen()),
      );
    }
  }

  InputDecoration _clinicalInputDecoration(
      BuildContext context, {
        required String hint,
        required IconData icon,
        required bool dark,
        Widget? suffixIcon,
      }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(
        color: UIHelpers.textMuted(context),
        fontSize: 13,
      ),
      prefixIcon: Icon(icon, size: 18, color: UIHelpers.textMuted(context)),
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: UIHelpers.inputBg(context),
      contentPadding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: UIHelpers.inputBorderColor(context)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(10)),
        borderSide: BorderSide(
          color: dark ? UIHelpers.rosePink : UIHelpers.deepNavy,
          width: 1.5,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final theme = context.watch<ThemeProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Stack(
          children: [
            // 1. SCROLLABLE LOGIN CONTENT
            SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 48, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: SugarBeatLogo(size: 86, showWordmark: true),
                    ),
                    const SizedBox(height: 24),

                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: UIHelpers.clinicalCardDecoration(
                        context,
                        borderRadius: 18,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            lang.tr('login'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.textMain(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            lang.tr('tagline_login'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: UIHelpers.textMuted(context),
                            ),
                          ),
                          const SizedBox(height: 18),

                          if (_unverifiedEmail != null) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: dark
                                    ? const Color(0xFF2D1E08)
                                    : UIHelpers.pastelOrange,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: UIHelpers.warningOrange
                                      .withValues(alpha: 0.55),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      const Icon(
                                          Icons.mark_email_unread_outlined,
                                          size: 16,
                                          color: UIHelpers.warningOrange),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          isMalay
                                              ? 'E-mel Belum Disahkan'
                                              : 'Email Not Verified',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w800,
                                            color: UIHelpers.warningOrange,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    isMalay
                                        ? 'Sila klik pautan pengesahan yang dihantar ke $_unverifiedEmail sebelum log masuk.'
                                        : 'Please verify $_unverifiedEmail from your inbox before signing in.',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: UIHelpers.textMain(context),
                                      height: 1.35,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: _isLoading
                                        ? null
                                        : () => _resendVerification(lang),
                                    child: Text(
                                      isMalay
                                          ? 'Hantar semula e-mel pengesahan'
                                          : 'Resend verification email',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: UIHelpers.secondaryAdaptive(
                                            context),
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: UIHelpers.textMain(context),
                            ),
                            decoration: _clinicalInputDecoration(
                              context,
                              hint: isMalay
                                  ? 'Alamat E-mel'
                                  : 'Email Address',
                              icon: Icons.email_outlined,
                              dark: dark,
                            ),
                          ),
                          const SizedBox(height: 12),

                          TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: UIHelpers.textMain(context),
                            ),
                            decoration: _clinicalInputDecoration(
                              context,
                              hint: lang.tr('password'),
                              icon: Icons.lock_outline_rounded,
                              dark: dark,
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 18,
                                  color: UIHelpers.textMuted(context),
                                ),
                                onPressed: () => setState(
                                        () => _obscurePassword = !_obscurePassword),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),

                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => _forgotPassword(lang),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                lang.tr('forgot_password'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: UIHelpers.secondaryAdaptive(context),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),

                          ElevatedButton(
                            onPressed: _isLoading
                                ? null
                                : () => _signInWithEmail(lang),
                            style: ElevatedButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              backgroundColor: dark
                                  ? UIHelpers.rosePink
                                  : UIHelpers.deepNavy,
                              foregroundColor: UIHelpers.cleanWhite,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: _isLoading
                                ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                color: UIHelpers.cleanWhite,
                                strokeWidth: 2.2,
                              ),
                            )
                                : Text(
                              lang.tr('login'),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          Row(
                            children: [
                              Expanded(
                                child: Divider(
                                  color: UIHelpers.inputBorderColor(context),
                                ),
                              ),
                              Padding(
                                padding:
                                const EdgeInsets.symmetric(horizontal: 10),
                                child: Text(
                                  isMalay ? 'ATAU' : 'OR',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: UIHelpers.textMuted(context),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  color: UIHelpers.inputBorderColor(context),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),

                          OutlinedButton(
                            onPressed: _isGoogleLoading
                                ? null
                                : () => _signInWithGoogle(lang),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(46),
                              backgroundColor: UIHelpers.inputBg(context),
                              side: BorderSide(
                                  color: UIHelpers.inputBorderColor(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: _isGoogleLoading
                                ? SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(
                                color: UIHelpers.primaryAdaptive(context),
                                strokeWidth: 2.0,
                              ),
                            )
                                : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: dark
                                        ? UIHelpers.cleanWhite
                                        : UIHelpers.softGrey,
                                    borderRadius:
                                    BorderRadius.circular(4),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      'G',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF4285F4),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  isMalay
                                      ? 'Log Masuk dengan Google'
                                      : 'Sign in with Google',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: UIHelpers.textMain(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          Center(
                            child: TextButton(
                              onPressed: _openSignUp,
                              child: Text.rich(
                                TextSpan(
                                  text: lang.tr('new_here'),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: UIHelpers.textMuted(context),
                                    fontWeight: FontWeight.w600,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: isMalay
                                          ? 'Daftar di sini'
                                          : 'Sign up here',
                                      style: TextStyle(
                                        color: UIHelpers.secondaryAdaptive(
                                            context),
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    Text(
                      isMalay
                          ? 'Aplikasi ini membantu pemantauan kendiri dan tidak menggantikan nasihat atau diagnosis doktor bertauliah.'
                          : 'This app supports self-monitoring and does not replace medical diagnosis or advice from a registered doctor.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10,
                        color: UIHelpers.textMuted(context),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. TOP-RIGHT QUICK THEME & LANGUAGE CONTROLS
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 10.0, right: 14.0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () => theme.toggleTheme(!theme.isDarkMode),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF14103B)
                                : UIHelpers.softGrey,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: UIHelpers.headerBorderColor(context),
                              width: 1.0,
                            ),
                          ),
                          child: Icon(
                            theme.isDarkMode
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                            color: UIHelpers.headerFg(context),
                            size: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => lang.toggleLanguage(!lang.isMalay),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: dark
                                ? const Color(0xFF14103B)
                                : UIHelpers.softGrey,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: UIHelpers.headerBorderColor(context),
                              width: 1.0,
                            ),
                          ),
                          child: Text(
                            isMalay ? 'BM' : 'EN',
                            style: TextStyle(
                              color: UIHelpers.headerFg(context),
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}