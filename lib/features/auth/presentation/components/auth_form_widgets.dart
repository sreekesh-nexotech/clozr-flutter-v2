import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../../../../app/config/constants.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import 'login_backdrop.dart';

/// The signed-out screens' shared frame: the animated backdrop, the Clozr
/// lockup, and the white card holding [title], [subtitle] and [children].
/// Sign-in, forgot-password and reset-password all render through it so they
/// stay visually identical.
class AuthCardShell extends StatelessWidget {
  const AuthCardShell({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: Stack(
        children: [
          const Positioned.fill(child: LoginBackdrop()),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 32.h),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 400.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand lockup, centred above the card like the webapp's
                      // sign-in header. The logo sits on a square transparent
                      // canvas, so Align + ClipRect trim it to the artwork.
                      Center(
                        child: ClipRect(
                          child: Align(
                            widthFactor: 0.88,
                            heightFactor: 0.47,
                            child: Image.asset(
                              'assets/Clozr-Regular-1080px.png',
                              height: 40.h / 0.47,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.medium,
                              semanticLabel: AppConstants.brandName,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 24.h),
                      Container(
                        padding: EdgeInsets.fromLTRB(22.w, 26.h, 22.w, 22.h),
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(16.r),
                          border: Border.all(color: AppColors.bgSubtle),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.navy.withOpacity(0.06),
                              blurRadius: 24,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(title,
                                textAlign: TextAlign.center,
                                style: AppText.h1()),
                            SizedBox(height: 4.h),
                            Text(subtitle,
                                textAlign: TextAlign.center,
                                style: AppText.bodyMuted()),
                            SizedBox(height: 22.h),
                            ...children,
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon + message banner (webapp's info / danger / success alert), tinted by
/// [color].
class AuthNotice extends StatelessWidget {
  const AuthNotice(this.message,
      {super.key, required this.icon, required this.color, this.body});

  final String message;
  final IconData icon;
  final Color color;

  /// Rich content in place of [message] (e.g. a bolded address).
  final InlineSpan? body;

  @override
  Widget build(BuildContext context) {
    final style = AppText.caption(color: color);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 1.h),
            child: Icon(icon, size: 16.r, color: color),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: body == null
                ? Text(message, style: style)
                : Text.rich(TextSpan(style: style, children: [body!])),
          ),
        ],
      ),
    );
  }
}

/// Labelled text field in the sign-in style.
class AuthTextField extends StatelessWidget {
  const AuthTextField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.enabled = true,
    this.obscure = false,
    this.keyboard,
    this.suffix,
    this.onSubmitted,
    this.onChanged,
    this.autofill,
    this.action,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool enabled;
  final bool obscure;
  final TextInputType? keyboard;
  final Widget? suffix;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;
  final TextInputAction? action;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10.r),
          borderSide: BorderSide(color: c, width: w),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppText.captionStrong(color: AppColors.textSecondary)),
        SizedBox(height: 6.h),
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboard,
          textInputAction: action,
          autofillHints: autofill,
          enabled: enabled,
          onSubmitted: onSubmitted,
          onChanged: onChanged,
          style: AppText.body(),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body(color: AppColors.textPlaceholder),
            filled: true,
            fillColor: AppColors.bgPage,
            suffixIcon: suffix,
            contentPadding:
                EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
            border: border(AppColors.borderInput),
            enabledBorder: border(AppColors.borderInput),
            disabledBorder: border(AppColors.bgSubtle),
            focusedBorder: border(AppColors.blueBright, 1.5),
          ),
        ),
      ],
    );
  }
}

/// Show/hide toggle for a password [AuthTextField].
class PasswordVisibilityToggle extends StatelessWidget {
  const PasswordVisibilityToggle(
      {super.key, required this.obscured, required this.onToggle});

  final bool obscured;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onToggle,
      tooltip: obscured ? 'Show password' : 'Hide password',
      icon: Icon(
        obscured ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 18.r,
        color: AppColors.textMuted,
      ),
    );
  }
}

/// Full-width navy CTA; shows a spinner while [busy].
class AuthPrimaryButton extends StatelessWidget {
  const AuthPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;

  /// Null disables the button.
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48.h,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.navy,
          disabledBackgroundColor: AppColors.navy.withOpacity(0.45),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10.r),
          ),
        ),
        child: busy
            ? SizedBox(
                width: 20.r,
                height: 20.r,
                child: const CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.white,
                ),
              )
            : Text(label, style: AppText.bodyStrong(color: AppColors.white)),
      ),
    );
  }
}

/// Bright-blue text link ("Forgot password?", "Back to sign in").
class AuthTextLink extends StatelessWidget {
  const AuthTextLink(this.label, {super.key, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      child: Text(label,
          style: AppText.captionStrong(color: AppColors.blueBright)),
    );
  }
}
