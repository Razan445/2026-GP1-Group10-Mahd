import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../services/firestore_service.dart';
import 'app_snack_bar.dart';
import 'primary_button.dart';

/// Mandatory email verification dialog shown after email/password sign-up
/// (or when an unverified new account tries to sign in).
///
/// Returns `true` only once [User.emailVerified] is confirmed.
Future<bool> showSignUpEmailVerificationDialog(
  BuildContext context, {
  required String email,
  bool startWithCooldown = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.28),
    builder: (_) => _SignUpEmailVerificationDialog(
      email: email,
      startWithCooldown: startWithCooldown,
    ),
  );

  return result ?? false;
}

class _SignUpEmailVerificationDialog extends StatefulWidget {
  const _SignUpEmailVerificationDialog({
    required this.email,
    required this.startWithCooldown,
  });

  final String email;
  final bool startWithCooldown;

  @override
  State<_SignUpEmailVerificationDialog> createState() =>
      _SignUpEmailVerificationDialogState();
}

class _SignUpEmailVerificationDialogState
    extends State<_SignUpEmailVerificationDialog> {
  static const int _resendSeconds = 45;

  bool _isChecking = false;
  bool _isResending = false;
  int _cooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (widget.startWithCooldown) {
      _startCooldown();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();

    setState(() => _cooldown = _resendSeconds);

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      if (_cooldown <= 1) {
        timer.cancel();
      }

      setState(() => _cooldown = _cooldown - 1);
    });
  }

  Future<void> _confirm() async {
    setState(() => _isChecking = true);

    try {
      final user = FirebaseAuth.instance.currentUser;
      await user?.reload();

      final refreshed = FirebaseAuth.instance.currentUser;

      if (refreshed != null && refreshed.emailVerified) {
        await FirestoreService.instance.markEmailVerified();

        if (!mounted) return;
        Navigator.of(context).pop(true);
        return;
      }

      if (!mounted) return;
      setState(() => _isChecking = false);

      AppSnackBar.show(
        context,
        'لم يتم تأكيد البريد بعد، افتحي الرابط في رسالتك ثم اضغطي "تم التأكيد"',
        type: AppSnackBarType.error,
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('Sign-up email verify check error: ${e.code}');

      if (!mounted) return;
      setState(() => _isChecking = false);

      AppSnackBar.show(
        context,
        'تعذر التحقق، حاولي مرة أخرى',
        type: AppSnackBarType.error,
      );
    }
  }

  Future<void> _resend() async {
    setState(() => _isResending = true);

    try {
      await FirebaseAuth.instance.currentUser?.sendEmailVerification();

      if (!mounted) return;
      setState(() => _isResending = false);

      _startCooldown();

      AppSnackBar.show(
        context,
        'تم إرسال رابط التأكيد إلى بريدك الإلكتروني',
        type: AppSnackBarType.success,
      );
    } on FirebaseAuthException catch (e) {
      debugPrint('Sign-up email verify resend error: ${e.code}');

      if (!mounted) return;
      setState(() => _isResending = false);

      AppSnackBar.show(
        context,
        e.code == 'too-many-requests'
            ? 'محاولات كثيرة، انتظري قليلًا ثم حاولي مرة أخرى'
            : 'تعذر إرسال الرابط، حاولي مرة أخرى',
        type: AppSnackBarType.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final canResend = _cooldown <= 0 && !_isResending && !_isChecking;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AppColors.cardSurface,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: AppColors.iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mark_email_unread_outlined,
                    size: 30,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'أكّدي بريدك الإلكتروني أولًا',
                textAlign: TextAlign.center,
                style: AppTextStyles.screenTitle.copyWith(fontSize: 18),
              ),
              const SizedBox(height: 8),
              Text(
                'أرسلنا رابط التحقق إلى',
                textAlign: TextAlign.center,
                style: AppTextStyles.helperText.copyWith(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.backgroundBeige,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderBeige),
                ),
                child: Text(
                  widget.email,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyText.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'افتحي الرسالة واضغطي على رابط التأكيد، ثم ارجعي هنا واضغطي "تم التأكيد" للمتابعة. '
                'إذا لم تجديها، تفقدي مجلد الرسائل غير المرغوب فيها (Spam).',
                textAlign: TextAlign.center,
                style: AppTextStyles.helperText.copyWith(
                  fontSize: 11.5,
                  height: 1.7,
                ),
              ),
              const SizedBox(height: 18),
              PrimaryButton(
                label: 'تم التأكيد',
                onPressed: _isChecking ? () {} : _confirm,
                isLoading: _isChecking,
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: canResend ? _resend : null,
                child: Text(
                  _cooldown > 0
                      ? 'إعادة الإرسال بعد $_cooldown ثانية'
                      : 'إعادة إرسال الرابط',
                  style: AppTextStyles.helperText.copyWith(
                    color: canResend
                        ? AppColors.primary
                        : AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton(
                onPressed: _isChecking
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: Text(
                  'إلغاء',
                  style: AppTextStyles.helperText.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
