import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../app/router/routes.dart';
import '../application/attendance_day_controller.dart';
import '../application/attendance_history_data.dart';
import 'attendance_day_screen.dart';

/// Attendance history (design: `assets/history.png`) — one month at a time:
/// summary tiles and a row per day, newest first.
///
/// UI only: days come from [attendanceRecordFor] — today from the in-memory
/// swipes, past days SAMPLE data until attendance is integrated. Tapping a
/// day opens its detail.
class AttendanceHistoryScreen extends ConsumerStatefulWidget {
  const AttendanceHistoryScreen({super.key});

  @override
  ConsumerState<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December'
];
const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class _AttendanceHistoryScreenState
    extends ConsumerState<AttendanceHistoryScreen> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  bool get _isCurrentMonth {
    final n = DateTime.now();
    return _month.year == n.year && _month.month == n.month;
  }

  void _shift(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  List<DayRecord> _days(AttendanceDay today) {
    final now = DateTime.now();
    final lastDay = _isCurrentMonth
        ? now.day
        : DateTime(_month.year, _month.month + 1, 0).day;
    return [
      for (var d = lastDay; d >= 1; d--)
        attendanceRecordFor(DateTime(_month.year, _month.month, d), today),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(attendanceDayProvider);
    final days = _days(today);
    final now = DateTime.now();
    final present = days
        .where((d) => d.status == DayStatus.present)
        .toList(growable: false);
    final avg = present.isEmpty
        ? Duration.zero
        : Duration(
            minutes: present
                    .map((d) => d.total(now).inMinutes)
                    .reduce((a, b) => a + b) ~/
                present.length);
    final incomplete =
        days.where((d) => d.status == DayStatus.incomplete).length;

    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(12.w, 14.h, 12.w, 24.h),
                children: [
                  Row(children: [
                    _tile('${present.length}', 'Days present'),
                    SizedBox(width: 10.w),
                    _tile(attendanceHm(avg), 'Average hours'),
                    SizedBox(width: 10.w),
                    _tile('$incomplete', 'Incomplete',
                        color: const Color(0xFFB4690E)),
                  ]),
                  SizedBox(height: 14.h),
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(18.r),
                      border: Border.all(color: AppColors.borderCardSoft),
                    ),
                    child: Column(children: [
                      for (var i = 0; i < days.length; i++)
                        _dayRow(days[i], last: i == days.length - 1),
                    ]),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header + month switcher ──
  Widget _header(BuildContext context) {
    Widget navBtn(IconData icon, VoidCallback? onTap) => Material(
          color: AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12.r),
            side: BorderSide(
                color: onTap == null
                    ? AppColors.borderLight
                    : AppColors.borderCard),
          ),
          child: InkWell(
            onTap: onTap,
            customBorder: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r)),
            child: SizedBox(
              width: 40.r,
              height: 40.r,
              child: Icon(icon,
                  size: 18.r,
                  color: onTap == null
                      ? AppColors.textPlaceholder
                      : AppColors.textPrimary),
            ),
          ),
        );

    return Container(
      color: AppColors.white,
      padding: EdgeInsets.fromLTRB(6.w, 8.h, 12.w, 12.h),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => context.canPop() ? context.pop() : null,
                icon: Icon(PhosphorIconsRegular.caretLeft,
                    size: 24.r, color: AppColors.textPrimary),
                tooltip: 'Back',
              ),
              SizedBox(width: 4.w),
              Container(
                width: 40.r,
                height: 40.r,
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF0F5),
                  borderRadius: BorderRadius.circular(11.r),
                ),
                alignment: Alignment.center,
                child: Icon(PhosphorIconsFill.calendarCheck,
                    size: 20.r, color: AppColors.navy),
              ),
              SizedBox(width: 12.w),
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
                    Text('My Attendance',
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w500,
                            color: AppColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 10.h),
          Padding(
            padding: EdgeInsets.only(left: 6.w),
            child: Row(
              children: [
                navBtn(PhosphorIconsRegular.caretLeft, () => _shift(-1)),
                Expanded(
                  child: Text('${_months[_month.month - 1]} ${_month.year}',
                      textAlign: TextAlign.center,
                      style: AppText.custom(
                          size: 16,
                          weight: FontWeight.w700,
                          color: AppColors.textPrimary)),
                ),
                navBtn(PhosphorIconsRegular.caretRight,
                    _isCurrentMonth ? null : () => _shift(1)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(String value, String label, {Color? color}) => Expanded(
        child: Container(
          padding: EdgeInsets.fromLTRB(14.w, 14.h, 10.w, 14.h),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: AppColors.borderCardSoft),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    style: AppText.custom(
                        size: 22,
                        weight: FontWeight.w800,
                        color: color ?? AppColors.textPrimary)),
              ),
              SizedBox(height: 2.h),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.custom(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted)),
            ],
          ),
        ),
      );

  // ── Day row ──
  Widget _dayRow(DayRecord d, {required bool last}) {
    final now = DateTime.now();
    final isToday = sameDay(d.date, now);
    final dim = d.status == DayStatus.nonWorking;
    final (label, fg, bg) = dayStatusChip(d.status);
    final hasTime = d.start != null;

    return InkWell(
      onTap: () => context
          .push('${Routes.attendanceDay}?date=${attendanceDateParam(d.date)}'),
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 14.h),
        decoration: BoxDecoration(
          border: last
              ? null
              : const Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 38.w,
              child: Column(children: [
                Text('${d.date.day}',
                    style: AppText.custom(
                        size: 19,
                        weight: FontWeight.w800,
                        color: dim
                            ? AppColors.textPlaceholder
                            : AppColors.textPrimary)),
                Text(_wd[d.date.weekday - 1],
                    style: AppText.custom(
                        size: 12,
                        weight: FontWeight.w500,
                        color: AppColors.textPlaceholder)),
              ]),
            ),
            SizedBox(width: 14.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Flexible(
                      child: Text(
                          hasTime
                              ? '${attendanceClock(d.start!)} – '
                                  '${d.end == null ? 'now' : attendanceClock(d.end!)}'
                              : '—',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.custom(
                              size: 14.5,
                              weight: FontWeight.w600,
                              color: dim
                                  ? AppColors.textPlaceholder
                                  : AppColors.textPrimary)),
                    ),
                    if (isToday) ...[
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: 7.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: AppColors.blueSubtle,
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text('Today',
                            style: AppText.custom(
                                size: 11.5,
                                weight: FontWeight.w700,
                                color: AppColors.blueBright)),
                      ),
                    ],
                  ]),
                  if (hasTime) ...[
                    SizedBox(height: 2.h),
                    Text(attendanceHm(d.total(now)),
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w500,
                            color: AppColors.textPlaceholder)),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Text(label,
                  style: AppText.custom(
                      size: 12.5, weight: FontWeight.w600, color: fg)),
            ),
            SizedBox(width: 6.w),
            Icon(PhosphorIconsRegular.caretRight,
                size: 14.r, color: AppColors.textPlaceholder),
          ],
        ),
      ),
    );
  }
}
