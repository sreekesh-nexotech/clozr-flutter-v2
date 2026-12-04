import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/app_error.dart';
import '../../../core/widgets/error_state.dart';
import '../../auth/application/providers/auth_providers.dart';
import '../application/attendance_history_data.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import '../domain/entities/field_tracking.dart';
import 'attendance_day_screen.dart';

/// Attendance history (design M5) — one month at a time from `me/month/`:
/// three summary tiles and a row per day, newest first. Tapping a day opens
/// its detail.
///
/// With `?member=<user_id>&name=` (and optionally `month=YYYY-MM`) it is a
/// team member's month as their manager sees it (`members/{id}/month/`).
class AttendanceHistoryScreen extends ConsumerStatefulWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  ConsumerState<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _wdLong = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday'
];

class _AttendanceHistoryScreenState
    extends ConsumerState<AttendanceHistoryScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _member;
  String _memberName = '';
  bool _read = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_read) return;
    _read = true;
    final q = GoRouterState.of(context).uri.queryParameters;
    final member = q['member'] ?? '';
    if (member.isNotEmpty) _member = member;
    _memberName = q['name'] ?? '';
    final m = DateTime.tryParse('${q['month'] ?? ''}-01');
    if (m != null && !m.isAfter(DateTime.now())) {
      _month = DateTime(m.year, m.month);
    }
  }

  ProviderListenable<AsyncValue<MonthAttendance>> _provider(String key) =>
      _member == null
          ? myMonthProvider(key)
          : memberMonthProvider((memberId: _member!, month: key));

  bool get _isCurrentMonth {
    final n = DateTime.now();
    return _month.year == n.year && _month.month == n.month;
  }

  void _shift(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final key = isoMonth(_month);
    final month = ref.watch(_provider(key));
    final name = _member != null
        ? _memberName
        : ref.watch(sessionControllerProvider).user?.fullName ?? '';

    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, name),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _member == null
                    ? ref.refresh(myMonthProvider(key).future)
                    : ref.refresh(
                        memberMonthProvider((memberId: _member!, month: key))
                            .future),
                child: ListView(
                  padding: EdgeInsets.fromLTRB(12.w, 12.h, 12.w, 24.h),
                  children: [
                    _monthSwitcher(),
                    SizedBox(height: 10.h),
                    ...month.when(
                      skipLoadingOnRefresh: true,
                      loading: () => [
                        SizedBox(height: 80.h),
                        const Center(child: CircularProgressIndicator()),
                      ],
                      error: (e, _) => [
                        ErrorState.forError(
                            e is AppError
                                ? e
                                : const AppError(
                                    type: AppErrorType.unknown,
                                    message:
                                        'Something went wrong. Please try again.'),
                            onRetry: () => _member == null
                                ? ref.invalidate(myMonthProvider(key))
                                : ref.invalidate(memberMonthProvider(
                                    (memberId: _member!, month: key)))),
                      ],
                      data: (m) => _content(m),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(MonthAttendance m) {
    final days = m.days;
    return [
      Row(children: [
        _tile('${m.daysPresent}', 'Days present'),
        SizedBox(width: 8.w),
        _tile(formatHoursMinutes(m.averageHours), 'Average hours'),
        SizedBox(width: 8.w),
        _tile('${m.incomplete}', 'Incomplete',
            color: m.incomplete > 0 ? const Color(0xFFB4690E) : null),
      ]),
      SizedBox(height: 10.h),
      if (days.isEmpty)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 40.h),
          child: Text(
              m.trackingSince == null
                  ? (_member == null
                      ? 'No attendance yet. Your days show here after you check in.'
                      : "No attendance yet. Days show here after they check in.")
                  : 'No attendance in this month.',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 13.5,
                  weight: FontWeight.w500,
                  color: AppColors.textPlaceholder)),
        )
      else
        Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: AppColors.borderCardSoft),
          ),
          child: Column(children: [
            for (var i = 0; i < days.length; i++)
              _dayRow(days[i], last: i == days.length - 1),
          ]),
        ),
    ];
  }

  // ── Header ──
  Widget _header(BuildContext context, String name) => Container(
        color: AppColors.white,
        padding: EdgeInsets.fromLTRB(6.w, 8.h, 12.w, 10.h),
        child: Row(
          children: [
            IconButton(
              onPressed: () => context.canPop() ? context.pop() : null,
              icon: Icon(PhosphorIconsRegular.caretLeft,
                  size: 24.r, color: AppColors.textPrimary),
              tooltip: 'Back',
            ),
            SizedBox(width: 4.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Attendance history',
                      style: AppText.custom(
                          size: 19,
                          weight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.2)),
                  Text(
                      name.isEmpty
                          ? (_member == null ? 'My Attendance' : 'Team member')
                          : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _monthSwitcher() {
    Widget navBtn(IconData icon, VoidCallback? onTap, String tip) => IconButton(
          onPressed: onTap,
          tooltip: tip,
          icon: Icon(icon,
              size: 18.r,
              color: onTap == null
                  ? AppColors.textPlaceholder
                  : AppColors.textPrimary),
        );
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: AppColors.borderCardSoft),
      ),
      child: Row(
        children: [
          navBtn(PhosphorIconsRegular.caretLeft, () => _shift(-1),
              'Previous month'),
          Expanded(
            child: Text('${monthLong(_month.month)} ${_month.year}',
                textAlign: TextAlign.center,
                style: AppText.custom(
                    size: 16,
                    weight: FontWeight.w700,
                    color: AppColors.textPrimary)),
          ),
          navBtn(PhosphorIconsRegular.caretRight,
              _isCurrentMonth ? null : () => _shift(1), 'Next month'),
        ],
      ),
    );
  }

  Widget _tile(String value, String label, {Color? color}) => Expanded(
        child: Container(
          padding: EdgeInsets.fromLTRB(12.w, 12.h, 8.w, 12.h),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: AppColors.borderCardSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.custom(
                      size: 12,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted)),
              SizedBox(height: 2.h),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    style: AppText.custom(
                        size: 20,
                        weight: FontWeight.w800,
                        color: color ?? AppColors.textPrimary)),
              ),
            ],
          ),
        ),
      );

  // ── Day row ──
  Widget _dayRow(MonthDay d, {required bool last}) {
    final dim = d.dayStatus == DayStatus.nonWorking ||
        d.dayStatus == DayStatus.beforeTracking;
    final (label, fg, bg) = dayStatusChip(d.dayStatus, today: d.isToday);
    final first = d.firstCheckInAt;
    final hasTime = first != null;
    final String line;
    if (hasTime) {
      final end = d.lastCheckOutAt;
      line = '${clockText(first.toLocal())} – '
          '${d.open || end == null ? 'now' : clockText(end.toLocal())}';
    } else if (d.dayStatus == DayStatus.nonWorking) {
      line = _wdLong[d.date.weekday - 1];
    } else {
      line = 'No session';
    }

    return InkWell(
      onTap: () =>
          context.push(Uri(path: Routes.attendanceDay, queryParameters: {
        'date': attendanceDateParam(d.date),
        if (_member != null) 'member': _member!,
        if (_member != null && _memberName.isNotEmpty) 'name': _memberName,
      }).toString()),
      child: Container(
        padding: EdgeInsets.fromLTRB(14.w, 12.h, 10.w, 12.h),
        decoration: BoxDecoration(
          border: last
              ? null
              : const Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 40.w,
              child: Column(children: [
                Text('${d.date.day}',
                    style: AppText.custom(
                        size: 18,
                        weight: FontWeight.w800,
                        color: dim
                            ? AppColors.textPlaceholder
                            : AppColors.textPrimary)),
                Text(d.isToday ? 'Today' : _wd[d.date.weekday - 1],
                    style: AppText.custom(
                        size: 11.5,
                        weight: FontWeight.w600,
                        color: d.dayStatus == DayStatus.incomplete
                            ? const Color(0xFFB4690E)
                            : AppColors.textPlaceholder)),
              ]),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 9.w, vertical: 3.h),
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(999),
                      border: dayStatusOutlined(d.dayStatus)
                          ? Border.all(color: AppColors.borderCard)
                          : null,
                    ),
                    child: Text(label,
                        style: AppText.custom(
                            size: 11.5, weight: FontWeight.w700, color: fg)),
                  ),
                  SizedBox(height: 4.h),
                  Text(line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Text(
                d.hoursSeconds > 0
                    ? formatHoursMinutes(Duration(seconds: d.hoursSeconds))
                    : '–',
                style: AppText.custom(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: AppColors.textPrimary)),
            SizedBox(width: 6.w),
            Icon(PhosphorIconsRegular.caretRight,
                size: 14.r, color: AppColors.textPlaceholder),
          ],
        ),
      ),
    );
  }
}
