import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/router/routes.dart';
import '../application/attendance_setup_store.dart';
import 'attendance_step_header.dart';

/// End of the attendance setup (design: `assets/allset.png`), reached from
/// step 3 whatever was answered about notifications. Reaching it marks the
/// one-time setup done for this user, so CRM Home's Check in opens My
/// Attendance directly from then on.
class AttendanceAllSetScreen extends ConsumerStatefulWidget {
  const AttendanceAllSetScreen({super.key});

  @override
  ConsumerState<AttendanceAllSetScreen> createState() =>
      _AttendanceAllSetScreenState();
}

class _AttendanceAllSetScreenState
    extends ConsumerState<AttendanceAllSetScreen> {
  @override
  void initState() {
    super.initState();
    AttendanceSetupStore.markDone(attendanceUserId(ref));
  }

  /// Leaves the setup behind: CRM Home with My Attendance on top, so Back
  /// from My Attendance returns home rather than into the setup steps.
  void _goToMyAttendance() {
    final router = GoRouter.of(context);
    router.go(Routes.home);
    router.push(Routes.myAttendance);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            const AttendanceStepHeader(step: null),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(32.w, 56.h, 32.w, 24.h),
                child: Column(
                  children: [
                    Container(
                      width: 86.r,
                      height: 86.r,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F3EA),
                        borderRadius: BorderRadius.circular(26.r),
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 38.r,
                        height: 38.r,
                        decoration: const BoxDecoration(
                          color: Color(0xFF3E8E4A),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(PhosphorIconsBold.check,
                            size: 20.r, color: AppColors.white),
                      ),
                    ),
                    SizedBox(height: 26.h),
                    Text('You’re all set',
                        textAlign: TextAlign.center,
                        style: AppText.custom(
                            size: 24,
                            weight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3)),
                    SizedBox(height: 12.h),
                    Text(
                        'Swipe to check in from My Attendance when you '
                        'start work. Location sharing stops when you check '
                        'out.',
                        textAlign: TextAlign.center,
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w500,
                            color: AppColors.textCaption,
                            height: 1.45)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 16.h),
              child: AttendancePrimaryButton(
                label: 'Go to My Attendance',
                trailingIcon: PhosphorIconsRegular.arrowRight,
                onPressed: _goToMyAttendance,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
