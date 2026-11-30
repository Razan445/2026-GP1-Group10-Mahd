import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../services/firestore_service.dart';
import '../../services/google_auth_service.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/google_auth_section.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/app_snack_bar.dart';
import '../../widgets/device_linking_dialog.dart';
import '../../widgets/signup_email_verification_dialog.dart';

/// Screen 03 — إنشاء حساب (Sign-Up Screen)
///
/// Full registration form: Full Name, Email,
/// Password (with visibility toggle), Confirm Password,
/// plus a primary "إنشاء الحساب" button.
class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _isLoading = false;
  bool _isGoogleLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isLoading || _isGoogleLoading) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final credential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      final user = credential.user;

      if (user == null) {
        throw Exception('User was not created.');
      }

      final displayName = _nameController.text.trim();
      final email = _emailController.text.trim();

      await user.updateDisplayName(displayName);

      await FirestoreService.instance.createAccount(
        displayName: displayName,
        email: email,
        emailVerificationRequired: true,
      );

      await user.sendEmailVerification();

      if (!mounted) return;

      setState(() => _isLoading = false);

      final verified = await showSignUpEmailVerificationDialog(
        context,
        email: email,
      );

      if (!mounted) return;

      if (!verified) {
        try {
          await FirebaseAuth.instance.signOut();
        } catch (_) {}

        if (!mounted) return;

        AppSnackBar.show(
          context,
          'يرجى تأكيد بريدك الإلكتروني أولًا لتتمكني من تسجيل الدخول',
          type: AppSnackBarType.info,
        );
        return;
      }

      AppSnackBar.show(
        context,
        'تم تأكيد البريد الإلكتروني وإنشاء الحساب بنجاح!',
        type: AppSnackBarType.success,
      );

      // نافذة محاكاة ربط جهاز «نبض مهد» بحساب المستخدمة
      final linked = await DeviceLinkingDialog.show(
        context,
        userName: displayName,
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
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      debugPrint(
        'FirebaseAuthException: ${e.code} | ${e.message}',
      );

      String message;

      switch (e.code) {
        case 'email-already-in-use':
          message = 'البريد الإلكتروني مستخدم مسبقًا';
          break;

        case 'invalid-email':
          message = 'صيغة البريد الإلكتروني غير صحيحة';
          break;

        case 'weak-password':
          message = 'كلمة المرور ضعيفة';
          break;

        case 'network-request-failed':
          message = 'تعذر الاتصال بالشبكة، حاولي مرة أخرى';
          break;

        default:
          message = 'حدث خطأ أثناء إنشاء الحساب';
      }

      AppSnackBar.show(
        context,
        message,
        type: AppSnackBarType.error,
      );
    } on FirebaseException catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      debugPrint(
        'FirebaseException: ${e.code} | ${e.message}',
      );

      AppSnackBar.show(
        context,
        'حدث خطأ أثناء حفظ بيانات الحساب',
        type: AppSnackBarType.error,
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _isLoading = false);

      debugPrint('Unexpected sign-up error: $e');

      AppSnackBar.show(
        context,
        'حدث خطأ غير متوقع، حاولي مرة أخرى',
        type: AppSnackBarType.error,
      );
    }
  }

  Future<void> _signUpWithGoogle() async {
    if (_isLoading || _isGoogleLoading) return;

    setState(() => _isGoogleLoading = true);

    try {
      final result = await GoogleAuthService.instance.signInWithGoogle();

      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      if (result == null) return;

      if (result.isNewAccount) {
        AppSnackBar.show(
          context,
          'تم إنشاء الحساب بنجاح!',
          type: AppSnackBarType.success,
        );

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

      debugPrint('Google sign-up auth error: ${e.code} | ${e.message}');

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
          message = 'تعذر التسجيل بحساب Google، حاولي مرة أخرى';
      }

      AppSnackBar.show(
        context,
        message,
        type: AppSnackBarType.error,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGoogleLoading = false);

      debugPrint('Unexpected Google sign-up error: $e');

      AppSnackBar.show(
        context,
        'تعذر التسجيل بحساب Google، حاولي مرة أخرى',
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
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _BackButton(
                    onTap: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'إنشاء حساب',
                  style: AppTextStyles.screenTitle,
                ),
                const SizedBox(height: 4),
                Text(
                  'أدخلي بياناتك للبدء مع مهد',
                  style: AppTextStyles.helperText,
                ),
                const SizedBox(height: 20),
                AppTextField(
                  label: 'الاسم الكامل',
                  hint: 'رزان القحطاني',
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  validator: Validators.arabicFullName,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'البريد الإلكتروني',
                  hint: 'example@gmail.com',
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  textDirection: TextDirection.ltr,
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
                AppTextField(
                  label: 'كلمة المرور',
                  hint: '••••••••',
                  isPassword: true,
                  controller: _passwordController,
                  textInputAction: TextInputAction.next,
                  helperText:
                      '٨ أحرف على الأقل تشمل حرفًا كبيرًا وصغيرًا ورقمًا ورمزًا خاصًا',
                  validator: Validators.password,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  label: 'تأكيد كلمة المرور',
                  hint: '••••••••',
                  isPassword: true,
                  controller: _confirmController,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  validator: (v) {
                    if (v == null || v.isEmpty) {
                      return 'تأكيد كلمة المرور مطلوب';
                    }

                    if (v != _passwordController.text) {
                      return 'كلمتا المرور غير متطابقتين';
                    }

                    return null;
                  },
                ),
                const SizedBox(height: 24),
                PrimaryButton(
                  label: 'إنشاء الحساب',
                  onPressed: _submit,
                  isLoading: _isLoading,
                ),
                const SizedBox(height: 18),
                GoogleAuthSection(
                  onPressed: _signUpWithGoogle,
                  isLoading: _isGoogleLoading,
                  label: 'التسجيل باستخدام حساب Google',
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'لديك حساب؟ ',
                      style: AppTextStyles.helperText.copyWith(
                        fontSize: 12.5,
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pushNamed(
                        context,
                        AppRoutes.login,
                      ),
                      child: Text(
                        'تسجيل الدخول',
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
