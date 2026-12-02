import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';

/// One button in a permission prompt; the first is highlighted.
class PermissionOption<T> {
  const PermissionOption(this.label, this.value);
  final String label;
  final T value;
}

/// A look-alike of the system permission dialog (designs
/// `allowlocation.png`, `notification.png`): icon, "Allow **Clozr** to …?"
/// and pill buttons. UI only — an in-app stand-in until the real permission
/// requests are wired. Returns the picked value, or null if dismissed.
Future<T?> showAttendancePermissionPrompt<T>(
  BuildContext context, {
  required IconData icon,
  required String question,
  required List<PermissionOption<T>> options,
}) =>
    showDialog<T>(
      context: context,
      barrierColor: Colors.black.withOpacity(0.45),
      builder: (ctx) => _PermissionPrompt<T>(
          icon: icon, question: question, options: options),
    );

/// What was picked in the location prompt.
enum LocationChoice { whileUsing, onlyThisTime, deny }

/// Location access (design: `assets/allowlocation.png`).
Future<LocationChoice?> showLocationPermissionPrompt(BuildContext context) =>
    showAttendancePermissionPrompt<LocationChoice>(
      context,
      icon: PhosphorIconsFill.mapPin,
      question: 'to access this device’s location?',
      options: const [
        PermissionOption('While using the app', LocationChoice.whileUsing),
        PermissionOption('Only this time', LocationChoice.onlyThisTime),
        PermissionOption('Don’t allow', LocationChoice.deny),
      ],
    );

/// Notifications (design: `assets/notification.png`): true = Allow.
Future<bool?> showNotificationPermissionPrompt(BuildContext context) =>
    showAttendancePermissionPrompt<bool>(
      context,
      icon: PhosphorIconsFill.bell,
      question: 'to send you notifications?',
      options: const [
        PermissionOption('Allow', true),
        PermissionOption('Don’t allow', false),
      ],
    );

class _PermissionPrompt<T> extends StatelessWidget {
  const _PermissionPrompt(
      {required this.icon, required this.question, required this.options});

  final IconData icon;

  /// The words after "Allow Clozr ".
  final String question;
  final List<PermissionOption<T>> options;

  static const _accent = Color(0xFF1D4ED8);

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: const Color(0xFFF3F4F8),
      surfaceTintColor: Colors.transparent,
      insetPadding: EdgeInsets.symmetric(horizontal: 26.w),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28.r)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18.w, 22.h, 18.w, 16.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 26.r, color: _accent),
            SizedBox(height: 14.h),
            Text.rich(
              TextSpan(children: [
                const TextSpan(text: 'Allow '),
                const TextSpan(
                    text: 'Clozr',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                TextSpan(text: ' $question'),
              ]),
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 17,
                  weight: FontWeight.w500,
                  color: AppColors.textPrimary,
                  height: 1.35),
            ),
            SizedBox(height: 12.h),
            for (var i = 0; i < options.length; i++)
              Padding(
                padding: EdgeInsets.only(top: 8.h),
                child: SizedBox(
                  width: double.infinity,
                  height: 46.h,
                  child: TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop(options[i].value),
                    style: TextButton.styleFrom(
                      backgroundColor: i == 0
                          ? const Color(0xFFDDE5F5)
                          : const Color(0xFFE6E7EB),
                      foregroundColor: _accent,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(options[i].label,
                        style: AppText.custom(
                            size: 15, weight: FontWeight.w600, color: _accent)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
