import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../services/firestore_service.dart';
import '../../services/google_auth_service.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/device_linking_dialog.dart';
import '../../widgets/google_auth_section.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/signup_email_verification_dialog.dart';

/// Screen 05 — تسجيل الدخول (Login Screen)
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;
  bool _isGoogleLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onLogin() async {
    if (_isLoading || _isGoogleLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      final needsVerification =
          await FirestoreService.instance.isEmailVerificationPending();

      if (needsVerification) {
        if (!mounted) return;
        setState(() => _isLoading = false);

        final verified = await showSignUpEmailVerificationDialog(
          context,
          email: FirebaseAuth.instance.currentUser?.email ??
              _emailController.text.trim(),
          startWithCooldown: false,
        );

        if (!mounted) return;

        if (!verified) {
          try {
            await FirebaseAuth.instance.signOut();
          } catch (_) {}

          if (!mounted) return;

          AppSnackBar.show(
            context,
            'يرجى تأكيد بريدك الإلكتروني أولًا للمتابعة',
            type: AppSnackBarType.info,
          );
          return;
        }
      }

      try {
        await FirestoreService.instance.syncEmailFromAuth();
      } catch (_) {
        // Non-blocking: SettingsScreen will retry if transient.
      }

      if (!mounted) return;

      setState(() => _isLoading = false);

      Navigator.pushReplacementNamed(
        context,
        AppRoutes.home,
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      String message;

      switch (e.code) {
        case 'invalid-credential':
          message = 'البريد الإلكتروني أو كلمة المرور غير صحيحة';
          break;

        case 'user-not-found':
          message = 'لا يوجد حساب بهذا البريد الإلكتروني';
          break;

        case 'wrong-password':
          message = 'كلمة المرور غير صحيحة';
          break;

        case 'invalid-email':
          message = 'صيغة البريد الإلكتروني غير صحيحة';
          break;

        case 'user-disabled':
          message = 'تم تعطيل هذا الحساب';
          break;

        case 'too-many-requests':
          message = 'محاولات كثيرة، حاولي مرة أخرى لاحقًا';
          break;

        case 'network-request-failed':
          message = 'تعذر الاتصال بالشبكة، حاولي مرة أخرى';
          break;

        default:
          message = 'حدث خطأ أثناء تسجيل الدخول';
      }

      AppSnackBar.show(
        context,
        message,
        type: AppSnackBarType.error,
      );
    } catch (_) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      AppSnackBar.show(
        context,
        'حدث خطأ غير متوقع، حاولي مرة أخرى',
        type: AppSnackBarType.error,
      );
    }
  }

  Future<void> _onGoogleLogin() async {
    if (_isLoading || _isGoogleLoading) return;

    setState(() => _isGoogleLoading = true);

    try {
      final result = await GoogleAuthService.instance.signInWithGoogle();

      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      if (result == null) return;

      if (result.isNewAccount) {
        final linked = await DeviceLinkingDialog.show(
          context,
          userName: result.displayName,
        );

        if (!mounted) return;

        if (linked) {
          AppSnackBar.show(
            context,
            'تم ربط $kMahdDeviceName بحسابك',
            type: AppSnackBarType.success,
          );
        }

        Navigator.pushReplacementNamed(
          context,
          AppRoutes.infantRegistration,
        );
      } else if (!result.hasChildProfile) {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.infantRegistration,
        );
      } else {
        Navigator.pushReplacementNamed(
          context,
          AppRoutes.home,
        );
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      debugPrint('Google login auth error: ${e.code} | ${e.message}');

      String message;
      switch (e.code) {
        case 'network-request-failed':
          message = 'تعذر الاتصال بالشبكة، حاولي مرة أخرى';
          break;
        case 'account-exists-with-different-credential':
          message = 'هذا البريد مرتبط بطريقة تسجيل دخول أخرى';
          break;
        case 'operation-not-allowed':
          message = 'تسجيل الدخول بحساب Google غير مفعّل حاليًا في إعدادات Firebase';
          break;
        default:
          message = 'تعذر تسجيل الدخول بحساب Google، حاولي مرة أخرى';
      }

      AppSnackBar.show(
        context,
        message,
        type: AppSnackBarType.error,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      debugPrint('Unexpected Google login error: $e');

      AppSnackBar.show(
        context,
        'تعذر تسجيل الدخول بحساب Google، حاولي مرة أخرى',
        type: AppSnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundCream,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(26, 8, 26, 34),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Back button ──────────────────────────────
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _BackButton(
                    onTap: () => Navigator.pop(context),
                  ),
                ),

                const SizedBox(height: 28),

                // ── Logo ────────────────────────────────────
                Center(
                  child: Image.asset(
                    'assets/images/mahd-logo.png',
                    width: 104,
                    fit: BoxFit.contain,
                  ),
                ),

                const SizedBox(height: 30),

                // ── Screen title ─────────────────────────────
                Text(
                  'تسجيل الدخول',
                  style: AppTextStyles.screenTitle,
                ),

                const SizedBox(height: 4),

                Text(
                  'أهلًا بعودتك',
                  style: AppTextStyles.helperText,
                ),

                const SizedBox(height: 24),

                // ── Email ────────────────────────────────────
                AppTextField(
                  label: 'البريد الإلكتروني',
                  hint: 'example@gmail.com',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  textDirection: TextDirection.ltr,
                  onFieldSubmitted: (_) {
                    if (_passwordController.text.isNotEmpty) {
                      _onLogin();
                    }
                  },
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'البريد الإلكتروني مطلوب';
                    }

                    final emailRegex =
                        RegExp(r'^[\w-.]+@([\w-]+\.)+[\w-]{2,4}$');

                    if (!emailRegex.hasMatch(v.trim())) {
                      return 'صيغة البريد الإلكتروني غير صحيحة';
                    }

                    return null;
                  },
                ),

                const SizedBox(height: 14),

                // ── Password ─────────────────────────────────
                AppTextField(
                  label: 'كلمة المرور',
                  hint: '••••••••',
                  isPassword: true,
                  controller: _passwordController,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _onLogin(),
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'كلمة المرور مطلوبة';
                    }

                    return null;
                  },
                ),

                // ── Forgot password link ──────────────────────
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () {
                      Navigator.pushNamed(
                        context,
                        AppRoutes.forgotPassword,
                        arguments: _emailController.text.trim(),
                      );
                    },
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                      ),
                      foregroundColor: AppColors.primary,
                    ),
                    child: Text(
                      'نسيت كلمة المرور؟',
                      style: AppTextStyles.helperText.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w500,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                // ── Login button ─────────────────────────────
                PrimaryButton(
                  label: 'دخول',
                  onPressed: _onLogin,
                  isLoading: _isLoading,
                ),

                const SizedBox(height: 18),

                // ── Google auth option ───────────────────────
                GoogleAuthSection(
                  onPressed: _onGoogleLogin,
                  isLoading: _isGoogleLoading,
                  label: 'المتابعة باستخدام حساب Google',
                ),

                const SizedBox(height: 20),

                // ── Sign-up link ─────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'ليس لديك حساب؟ ',
                      style: AppTextStyles.helperText.copyWith(
                        fontSize: 12.5,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pushReplacementNamed(
                        context,
                        AppRoutes.signUp,
                      ),
                      child: Text(
                        'إنشاء حساب',
                        style: AppTextStyles.helperText.copyWith(
                          fontSize: 12.5,
                          color: AppColors.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────
//  Back button — beige pill with RTL-aware chevron
// ────────────────────────────────────────────────────────────────

class _BackButton extends StatelessWidget {
  const _BackButton({
    required this.onTap,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: const Color(0xFFF4E8DE),
          borderRadius: BorderRadius.circular(14),
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.chevron_right,
          color: AppColors.textPrimary,
          size: 22,
        ),
      ),
    );
  }
}
