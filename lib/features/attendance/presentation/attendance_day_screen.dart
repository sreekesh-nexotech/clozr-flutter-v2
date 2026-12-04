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
import '../application/attendance_history_data.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/team_rules.dart';
import '../domain/entities/field_tracking.dart';
import 'components/field_map.dart';
import 'my_attendance_screen.dart' show SessionRowTile;
import 'team/team_parts.dart';

/// `?date=` value for [Routes.attendanceDay]: `yyyy-mm-dd`.
String attendanceDateParam(DateTime d) => isoDate(d);

/// One day's attendance (design M6), opened from a row in Attendance
/// history. Read-only (`me/day/`); the arrows step a day back / forward (not
/// past today).
///
/// With `?member=<user_id>` it is a team member's day as their manager sees
/// it (`members/{id}/day/`, webapp W3): who it is, with a call shortcut, the
/// day's timeline and a link to their month.
class AttendanceDayScreen extends ConsumerStatefulWidget {
  const AttendanceDayScreen({super.key});

  @override
  ConsumerState<AttendanceDayScreen> createState() =>
      _AttendanceDayScreenState();
}

const _wdLong = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday'
];

class _AttendanceDayScreenState extends ConsumerState<AttendanceDayScreen> {
  DateTime? _date;
  String? _member;
  String _name = '';

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final q = GoRouterState.of(context).uri.queryParameters;
    _date ??= DateTime.tryParse(q['date'] ?? '') ?? _today;
    final member = q['member'] ?? '';
    _member ??= member.isEmpty ? null : member;
    if (_name.isEmpty) _name = q['name'] ?? '';
  }

  ProviderListenable<AsyncValue<DayDetail>> _provider(
          DateTime date, bool isToday) =>
      _member == null
          ? myDayProvider(isToday ? '' : isoDate(date))
          : memberDayProvider((memberId: _member!, date: isoDate(date)));

  void _invalidate(DateTime date, bool isToday) => _member == null
      ? ref.invalidate(myDayProvider(isToday ? '' : isoDate(date)))
      : ref.invalidate(
          memberDayProvider((memberId: _member!, date: isoDate(date))));

  Future<void> _reload(DateTime date, bool isToday) => _member == null
      ? ref.refresh(myDayProvider(isToday ? '' : isoDate(date)).future)
      : ref.refresh(
          memberDayProvider((memberId: _member!, date: isoDate(date))).future);

  void _step(int days) => setState(
      () => _date = DateTime(_date!.year, _date!.month, _date!.day + days));

  @override
  Widget build(BuildContext context) {
    final date = _date!;
    final isToday = sameDay(date, _today);
    final day = ref.watch(_provider(date, isToday));

    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, date, isToday),
            Expanded(
              child: day.when(
                skipLoadingOnRefresh: true,
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorState.forError(
                    e is AppError
                        ? e
                        : const AppError(
                            type: AppErrorType.unknown,
                            message: 'Something went wrong. Please try again.'),
                    onRetry: () => _invalidate(date, isToday)),
                data: (d) => RefreshIndicator(
                  onRefresh: () => _reload(date, isToday),
                  child: _body(d, isToday),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(DayDetail d, bool isToday) {
    final now = DateTime.now().toUtc();
    final sessions = sessionsOf(d);
    final total = totalToday(
        dayHoursSeconds: d.hoursSeconds,
        generatedAt: d.generatedAt,
        open: isToday && d.openSessionId != null
            ? TrackingSession(
                sessionId: d.openSessionId!, localDate: '', checkedInAt: now)
            : null,
        now: now);
    final n = d.sessionsCount;
    final (chip, chipFg, chipBg) = dayStatusChip(d.dayStatus);
    final member = d.member;
    final team = _member != null;
    return ListView(
      padding: EdgeInsets.fromLTRB(12.w, 14.h, 12.w, 24.h),
      children: [
        if (team && member != null) ...[
          MemberHeaderCard(member: member),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => context
                  .push(Uri(path: Routes.attendanceHistory, queryParameters: {
                'member': member.id,
                'name': member.name,
                'month': isoMonth(_date!),
              }).toString()),
              icon: Icon(PhosphorIconsRegular.calendarBlank, size: 16.r),
              label: const Text('Month view'),
            ),
          ),
        ],
        _card(
          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 16.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total hours',
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w500,
                            color: AppColors.textMuted)),
                    SizedBox(height: 2.h),
                    Text(formatHoursMinutes(total),
                        style: AppText.custom(
                            size: 28,
                            weight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.4)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding:
                        EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(999),
                      border: dayStatusOutlined(d.dayStatus)
                          ? Border.all(color: AppColors.borderCard)
                          : null,
                    ),
                    child: Text(chip,
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: chipFg)),
                  ),
                  SizedBox(height: 6.h),
                  Text('$n ${n == 1 ? 'session' : 'sessions'}',
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ],
              ),
            ],
          ),
        ),
        if (d.autoCheckedOut) ...[
          SizedBox(height: 10.h),
          _note(PhosphorIconsRegular.clockCounterClockwise,
              'No check-out was recorded, so Clozr closed the session after working hours ended.'),
        ],
        SizedBox(height: 14.h),
        _card(
          padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 4.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Sessions'),
              if (sessions.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 12.h),
                  child: Text(_emptySessions(d.dayStatus),
                      style: AppText.custom(
                          size: 13.5,
                          weight: FontWeight.w500,
                          color: AppColors.textPlaceholder)),
                )
              else
                for (var i = 0; i < sessions.length; i++)
                  SessionRowTile(
                      session: sessions[i],
                      now: now,
                      livePlace: d.lastSeen?.place ?? '',
                      last: i == sessions.length - 1),
            ],
          ),
        ),
        if (team && d.timeline.isNotEmpty) ...[
          SizedBox(height: 14.h),
          _timelineCard(d.timeline, now),
        ],
        if (d.visits.isNotEmpty) ...[
          SizedBox(height: 14.h),
          _visitsCard(d.visits, now),
        ],
        SizedBox(height: 14.h),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title('Route'),
              SizedBox(height: 12.h),
              FieldRouteMap(day: d, height: 190.h),
              SizedBox(height: 10.h),
              Wrap(spacing: 14.w, runSpacing: 6.h, children: [
                _legend(const _Dot(routeGreen), 'Check-in'),
                _legend(const _Dot(AppColors.navy, hollow: true),
                    'Break between sessions'),
                _legend(const _Dot(AppColors.navy), 'Check-out'),
                if (d.visits.isNotEmpty)
                  _legend(const _Dot(routeVisitBlue), 'Visit'),
                if (d.gaps.isNotEmpty)
                  _legend(const _Dot(routeGapAmber), 'No location'),
              ]),
            ],
          ),
        ),
        SizedBox(height: 16.h),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4.w),
          child: Text(
              team
                  ? "Read only. Attendance can't be edited in the app."
                  : "Attendance can't be edited in the app. If something "
                      'looks wrong, talk to your manager.',
              style: AppText.custom(
                  size: 12.5,
                  weight: FontWeight.w500,
                  color: AppColors.textMuted)),
        ),
      ],
    );
  }

  Widget _timelineCard(List<TimelineEntry> entries, DateTime now) {
    final lines = [for (final e in entries) timelineLine(e, now)];
    return _card(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 6.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title('Timeline'),
          SizedBox(height: 6.h),
          for (final l in lines)
            Container(
              margin: EdgeInsets.only(bottom: 4.h),
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: l.warn ? const Color(0xFFFCF0DC) : null,
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 1.h),
                    child: Icon(_timelineIcon(l.type),
                        size: 17.r,
                        color: l.warn
                            ? const Color(0xFFB4690E)
                            : l.type == 'visit'
                                ? routeVisitBlue
                                : l.type == 'check_in'
                                    ? routeGreen
                                    : AppColors.textLabel),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.title,
                            style: AppText.custom(
                                size: 14,
                                weight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                        Text(
                            [l.time, l.sub]
                                .where((s) => s.isNotEmpty)
                                .join(' · '),
                            style: AppText.custom(
                                size: 12.5,
                                weight: FontWeight.w500,
                                color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  if (l.duration.isNotEmpty)
                    Text(l.duration,
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w600,
                            color: AppColors.textPrimary)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  IconData _timelineIcon(String type) => switch (type) {
        'check_in' => PhosphorIconsRegular.signIn,
        'check_out' => PhosphorIconsRegular.signOut,
        'stop' => PhosphorIconsRegular.mapPin,
        'move' => PhosphorIconsRegular.car,
        'break' => PhosphorIconsRegular.pauseCircle,
        'gap' => PhosphorIconsRegular.crosshairSimple,
        'paused' => PhosphorIconsRegular.pause,
        'visit' => PhosphorIconsRegular.flag,
        _ => PhosphorIconsRegular.circle,
      };

  String _emptySessions(DayStatus s) => switch (s) {
        DayStatus.nonWorking => 'A non-working day.',
        DayStatus.beforeTracking => 'Attendance was not tracked yet.',
        DayStatus.notYet => 'Not checked in yet today.',
        _ => 'No check-in on this day.',
      };

  Widget _visitsCard(List<Visit> visits, DateTime now) => _card(
        padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 4.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title('Visits'),
            for (var i = 0; i < visits.length; i++)
              Container(
                padding: EdgeInsets.symmetric(vertical: 12.h),
                decoration: BoxDecoration(
                  border: i == visits.length - 1
                      ? null
                      : const Border(
                          bottom: BorderSide(color: AppColors.borderLight)),
                ),
                child: Row(children: [
                  Icon(
                      visits[i].isLead
                          ? PhosphorIconsRegular.user
                          : PhosphorIconsRegular.buildings,
                      size: 18.r,
                      color: routeVisitBlue),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(visits[i].targetName,
                            style: AppText.custom(
                                size: 14.5,
                                weight: FontWeight.w700,
                                color: AppColors.textPrimary)),
                        Text(_visitLine(visits[i]),
                            style: AppText.custom(
                                size: 12.5,
                                weight: FontWeight.w500,
                                color: AppColors.textPlaceholder)),
                      ],
                    ),
                  ),
                  Text(
                      formatHoursMinutes(visits[i].isOpen
                          ? now.difference(visits[i].checkedInAt)
                          : Duration(seconds: visits[i].durationSeconds)),
                      style: AppText.custom(
                          size: 14,
                          weight: FontWeight.w600,
                          color: AppColors.textPrimary)),
                ]),
              ),
          ],
        ),
      );

  String _visitLine(Visit v) {
    final from = clockText(v.checkedInAt.toLocal());
    final to =
        v.checkedOutAt == null ? 'now' : clockText(v.checkedOutAt!.toLocal());
    final kind = v.isLead ? 'Lead' : 'Site';
    final mock = v.isMock ? ' · mock location' : '';
    return '$kind · $from – $to · ${formatDistance(v.distanceM)} from the pin$mock';
  }

  Widget _note(IconData icon, String text) => Container(
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: const Color(0xFFFCF0DC),
          borderRadius: BorderRadius.circular(12.r),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16.r, color: const Color(0xFFB4690E)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(text,
                style: AppText.custom(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: const Color(0xFF7A4A0B))),
          ),
        ]),
      );

  Widget _title(String t) => Text(t,
      style: AppText.custom(
          size: 16, weight: FontWeight.w700, color: AppColors.textPrimary));

  Widget _legend(Widget dot, String label) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          dot,
          SizedBox(width: 6.w),
          Text(label,
              style: AppText.custom(
                  size: 12,
                  weight: FontWeight.w500,
                  color: AppColors.textMuted)),
        ],
      );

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
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                      '${_wdLong[date.weekday - 1]}, ${date.day} '
                      '${monthLong(date.month)}',
                      style: AppText.custom(
                          size: 19,
                          weight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.2)),
                ),
                Text(
                    _member != null && _name.isNotEmpty
                        ? '$_name · ${isToday ? 'Today' : date.year}'
                        : isToday
                            ? 'Today · read only'
                            : '${date.year} · read only',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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

class _Dot extends StatelessWidget {
  const _Dot(this.color, {this.hollow = false});
  final Color color;
  final bool hollow;

  @override
  Widget build(BuildContext context) => Container(
        width: 10.r,
        height: 10.r,
        decoration: BoxDecoration(
          color: hollow ? AppColors.white : color,
          shape: BoxShape.circle,
          border: Border.all(color: color, width: hollow ? 2 : 0),
        ),
      );
}
