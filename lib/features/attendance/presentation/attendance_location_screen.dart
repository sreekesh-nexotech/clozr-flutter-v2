import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/tracking_controller.dart';
import '../infrastructure/location/location_service.dart';
import 'attendance_step_header.dart';

/// Attendance › step 2 of 3 (design: `assets/continue.png`) — asks for
/// location access with the real system prompt. "While using the app" is
/// enough: tracking starts in the foreground (a location foreground service
/// on Android, the blue indicator on iOS) and keeps running with the screen
/// off. Once allowed it moves on to step 3. After a refusal the screen
/// switches to its blocked state (`dont.png`): a warning and Open settings /
/// Try again.
class AttendanceLocationScreen extends ConsumerStatefulWidget {
  const AttendanceLocationScreen({super.key});

  @override
  ConsumerState<AttendanceLocationScreen> createState() =>
      _AttendanceLocationScreenState();
}

class _AttendanceLocationScreenState
    extends ConsumerState<AttendanceLocationScreen> {
  /// The system prompt was refused.
  bool _denied = false;
  LocationAccess? _access;

  Future<void> _ask() async {
    final loc = ref.read(locationServiceProvider);
    final access = await loc.requestWhileInUse();
    if (!mounted) return;
    if (!access.granted) {
      setState(() {
        _denied = true;
        _access = access;
      });
      return;
    }
    setState(() => _denied = false);
    context.push(Routes.attendanceReminder);
  }

  Future<void> _openSettings() async {
    final loc = ref.read(locationServiceProvider);
    if (_access == LocationAccess.serviceOff) {
      await loc.openLocationSettings();
    } else {
      await loc.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            const AttendanceStepHeader(step: 2),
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
                      child: Icon(PhosphorIconsFill.mapPin,
                          size: 30.r, color: const Color(0xFF1D4ED8)),
                    ),
                    SizedBox(height: 26.h),
                    Text('Allow location access',
                        style: AppText.custom(
                            size: 24,
                            weight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3)),
                    SizedBox(height: 10.h),
                    Text(
                        'Clozr needs your location to record where you '
                        'check in and out, and while you’re checked in.',
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w500,
                            color: AppColors.textCaption,
                            height: 1.45)),
                    SizedBox(height: 22.h),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(14.w, 16.h, 12.w, 16.h),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF4F5F7),
                        borderRadius: BorderRadius.circular(16.r),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: 1.h),
                            child: Icon(PhosphorIconsFill.checkCircle,
                                size: 20.r, color: const Color(0xFF3E8E4A)),
                          ),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Choose “While using the app”',
                                    style: AppText.custom(
                                        size: 15,
                                        weight: FontWeight.w700,
                                        color: AppColors.textPrimary)),
                                SizedBox(height: 4.h),
                                Text(
                                    'Your location is recorded every '
                                    '${ref.watch(trackingControllerProvider).valueOrNull?.config.sampleIntervalSeconds ?? 30} '
                                    'seconds, only between check-in and '
                                    'check-out.',
                                    style: AppText.custom(
                                        size: 13,
                                        weight: FontWeight.w500,
                                        color: AppColors.textCaption,
                                        height: 1.4)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_denied) ...[
                      SizedBox(height: 14.h),
                      const _BlockedNotice(),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding:
                  EdgeInsets.fromLTRB(24.w, 8.h, 24.w, _denied ? 2.h : 16.h),
              child: _denied
                  ? AttendancePrimaryButton(
                      label: 'Open settings',
                      icon: PhosphorIconsRegular.gear,
                      onPressed: _openSettings,
                    )
                  : AttendancePrimaryButton(
                      label: 'Allow location', onPressed: _ask),
            ),
            if (_denied) ...[
              TextButton(
                onPressed: _ask,
                child: Text('Try again',
                    style: AppText.custom(
                        size: 14,
                        weight: FontWeight.w600,
                        color: AppColors.blueBright)),
              ),
              SizedBox(height: 4.h),
            ],
          ],
        ),
      ),
    );
  }
}

/// Amber "Location is required to check in" box shown after a refusal.
class _BlockedNotice extends StatelessWidget {
  const _BlockedNotice();

  static const _ink = Color(0xFF8A4B0F);

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(14.w, 16.h, 12.w, 16.h),
        decoration: BoxDecoration(
          color: const Color(0xFFFDF2E6),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 1.h),
              child: Icon(PhosphorIconsFill.warning,
                  size: 20.r, color: const Color(0xFFD98C34)),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Location is required to check in',
                      style: AppText.custom(
                          size: 15, weight: FontWeight.w700, color: _ink)),
                  SizedBox(height: 4.h),
                  Text(
                      'Check-in stays blocked until you allow location. '
                      'You can turn it on in your phone’s Settings.',
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: _ink,
                          height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );
}
