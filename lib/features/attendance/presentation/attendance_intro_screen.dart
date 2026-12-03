import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../app/router/routes.dart';
import 'attendance_step_header.dart';

/// Attendance › step 1 of 3 (design: `assets/markattend.png`) — what checking
/// in from the field means, before the location step. Opened from the
/// check-in card on CRM Home. UI only: steps 2–3 are not built yet.
class AttendanceIntroScreen extends StatelessWidget {
  const AttendanceIntroScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Column(
          children: [
            const AttendanceStepHeader(step: 1),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(24.w, 36.h, 24.w, 24.h),
                child: Column(
                  children: [
                    const _Illustration(),
                    SizedBox(height: 34.h),
                    Text('Mark attendance from the field',
                        textAlign: TextAlign.center,
                        style: AppText.custom(
                            size: 22,
                            weight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3)),
                    SizedBox(height: 26.h),
                    _point(
                      PhosphorIconsRegular.mapPinLine,
                      const [
                        TextSpan(
                            text: 'Check in and out from wherever you work.')
                      ],
                    ),
                    _point(
                      PhosphorIconsRegular.shieldCheck,
                      const [
                        TextSpan(text: 'Your location is shared '),
                        TextSpan(
                            text: 'only while you’re checked in',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                        TextSpan(text: '. It stops when you check out.'),
                      ],
                    ),
                    _point(
                      PhosphorIconsRegular.eye,
                      const [
                        TextSpan(
                            text: 'Your manager and admins can see your '
                                'attendance and location history.'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(24.w, 8.h, 24.w, 10.h),
              child: AttendancePrimaryButton(
                label: 'Continue',
                onPressed: () => context.push(Routes.attendanceLocation),
              ),
            ),
            TextButton(
              onPressed: () => showLocationUseSheet(context),
              child: Text('How we use your location',
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w600,
                      color: AppColors.blueBright)),
            ),
            SizedBox(height: 4.h),
          ],
        ),
      ),
    );
  }

  Widget _point(IconData icon, List<InlineSpan> text) => Padding(
        padding: EdgeInsets.only(bottom: 16.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34.r,
              height: 34.r,
              decoration: BoxDecoration(
                color: const Color(0xFFEEF0F5),
                borderRadius: BorderRadius.circular(9.r),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 18.r, color: AppColors.navy),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 6.h),
                child: Text.rich(
                  TextSpan(children: text),
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w500,
                      color: AppColors.textSecondary,
                      height: 1.45),
                ),
              ),
            ),
          ],
        ),
      );
}

/// Phone with a green location badge and an amber clock badge, on a soft
/// blue tile.
class _Illustration extends StatelessWidget {
  const _Illustration();

  @override
  Widget build(BuildContext context) {
    final tile = 136.r;
    final badge = 38.r;
    return SizedBox(
      width: tile,
      height: tile,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: tile,
            height: tile,
            decoration: BoxDecoration(
              color: const Color(0xFFEEF5FC),
              borderRadius: BorderRadius.circular(40.r),
            ),
            alignment: Alignment.center,
            child: Icon(PhosphorIconsBold.deviceMobile,
                size: 74.r, color: AppColors.navy),
          ),
          Positioned(
            top: 14.r,
            right: 12.r,
            child: _badge(
                badge, const Color(0xFF3E8E4A), PhosphorIconsFill.mapPin),
          ),
          Positioned(
            bottom: 14.r,
            left: 12.r,
            child:
                _badge(badge, const Color(0xFFD98C34), PhosphorIconsFill.clock),
          ),
        ],
      ),
    );
  }

  Widget _badge(double size, Color color, IconData icon) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFEEF5FC), width: 2.r),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: size * 0.48, color: AppColors.white),
      );
}

/// "How we use your location" (design: `assets/locationuse.png`) — a bottom
/// sheet listing what is recorded, when, and who sees it.
Future<void> showLocationUseSheet(BuildContext context) => showClozrSheet<void>(
      context: context,
      builder: (ctx) => const _LocationUseSheet(),
    );

class _LocationUseSheet extends StatelessWidget {
  const _LocationUseSheet();

  static const _points = [
    'Recorded only between check-in and check-out — never outside a session.',
    'A location point about every 30 seconds while you’re checked in, and '
        'your position when you check in at a place.',
    'Your manager and admins see your attendance, route and last known '
        'location.',
    'If you’re offline, points are saved on your phone and sent later.',
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20.w, 8.h, 20.w, 12.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('How we use your location',
                style: AppText.custom(
                    size: 20,
                    weight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2)),
            SizedBox(height: 16.h),
            for (final p in _points)
              Padding(
                padding: EdgeInsets.only(bottom: 14.h),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 2.h),
                      child: Icon(PhosphorIconsFill.checkCircle,
                          size: 18.r, color: const Color(0xFF3E8E4A)),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Text(p,
                          style: AppText.custom(
                              size: 14,
                              weight: FontWeight.w500,
                              color: AppColors.textSecondary,
                              height: 1.45)),
                    ),
                  ],
                ),
              ),
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              height: 50.h,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14.r)),
                ),
                child: Text('Got it',
                    style: AppText.custom(
                        size: 16,
                        weight: FontWeight.w700,
                        color: AppColors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
