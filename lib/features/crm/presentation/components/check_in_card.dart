import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';

/// The attendance card at the top of CRM Home (design: `assets/checkin.png`):
/// a pin tile with a status dot, the state and a hint line, and a navy action
/// button. Presentation only — the caller owns the state and what the button
/// does.
class CheckInCard extends StatelessWidget {
  const CheckInCard({
    super.key,
    this.checkedIn = false,
    this.workStartLabel = '9:30 AM',
    this.checkedInAtLabel,
    this.onPressed,
  });

  /// Whether the user has checked in today.
  final bool checkedIn;

  /// Shown while not checked in: "Working hours start …".
  final String workStartLabel;

  /// Shown once checked in: "Since …".
  final String? checkedInAtLabel;

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final title = checkedIn ? 'Checked in' : 'Not checked in';
    final subtitle = checkedIn
        ? (checkedInAtLabel == null
            ? 'Have a good day'
            : 'Since $checkedInAtLabel')
        : 'Working hours start $workStartLabel';
    final dot = checkedIn ? AppColors.success : const Color(0xFF9CA0A8);

    return Container(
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
          _button(checkedIn ? 'Check out' : 'Check in'),
        ],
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
              color: const Color(0xFFEEF0F5),
              borderRadius: BorderRadius.circular(12.r),
            ),
            alignment: Alignment.center,
            child: Icon(PhosphorIconsFill.mapPin,
                size: 22.r, color: AppColors.navy),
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
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10.r),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 9.h),
          child: Row(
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
