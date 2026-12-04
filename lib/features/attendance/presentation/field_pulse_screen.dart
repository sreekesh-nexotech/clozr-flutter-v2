import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/app_error.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../application/providers/field_tracking_providers.dart';
import 'my_attendance_screen.dart';
import 'team/team_attendance_screen.dart';

/// The Field Pulse menu entry. Like the webapp's Attendance route, it reads
/// `context/` and shows:
/// * the team view to anyone who can see someone besides themselves
///   (`viewer.can_view_team`) — a tracked manager reaches their own day from
///   its header;
/// * My Attendance to a tracked member without team access;
/// * otherwise a no-access message (the menu normally hides the entry).
class FieldPulseScreen extends ConsumerWidget {
  const FieldPulseScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = ref.watch(trackingContextProvider);
    return ctx.when(
      skipLoadingOnRefresh: true,
      loading: () =>
          const _Frame(child: Center(child: CircularProgressIndicator())),
      error: (e, _) => _Frame(
        child: ErrorState.forError(
            e is AppError
                ? e
                : const AppError(
                    type: AppErrorType.unknown,
                    message: 'Something went wrong. Please try again.'),
            onRetry: () => ref.invalidate(trackingContextProvider)),
      ),
      data: (c) {
        if (c.canViewTeam) return TeamAttendanceScreen(ctx: c);
        if (c.isTracked) return const MyAttendanceScreen();
        return const _Frame(
          child: EmptyState(
            icon: PhosphorIconsRegular.lockSimple,
            title: "Field Pulse isn't on for you.",
            body: 'Ask your admin to turn on Field Tracking for your role '
                '(Roles → CRM → Field Tracking).',
          ),
        );
      },
    );
  }
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.bgScreen,
        body: SafeArea(
          child: Column(children: [
            Container(
              color: AppColors.white,
              padding: EdgeInsets.fromLTRB(6.w, 8.h, 16.w, 10.h),
              child: Row(children: [
                IconButton(
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go(Routes.home),
                  icon: Icon(PhosphorIconsRegular.caretLeft,
                      size: 24.r, color: AppColors.textPrimary),
                  tooltip: 'Back',
                ),
                SizedBox(width: 2.w),
                Text('Field Pulse',
                    style: AppText.custom(
                        size: 19,
                        weight: FontWeight.w800,
                        color: AppColors.textPrimary)),
              ]),
            ),
            Expanded(child: child),
          ]),
        ),
      );
}
