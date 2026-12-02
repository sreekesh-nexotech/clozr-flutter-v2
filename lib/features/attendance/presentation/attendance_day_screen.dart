import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../application/attendance_day_controller.dart';
import '../application/attendance_history_data.dart';
import 'my_attendance_screen.dart';

/// `?date=` value for [Routes.attendanceDay]: `yyyy-mm-dd`.
String attendanceDateParam(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// One day's attendance (design: `assets/detail.png`), opened from a row in
/// Attendance history. Read-only; the arrows step a day back / forward (not
/// past today). UI only — the data is [attendanceRecordFor]'s.
class AttendanceDayScreen extends ConsumerStatefulWidget {
  const AttendanceDayScreen({super.key});

  @override
  ConsumerState<AttendanceDayScreen> createState() =>
      _AttendanceDayScreenState();
}

const _wdShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];
const _monLong = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December'
];

class _AttendanceDayScreenState extends ConsumerState<AttendanceDayScreen> {
  DateTime? _date;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _date ??= DateTime.tryParse(
            GoRouterState.of(context).uri.queryParameters['date'] ?? '') ??
        _today;
  }

  void _step(int days) => setState(
      () => _date = DateTime(_date!.year, _date!.month, _date!.day + days));

  String _subtitle(DateTime d) {
    final diff = _today.difference(d).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '${_monLong[d.month - 1]} ${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final date = _date!;
    final rec = attendanceRecordFor(date, ref.watch(attendanceDayProvider));
    final now = DateTime.now();
    final isToday = sameDay(date, now);
    final n = rec.sessions.length;
    final (chip, chipFg, chipBg) = dayStatusChip(rec.status);

    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, date, isToday),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(12.w, 14.h, 12.w, 24.h),
                children: [
                  _card(
                    padding: EdgeInsets.fromLTRB(16.w, 18.h, 16.w, 18.h),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(attendanceHm(rec.total(now)),
                                  style: AppText.custom(
                                      size: 30,
                                      weight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                      letterSpacing: -0.4)),
                              SizedBox(height: 2.h),
                              Text(
                                  'Total hours · $n '
                                  '${n == 1 ? 'session' : 'sessions'}',
                                  style: AppText.custom(
                                      size: 13.5,
                                      weight: FontWeight.w500,
                                      color: AppColors.textMuted)),
                            ],
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: 12.w, vertical: 6.h),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          child: Text(chip,
                              style: AppText.custom(
                                  size: 13,
                                  weight: FontWeight.w600,
                                  color: chipFg)),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 14.h),
                  _sessionsCard(rec, now),
                  SizedBox(height: 14.h),
                  _card(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Route',
                            style: AppText.custom(
                                size: 16,
                                weight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                        SizedBox(height: 14.h),
                        if (rec.hasTime)
                          AttendanceRoutePlaceholder(
                              checkedIn: isToday && rec.end == null)
                        else
                          _emptyRoute(),
                      ],
                    ),
                  ),
                  SizedBox(height: 18.h),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(PhosphorIconsRegular.lock,
                          size: 15.r, color: AppColors.textPlaceholder),
                      SizedBox(width: 6.w),
                      Text('Attendance records are read-only.',
                          style: AppText.custom(
                              size: 13,
                              weight: FontWeight.w500,
                              color: AppColors.textPlaceholder)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, DateTime date, bool isToday) {
    Widget navBtn(IconData icon, VoidCallback? onTap, String tip) => Material(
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
            child: Tooltip(
              message: tip,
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
          ),
        );

    return Container(
      color: AppColors.white,
      padding: EdgeInsets.fromLTRB(6.w, 8.h, 14.w, 10.h),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.canPop() ? context.pop() : null,
            icon: Icon(PhosphorIconsRegular.caretLeft,
                size: 24.r, color: AppColors.textPrimary),
            tooltip: 'Back',
          ),
          SizedBox(width: 6.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                    '${_wdShort[date.weekday - 1]}, ${date.day} '
                    '${_monShort[date.month - 1]}',
                    style: AppText.custom(
                        size: 20,
                        weight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.2)),
                Text(_subtitle(date),
                    style: AppText.custom(
                        size: 12.5,
                        weight: FontWeight.w500,
                        color: AppColors.textMuted)),
              ],
            ),
          ),
          navBtn(
              PhosphorIconsRegular.caretLeft, () => _step(-1), 'Previous day'),
          SizedBox(width: 8.w),
          navBtn(PhosphorIconsRegular.caretRight,
              isToday ? null : () => _step(1), 'Next day'),
        ],
      ),
    );
  }

  Widget _sessionsCard(DayRecord rec, DateTime now) {
    Widget row(AttendanceSession s, bool last) => Container(
          padding: EdgeInsets.symmetric(vertical: 12.h),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(
                    bottom: BorderSide(color: AppColors.borderLight)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        '${attendanceClock(s.start)} – '
                        '${s.ongoing ? 'now' : attendanceClock(s.end!)}',
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w700,
                            color: AppColors.textPrimary)),
                    SizedBox(height: 3.h),
                    Text(
                        'Near Edappally → '
                        '${s.ongoing ? 'checked in' : 'Near Edappally'}',
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w500,
                            color: AppColors.textPlaceholder)),
                  ],
                ),
              ),
              Text(attendanceHm(s.length(now)),
                  style: AppText.custom(
                      size: 15,
                      weight: FontWeight.w600,
                      color: AppColors.textPrimary)),
            ],
          ),
        );

    return _card(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 4.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sessions',
              style: AppText.custom(
                  size: 16,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          if (rec.sessions.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12.h),
              child: Text('No sessions on this day.',
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textPlaceholder)),
            )
          else
            for (var i = 0; i < rec.sessions.length; i++)
              row(rec.sessions[i], i == rec.sessions.length - 1),
        ],
      ),
    );
  }

  Widget _emptyRoute() => Container(
        width: double.infinity,
        height: 110.h,
        decoration: BoxDecoration(
          color: AppColors.bgScreen,
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(PhosphorIconsRegular.mapTrifold,
                size: 24.r, color: AppColors.textPlaceholder),
            SizedBox(height: 8.h),
            Text('No route recorded on this day.',
                style: AppText.custom(
                    size: 13,
                    weight: FontWeight.w500,
                    color: AppColors.textPlaceholder)),
          ],
        ),
      );

  Widget _card({required Widget child, EdgeInsetsGeometry? padding}) =>
      Container(
        padding: padding ?? EdgeInsets.all(16.r),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18.r),
          border: Border.all(color: AppColors.borderCardSoft),
          boxShadow: [
            BoxShadow(
                color: const Color(0xFF101828).withOpacity(0.04),
                blurRadius: 12,
                offset: const Offset(0, 4)),
          ],
        ),
        child: child,
      );
}
