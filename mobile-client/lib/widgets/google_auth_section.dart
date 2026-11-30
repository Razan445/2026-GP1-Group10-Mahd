import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

/// Divider ("أو") + styled Google sign-in button used on Login & Sign-Up screens.
class GoogleAuthSection extends StatelessWidget {
  const GoogleAuthSection({
    super.key,
    required this.onPressed,
    this.isLoading = false,
    this.label = 'المتابعة باستخدام حساب Google',
  });

  final VoidCallback onPressed;
  final bool isLoading;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Divider(
                color: AppColors.borderBeige,
                thickness: 1,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Text(
                'أو',
                style: AppTextStyles.helperText.copyWith(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const Expanded(
              child: Divider(
                color: AppColors.borderBeige,
                thickness: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: OutlinedButton(
            onPressed: isLoading ? null : onPressed,
            style: OutlinedButton.styleFrom(
              backgroundColor: AppColors.cardSurface,
              foregroundColor: AppColors.textPrimary,
              side: const BorderSide(
                color: AppColors.borderBeige,
                width: 1.2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppColors.primary,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const _GoogleBadgeIcon(),
                      const SizedBox(width: 10),
                      Text(
                        label,
                        style: AppTextStyles.buttonTextDark.copyWith(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _GoogleBadgeIcon extends StatelessWidget {
  const _GoogleBadgeIcon();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.backgroundCream,
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.borderBeige,
          width: 1,
        ),
      ),
      child: const Text(
        'G',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Color(0xFF4285F4),
          height: 1.1,
        ),
      ),
    );
  }
}
