import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import 'attendance_step_header.dart';

/// Attendance › step 3 of 3 (design: `assets/image.png`) — offers the
/// end-of-day check-out reminder, with a preview of the notification.
/// "Allow notifications" raises the real system prompt (Android 13+ / iOS);
/// the reminder itself is a local notification scheduled at the end of
/// working hours while checked in. Allow, Don't allow and Skip all finish.
class AttendanceReminderScreen extends ConsumerWidget {
  const AttendanceReminderScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = ref.watch(trackingContextProvider).valueOrNull;
    final end = ctx?.endMinutes;
    final workEnd = ctx != null && ctx.restricted && end != null
        ? clockFromMinutes(end)
        : '6:30 PM';
    void done() => context.push(Routes.attendanceAllSet);
    Future<void> allow() async {
      await ref.read(locationServiceProvider).requestNotifications();
      if (context.mounted) done();
    }

    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            const AttendanceStepHeader(step: 3),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24.w, 40.h, 24.w, 24.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 72.r,
                      height: 72.r,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF5FC),
                        borderRadius: BorderRadius.circular(22.r),
                      ),
                      alignment: Alignment.center,
                      child: Icon(PhosphorIconsFill.bellRinging,
                          size: 30.r, color: const Color(0xFF1D4ED8)),
                    ),
                    SizedBox(height: 26.h),
                    Text('Get reminded to check out',
                        style: AppText.custom(
                            size: 24,
                            weight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3)),
                    SizedBox(height: 10.h),
                    Text(
                        'We’ll remind you at the end of working hours if '
                        'you’re still checked in.',
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w500,
                            color: AppColors.textCaption,
                            height: 1.45)),
                    SizedBox(height: 22.h),
                    _NotificationPreview(time: workEnd),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 2.h),
              child: AttendancePrimaryButton(
                  label: 'Allow notifications', onPressed: allow),
            ),
            TextButton(
              onPressed: done,
              child: Text('Skip for now',
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w600,
                      color: AppColors.textMuted)),
            ),
            SizedBox(height: 4.h),
          ],
        ),
      ),
    );
  }
}

/// A look-alike of the phone notification the reminder will send.
class _NotificationPreview extends StatelessWidget {
  const _NotificationPreview({required this.time});

  final String time;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(14.w, 14.h, 14.w, 16.h),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(color: AppColors.borderCardSoft),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFF101828).withOpacity(0.06),
                blurRadius: 24,
                offset: const Offset(0, 10)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 20.r,
                  height: 20.r,
                  decoration: BoxDecoration(
                    color: AppColors.navy,
                    borderRadius: BorderRadius.circular(5.r),
                  ),
                  alignment: Alignment.center,
                  child: Icon(PhosphorIconsFill.mapPin,
                      size: 12.r, color: AppColors.white),
                ),
                SizedBox(width: 8.w),
                Text('Clozr',
                    style: AppText.custom(
                        size: 13,
                        weight: FontWeight.w700,
                        color: AppColors.textSecondary)),
                Text(' · $time',
                    style: AppText.custom(
                        size: 12,
                        weight: FontWeight.w500,
                        color: AppColors.textPlaceholder)),
              ],
            ),
            SizedBox(height: 10.h),
            Text('Check-out reminder',
                style: AppText.custom(
                    size: 15,
                    weight: FontWeight.w700,
                    color: AppColors.textPrimary)),
            SizedBox(height: 3.h),
            Text('Working hours ended at $time. You’re still checked in.',
                style: AppText.custom(
                    size: 13.5,
                    weight: FontWeight.w500,
                    color: AppColors.textCaption,
                    height: 1.35)),
          ],
        ),
      );
}
