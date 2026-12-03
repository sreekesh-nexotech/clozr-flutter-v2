import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';

/// The attendance card at the top of CRM Home (designs M1 "Not checked in"
/// and M2 "Checked in"): a pin tile with a status dot, the state and a hint
/// line, and either a navy Check in button or — once checked in — a chevron
/// that opens My Attendance. Presentation only — the caller owns the state
/// and what the taps do.
class CheckInCard extends StatelessWidget {
  const CheckInCard({
    super.key,
    this.checkedIn = false,
    this.title,
    this.subtitle,
    this.workStartLabel,
    this.busy = false,
    this.onPressed,
    this.onTap,
  });

  /// Whether the user is checked in right now.
  final bool checkedIn;

  /// Overrides the state line ("Checked in · 4h 36m").
  final String? title;

  /// Overrides the hint line ("Location on · Near Kakkanad").
  final String? subtitle;

  /// Shown while not checked in: "Working hours start …".
  final String? workStartLabel;

  /// Check-in in progress: the button shows a spinner.
  final bool busy;

  /// The Check in button (not checked in).
  final VoidCallback? onPressed;

  /// The whole card (checked in) — opens My Attendance.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final title =
        this.title ?? (checkedIn ? 'Checked in' : 'Not checked in');
    final subtitle = this.subtitle ??
        (checkedIn
            ? 'Have a good day'
            : (workStartLabel == null
                ? 'Check in when you start work'
                : 'Working hours start $workStartLabel'));
    final dot = checkedIn ? AppColors.success : const Color(0xFF9CA0A8);

    final card = Container(
      padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 12.h),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.borderCardSoft),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF101828).withOpacity(0.04),
              blurRadius: 2,
              offset: const Offset(0, 1)),
          BoxShadow(
              color: const Color(0xFF101828).withOpacity(0.05),
              blurRadius: 24,
              offset: const Offset(0, 10)),
        ],
      ),
      child: Row(
        children: [
          _pinTile(dot),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.custom(
                        size: 16,
                        weight: FontWeight.w700,
                        color: AppColors.textPrimary)),
                SizedBox(height: 2.h),
                // One line like the design; shrinks a little on narrow
                // phones instead of wrapping or cutting the time off.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(subtitle,
                      maxLines: 1,
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          if (checkedIn)
            Icon(PhosphorIconsRegular.caretRight,
                size: 18.r, color: AppColors.textMuted)
          else
            _button('Check in'),
        ],
      ),
    );
    if (onTap == null) return card;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16.r),
        child: card,
      ),
    );
  }

  Widget _pinTile(Color dot) {
    final size = 42.r;
    return SizedBox(
      width: size + 4.r,
      height: size + 4.r,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              // Green once checked in (M2), blue-grey before (M1).
              color: checkedIn
                  ? const Color(0xFFE7F4EC)
                  : const Color(0xFFEEF2FB),
              borderRadius: BorderRadius.circular(12.r),
            ),
            alignment: Alignment.center,
            child: Icon(PhosphorIconsRegular.mapPin,
                size: 22.r,
                color: checkedIn ? AppColors.success : AppColors.navy),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 13.r,
              height: 13.r,
              decoration: BoxDecoration(
                color: dot,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.white, width: 2.r),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(String label) {
    return Material(
      color: AppColors.navy,
      borderRadius: BorderRadius.circular(10.r),
      child: InkWell(
        onTap: busy ? null : onPressed,
        borderRadius: BorderRadius.circular(10.r),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 9.h),
          child: busy
              ? SizedBox(
                  width: 62.w,
                  height: 17.h,
                  child: Center(
                    child: SizedBox(
                      width: 15.r,
                      height: 15.r,
                      child: const CircularProgressIndicator(
                          strokeWidth: 2, color: AppColors.white),
                    ),
                  ),
                )
              : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: AppText.custom(
                      size: 13,
                      weight: FontWeight.w700,
                      color: AppColors.white)),
              SizedBox(width: 4.w),
              Icon(PhosphorIconsBold.arrowRight,
                  size: 13.r, color: AppColors.white),
            ],
          ),
        ),
      ),
    );
  }
}
