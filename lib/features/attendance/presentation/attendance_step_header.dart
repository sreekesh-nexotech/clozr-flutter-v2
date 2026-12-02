import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';

/// Number of steps in the attendance check-in flow.
const kAttendanceSteps = 3;

/// The attendance flow's top: back, "Attendance", "Step n of 3" and a
/// segmented progress bar (designs `markattend.png`, `continue.png`).
class AttendanceStepHeader extends StatelessWidget {
  const AttendanceStepHeader({super.key, required this.step});

  /// The step shown, 1…[kAttendanceSteps]; null hides the step count and the
  /// progress bar (the "You're all set" screen).
  final int? step;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(6.w, 4.h, 20.w, 4.h),
          child: Row(
            children: [
              IconButton(
                onPressed: () => context.canPop() ? context.pop() : null,
                icon: Icon(PhosphorIconsRegular.caretLeft,
                    size: 24.r, color: AppColors.textPrimary),
                tooltip: 'Back',
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text('Attendance',
                    style: AppText.custom(
                        size: 18,
                        weight: FontWeight.w700,
                        color: AppColors.textPrimary)),
              ),
              if (step != null)
                Text('Step $step of $kAttendanceSteps',
                    style: AppText.custom(
                        size: 13,
                        weight: FontWeight.w500,
                        color: AppColors.textMuted)),
            ],
          ),
        ),
        if (step != null)
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 0),
            child: Row(
              children: [
                for (var i = 1; i <= kAttendanceSteps; i++) ...[
                  if (i > 1) SizedBox(width: 6.w),
                  Expanded(
                    child: Container(
                      height: 4.h,
                      decoration: BoxDecoration(
                        color: i <= step!
                            ? AppColors.navy
                            : const Color(0xFFE6E7EB),
                        borderRadius: BorderRadius.circular(2.r),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// The flow's full-width navy primary button.
class AttendancePrimaryButton extends StatelessWidget {
  const AttendancePrimaryButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.icon,
      this.trailingIcon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 52.h,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.navy,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14.r)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20.r, color: AppColors.white),
                SizedBox(width: 8.w),
              ],
              Text(label,
                  style: AppText.custom(
                      size: 16,
                      weight: FontWeight.w700,
                      color: AppColors.white)),
              if (trailingIcon != null) ...[
                SizedBox(width: 8.w),
                Icon(trailingIcon, size: 18.r, color: AppColors.white),
              ],
            ],
          ),
        ),
      );
}
