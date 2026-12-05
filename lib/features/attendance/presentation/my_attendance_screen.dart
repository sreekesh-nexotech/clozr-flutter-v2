import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/router/routes.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/app_error.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/error_state.dart';
import '../../shell/application/providers/shell_providers.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/tracking_controller.dart';
import '../domain/entities/field_tracking.dart';
import '../infrastructure/location/location_service.dart';
import '../infrastructure/location/tracking_engine.dart';
import 'attendance_actions.dart';
import 'components/field_map.dart';

/// My Attendance (designs M3 "Checked in" and M4 "Check-out sheet"): the live
/// session timer, swipe to check in / out, today's details, sessions and
/// route, the place the member is checked in at, and tracking diagnostics.
///
/// State comes from the server: `me/status/` (open session and visit) via
/// [trackingControllerProvider] and `me/day/` (sessions, route, last seen)
/// via [myDayProvider].
class MyAttendanceScreen extends ConsumerStatefulWidget {
  const MyAttendanceScreen({super.key});

  @override
  ConsumerState<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

const _green = Color(0xFF1B9C5D);
const _greenTint = Color(0xFFE7F4EC);
const _blue = Color(0xFF1250D7);
const _blueTint = Color(0xFFE9F0FF);
const _amber = Color(0xFFB4690E);
const _amberTint = Color(0xFFFDF2E6);
const _grey = Color(0xFF9CA0A8);

class _MyAttendanceScreenState extends ConsumerState<MyAttendanceScreen> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Repaint every second so the timer and "x min ago" stay live.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      final s = ref.read(trackingControllerProvider).valueOrNull;
      if (mounted && (s?.checkedIn ?? false)) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    await ref.read(trackingControllerProvider.notifier).refresh();
    ref.invalidate(myDayProvider(''));
    await ref.read(trackingEngineProvider).flush();
  }

  Future<void> _checkIn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await performCheckIn(context, ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmCheckOut(TrackingStatus status, DayDetail? day) async {
    final ok = await showClozrSheet<bool>(
      context: context,
      builder: (_) => CheckOutSheet(status: status, day: day),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await performCheckOut(ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(trackingControllerProvider);
    final day = ref.watch(myDayProvider('')).valueOrNull;
    final diag = ref.watch(_diagnosticsProvider);
    final now = DateTime.now().toUtc();

    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context),
            Expanded(
              child: status.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => ErrorState.forError(
                    e is AppError
                        ? e
                        : const AppError(
                            type: AppErrorType.unknown,
                            message: 'Something went wrong. Please try again.'),
                    onRetry: _refresh),
                data: (s) {
                  if (!s.trackingEnabled) return _notTracked();
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 24.h),
                      children: [
                        _statusCard(s, day, diag, now),
                        if (s.checkedIn) ...[
                          SizedBox(height: 14.h),
                          _placeCard(s, now),
                        ],
                        SizedBox(height: 14.h),
                        _detailsCard(s, day, diag, now),
                        SizedBox(height: 14.h),
                        _sessionsCard(s, day, now),
                        SizedBox(height: 14.h),
                        _routeCard(s, day, diag),
                        SizedBox(height: 14.h),
                        _TrackingDetails(diag: diag, status: s),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notTracked() => ListView(
        padding: EdgeInsets.all(24.r),
        children: [
          SizedBox(height: 40.h),
          Icon(PhosphorIconsRegular.mapPinLine,
              size: 36.r, color: AppColors.textPlaceholder),
          SizedBox(height: 12.h),
          Text('Attendance is not on for your role',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 17,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          SizedBox(height: 6.h),
          Text('Ask your admin to enable Field Tracking on your role.',
              textAlign: TextAlign.center,
              style: AppText.custom(
                  size: 13.5,
                  weight: FontWeight.w500,
                  color: AppColors.textMuted)),
        ],
      );

  // ── Header ──
  Widget _header(BuildContext context) => Container(
        color: AppColors.white,
        padding: EdgeInsets.fromLTRB(6.w, 8.h, 16.w, 10.h),
        child: Row(
          children: [
            IconButton(
              // Opened from the drawer there is nothing to pop: go Home.
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go(Routes.home),
              icon: Icon(PhosphorIconsRegular.caretLeft,
                  size: 24.r, color: AppColors.textPrimary),
              tooltip: 'Back',
            ),
            SizedBox(width: 4.w),
            Container(
              width: 40.r,
              height: 40.r,
              decoration: BoxDecoration(
                color: _blueTint,
                borderRadius: BorderRadius.circular(11.r),
              ),
              alignment: Alignment.center,
              child:
                  Icon(PhosphorIconsRegular.mapPin, size: 20.r, color: _blue),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('My Attendance',
                      style: AppText.custom(
                          size: 19,
                          weight: FontWeight.w800,
                          color: AppColors.textPrimary,
                          letterSpacing: -0.2)),
                  Text('Today · ${shortDate(DateTime.now())}',
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ],
              ),
            ),
            _squareButton(
                PhosphorIconsRegular.clockCounterClockwise,
                'Attendance history',
                () => context.push(Routes.attendanceHistory)),
          ],
        ),
      );

  Widget _squareButton(IconData icon, String tip, VoidCallback onTap) =>
      Material(
        color: AppColors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12.r),
          side: const BorderSide(color: AppColors.borderCard),
        ),
        child: InkWell(
          onTap: onTap,
          customBorder:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.r)),
          child: Tooltip(
            message: tip,
            child: SizedBox(
              width: 40.r,
              height: 40.r,
              child: Icon(icon, size: 20.r, color: AppColors.textPrimary),
            ),
          ),
        ),
      );

  bool _sharingOn(TrackingStatus s, TrackingDiagnostics d) =>
      s.checkedIn && (d.access?.granted ?? true);

  // ── Status card ──
  Widget _statusCard(
      TrackingStatus s, DayDetail? day, TrackingDiagnostics d, DateTime now) {
    final open = s.openSession;
    final sessions = day == null ? const <SessionRow>[] : sessionsOf(day);
    final checkedOut = open == null && sessions.isNotEmpty;
    final checkedOutLine = checkedOut ? checkedOutText(sessions.last) : '';
    final title = open != null
        ? 'Checked in'
        : (checkedOut ? 'Checked out' : 'Not checked in');
    final ctx = ref.watch(trackingContextProvider).valueOrNull;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title,
                    style: AppText.custom(
                        size: 22,
                        weight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.3)),
              ),
              if (open != null) _sharingChip(_sharingOn(s, d)),
            ],
          ),
          if (open != null) ...[
            SizedBox(height: 2.h),
            Text(formatTimer(open.length(now)),
                style: AppText.custom(
                    size: 40,
                    weight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.5,
                    height: 1.1)),
            Text(
                'This session · since ${clockText(open.checkedInAt.toLocal())}',
                style: AppText.custom(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
          ] else if (checkedOut) ...[
            SizedBox(height: 4.h),
            Text(checkedOutLine,
                style: AppText.custom(
                    size: 13.5,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
          ] else ...[
            SizedBox(height: 4.h),
            Text(
                ctx == null
                    ? 'Check in when you start work.'
                    : 'Working hours ${workingHoursText(ctx)}',
                style: AppText.custom(
                    size: 13,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
          ],
          SizedBox(height: 16.h),
          if (_busy)
            Container(
              height: 58.h,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFEEF0F5),
                borderRadius: BorderRadius.circular(16.r),
              ),
              child: busySpinner(color: AppColors.navy),
            )
          else
            SwipeToConfirm(
              // A new key per state so the thumb starts at the left again.
              key: ValueKey(open != null),
              label: open != null ? 'Swipe to check out' : 'Swipe to check in',
              icon: PhosphorIconsRegular.arrowRight,
              onConfirmed:
                  open != null ? () => _confirmCheckOut(s, day) : _checkIn,
            ),
        ],
      ),
    );
  }

  Widget _sharingChip(bool on) => Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
        decoration: BoxDecoration(
          color: on ? _greenTint : _amberTint,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _dot(on ? _green : _amber),
            SizedBox(width: 6.w),
            Text(on ? 'Location on' : 'Location off',
                style: AppText.custom(
                    size: 12,
                    weight: FontWeight.w600,
                    color: on ? _green : _amber)),
          ],
        ),
      );

  // ── The place the member is at / Nearby places ──
  Widget _placeCard(TrackingStatus s, DateTime now) {
    final v = s.openVisit;
    if (v == null) {
      return _card(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(18.r),
          onTap: () => context.push(Routes.nearbyPlaces),
          child: Padding(
            padding: EdgeInsets.all(16.r),
            child: Row(children: [
              Container(
                width: 38.r,
                height: 38.r,
                decoration: BoxDecoration(
                    color: _blueTint,
                    borderRadius: BorderRadius.circular(10.r)),
                child:
                    Icon(PhosphorIconsRegular.flag, size: 19.r, color: _blue),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Check in at a place',
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w700,
                            color: AppColors.textPrimary)),
                    Text('Field sites and leads near you',
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w500,
                            color: AppColors.textMuted)),
                  ],
                ),
              ),
              Icon(PhosphorIconsRegular.caretRight,
                  size: 18.r, color: AppColors.textMuted),
            ]),
          ),
        ),
      );
    }
    return _card(
      child: Row(children: [
        Container(
          width: 38.r,
          height: 38.r,
          decoration: BoxDecoration(
              color: _blueTint, borderRadius: BorderRadius.circular(10.r)),
          child: Icon(
              v.isLead
                  ? PhosphorIconsRegular.user
                  : PhosphorIconsRegular.buildings,
              size: 19.r,
              color: _blue),
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('At ${v.targetName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.custom(
                      size: 15,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary)),
              Text(
                  '${v.isLead ? 'Lead' : 'Site'} · since '
                  '${clockText(v.checkedInAt.toLocal())} · '
                  '${formatHoursMinutes(now.difference(v.checkedInAt))}',
                  style: AppText.custom(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted)),
            ],
          ),
        ),
        OutlinedButton(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await performVisitCheckOut(ref);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: AppColors.borderInput),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10.r)),
          ),
          child: Text('Leave',
              style: AppText.custom(
                  size: 13.5,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
        ),
      ]),
    );
  }

  // ── Details card ──
  Widget _detailsCard(
      TrackingStatus s, DayDetail? day, TrackingDiagnostics d, DateTime now) {
    final open = s.openSession;
    final sessions = day == null ? const <SessionRow>[] : sessionsOf(day);
    TextStyle strong() => AppText.custom(
        size: 14, weight: FontWeight.w600, color: AppColors.textPrimary);

    final attendance = open != null
        ? 'Checked in at ${clockText(open.checkedInAt.toLocal())}'
        : (sessions.isEmpty || sessions.last.end == null
            ? 'Not checked in'
            : checkedOutText(sessions.last, withPlace: false));

    final on = _sharingOn(s, d);
    final seen = day?.lastSeen;
    // The phone's own last fix is newer than the server's reading.
    final fixAt = d.lastFix?.recordedAt;
    final updatedAt = [seen?.at, fixAt]
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    final place = placeLabel([seen?.place, open?.checkInPlace],
        located: seen != null || d.lastFix != null);

    final total = totalToday(
        dayHoursSeconds: day?.hoursSeconds ?? 0,
        generatedAt: day?.generatedAt,
        open: open,
        now: now);
    final n = sessions.isEmpty ? (open == null ? 0 : 1) : sessions.length;

    return _card(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 2.h),
      child: Column(
        children: [
          _row('Attendance', Text(attendance, style: strong())),
          _row(
            'Location sharing',
            Row(mainAxisSize: MainAxisSize.min, children: [
              _dot(on ? _green : _grey, 8),
              SizedBox(width: 8.w),
              Text(on ? 'On' : 'Off',
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w600,
                      color: on ? _green : AppColors.textMuted)),
            ]),
          ),
          open != null
              ? _row(
                  'Current location',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(place, textAlign: TextAlign.right, style: strong()),
                      if (updatedAt != null)
                        Text(updatedAgo(updatedAt, now),
                            style: AppText.custom(
                                size: 12,
                                weight: FontWeight.w500,
                                color: AppColors.textPlaceholder)),
                    ],
                  ),
                  wrap: true)
              : _row('Current location',
                  Text('Not shared while checked out', style: strong())),
          _row(
              'Hours today',
              Text(
                  '${formatHoursMinutes(total)} · $n ${n == 1 ? 'session' : 'sessions'}',
                  style: strong()),
              last: true),
        ],
      ),
    );
  }

  /// A label/value row; values stay on one line (shrinking a little on
  /// narrow phones) unless [wrap] lets them flow onto a second.
  Widget _row(String label, Widget value,
          {bool last = false, bool wrap = false}) =>
      Container(
        padding: EdgeInsets.symmetric(vertical: 14.h),
        decoration: BoxDecoration(
          border: last
              ? null
              : const Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: AppText.custom(
                    size: 14,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
            SizedBox(width: 12.w),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: wrap
                    ? value
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: value),
              ),
            ),
          ],
        ),
      );

  // ── Sessions ──
  Widget _sessionsCard(TrackingStatus s, DayDetail? day, DateTime now) {
    final sessions = day == null ? const <SessionRow>[] : sessionsOf(day);
    final live = day?.lastSeen?.place ?? '';
    return _card(
      padding: EdgeInsets.fromLTRB(16.w, 16.h, 16.w, 4.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Today’s sessions',
              style: AppText.custom(
                  size: 16,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          if (sessions.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12.h),
              child: Text(
                  s.checkedIn
                      ? 'Loading your sessions…'
                      : 'No sessions yet today.',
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
                  livePlace: live,
                  last: i == sessions.length - 1),
        ],
      ),
    );
  }

  // ── Route ──
  Widget _routeCard(TrackingStatus s, DayDetail? day, TrackingDiagnostics d) {
    final fix = d.lastFix;
    final live = s.checkedIn && fix != null
        ? (lat: fix.lat, lng: fix.lng)
        : (s.checkedIn && day?.lastSeen != null
            ? (lat: day!.lastSeen!.lat, lng: day.lastSeen!.lng)
            : null);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Today’s route',
                    style: AppText.custom(
                        size: 16,
                        weight: FontWeight.w700,
                        color: AppColors.textPrimary)),
              ),
              Text('Your manager sees this map',
                  style: AppText.custom(
                      size: 12,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted)),
            ],
          ),
          SizedBox(height: 12.h),
          FieldRouteMap(day: day ?? const DayDetail(date: ''), live: live),
        ],
      ),
    );
  }
}

/// The engine's diagnostics as a provider, so the screen rebuilds on each
/// new fix / upload.
final _diagnosticsProvider = Provider.autoDispose<TrackingDiagnostics>((ref) {
  final engine = ref.watch(trackingEngineProvider);
  void listener() => ref.state = engine.diagnostics.value;
  engine.diagnostics.addListener(listener);
  ref.onDispose(() => engine.diagnostics.removeListener(listener));
  return engine.diagnostics.value;
});

/// One "9:24 AM – 1:10 PM · 3h 46m" row (M3 and M6).
class SessionRowTile extends StatelessWidget {
  const SessionRowTile({
    super.key,
    required this.session,
    required this.now,
    this.livePlace = '',
    this.last = false,
  });

  final SessionRow session;
  final DateTime now;
  final String livePlace;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final s = session;
    return Container(
      padding: EdgeInsets.symmetric(vertical: 12.h),
      decoration: BoxDecoration(
        border: last
            ? null
            : const Border(bottom: BorderSide(color: AppColors.borderLight)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 6.h, right: 10.w),
            child: _dot(s.ongoing ? _green : AppColors.navy, 7),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8.w,
                  children: [
                    Text(
                        '${clockText(s.start.toLocal())} – '
                        '${s.ongoing ? 'now' : clockText(s.end!.toLocal())}',
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w700,
                            color: AppColors.textPrimary)),
                    if (s.ongoing)
                      Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: 8.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: _greenTint,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('Ongoing',
                            style: AppText.custom(
                                size: 11.5,
                                weight: FontWeight.w700,
                                color: _green)),
                      ),
                  ],
                ),
                SizedBox(height: 3.h),
                Text(sessionPlaces(s, livePlace: livePlace),
                    style: AppText.custom(
                        size: 12.5,
                        weight: FontWeight.w500,
                        color: AppColors.textPlaceholder)),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Text(formatHoursMinutes(s.length(now)),
              style: AppText.custom(
                  size: 14.5,
                  weight: FontWeight.w600,
                  color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}

// ── Shared bits ──
Widget _card({required Widget child, EdgeInsetsGeometry? padding}) => Container(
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

Widget _dot(Color c, [double size = 7]) => Container(
      width: size.r,
      height: size.r,
      decoration: BoxDecoration(color: c, shape: BoxShape.circle),
    );

/// "Check out now?" (design M4). Pops true on Check out.
class CheckOutSheet extends StatelessWidget {
  const CheckOutSheet({super.key, required this.status, this.day});
  final TrackingStatus status;
  final DayDetail? day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now().toUtc();
    final open = status.openSession!;
    final total = totalToday(
        dayHoursSeconds: day?.hoursSeconds ?? 0,
        generatedAt: day?.generatedAt,
        open: open,
        now: now);
    // Before the day loads, the open session is the whole day so far.
    final shownTotal = total < open.length(now) ? open.length(now) : total;
    final place = placeLabel([day?.lastSeen?.place, open.checkInPlace],
        located: day?.lastSeen != null);

    Widget tile(String label, String value) => Expanded(
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F8FA),
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: AppColors.borderLight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: AppText.custom(
                        size: 11.5,
                        weight: FontWeight.w500,
                        color: AppColors.textMuted)),
                SizedBox(height: 3.h),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value,
                      style: AppText.custom(
                          size: 16,
                          weight: FontWeight.w800,
                          color: AppColors.textPrimary)),
                ),
              ],
            ),
          ),
        );

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18.w, 6.h, 18.w, 12.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Check out now?',
                style: AppText.custom(
                    size: 20,
                    weight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2)),
            SizedBox(height: 14.h),
            Row(children: [
              tile('Checked in', clockText(open.checkedInAt.toLocal())),
              SizedBox(width: 8.w),
              tile('This session', formatHoursMinutes(open.length(now))),
              SizedBox(width: 8.w),
              tile('Total today', formatHoursMinutes(shownTotal)),
            ]),
            SizedBox(height: 14.h),
            Row(children: [
              Icon(PhosphorIconsRegular.mapPin,
                  size: 16.r, color: AppColors.textMuted),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(place,
                    style: AppText.custom(
                        size: 14,
                        weight: FontWeight.w600,
                        color: AppColors.textPrimary)),
              ),
            ]),
            SizedBox(height: 6.h),
            Text('Location sharing stops when you check out.',
                style: AppText.custom(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
            SizedBox(height: 18.h),
            SizedBox(
              width: double.infinity,
              height: 50.h,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r)),
                ),
                child: Text('Check out',
                    style: AppText.custom(
                        size: 16,
                        weight: FontWeight.w700,
                        color: AppColors.white)),
              ),
            ),
            SizedBox(height: 10.h),
            SizedBox(
              width: double.infinity,
              height: 50.h,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.borderInput),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12.r)),
                ),
                child: Text('Cancel',
                    style: AppText.custom(
                        size: 16,
                        weight: FontWeight.w600,
                        color: AppColors.textPrimary)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tracking details" — collapsed by default; opens to the live tracking
/// diagnostics and a Copy details button for support.
class _TrackingDetails extends ConsumerStatefulWidget {
  const _TrackingDetails({required this.diag, required this.status});
  final TrackingDiagnostics diag;
  final TrackingStatus status;

  @override
  ConsumerState<_TrackingDetails> createState() => _TrackingDetailsState();
}

class _TrackingDetailsState extends ConsumerState<_TrackingDetails> {
  bool _open = false;
  String _version = '';
  bool? _notifications;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _version = 'v${i.version}');
    }).catchError((_) {});
    ref.read(locationServiceProvider).notificationsGranted().then((g) {
      if (mounted) setState(() => _notifications = g);
    }).catchError((_) {});
  }

  String get _device => Platform.isAndroid
      ? 'Android'
      : Platform.isIOS
          ? 'iOS'
          : Platform.operatingSystem;

  String _permission(LocationAccess? a) => switch (a) {
        LocationAccess.always => 'Allow all the time',
        LocationAccess.whileInUse => 'While using the app',
        LocationAccess.denied || LocationAccess.deniedForever => 'Not allowed',
        LocationAccess.serviceOff => 'Phone location off',
        null => '—',
      };

  List<(String, String)> _rows() {
    final d = widget.diag;
    final fix = d.lastFix;
    final sent = fix == null
        ? '—'
        : '${clockText(fix.recordedAt.toLocal())}'
            '${fix.accuracyM == null ? '' : ' · ±${fix.accuracyM!.round()} m'}';
    return [
      ('Last location', sent),
      (
        'Last upload',
        d.lastUploadAt == null ? '—' : clockText(d.lastUploadAt!)
      ),
      (
        'Waiting to sync',
        '${d.pending} ${d.pending == 1 ? 'point' : 'points'}'
      ),
      (
        'Capture interval',
        'Every ${widget.status.config.sampleIntervalSeconds} s'
      ),
      ('Location permission', _permission(d.access)),
      ('Phone location', d.access == LocationAccess.serviceOff ? 'Off' : 'On'),
      (
        'Notifications',
        _notifications == null ? '—' : (_notifications! ? 'Allowed' : 'Off')
      ),
      (
        'App version · Device',
        [if (_version.isNotEmpty) _version, _device].join(' · ')
      ),
    ];
  }

  Future<void> _copy() async {
    final text = _rows().map((r) => '${r.$1}: ${r.$2}').join('\n');
    await Clipboard.setData(ClipboardData(text: 'Tracking details\n$text'));
    if (mounted) {
      ref.read(toastProvider.notifier).show('Tracking details copied');
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows();
    final access = widget.diag.access;
    final needsAlways =
        widget.status.checkedIn && access == LocationAccess.whileInUse;
    return _card(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18.r),
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
              child: Row(
                children: [
                  Icon(PhosphorIconsRegular.crosshair,
                      size: 18.r, color: AppColors.textLabel),
                  SizedBox(width: 12.w),
                  Expanded(
                    child: Text('Tracking details',
                        style: AppText.custom(
                            size: 15,
                            weight: FontWeight.w600,
                            color: AppColors.textSecondary)),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(PhosphorIconsRegular.caretDown,
                        size: 16.r, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
          ),
          if (_open)
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++)
                    Container(
                      padding: EdgeInsets.symmetric(vertical: 11.h),
                      decoration: const BoxDecoration(
                        border: Border(
                            bottom: BorderSide(color: AppColors.borderLight)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(rows[i].$1,
                              style: AppText.custom(
                                  size: 13.5,
                                  weight: FontWeight.w500,
                                  color: AppColors.textPlaceholder)),
                          SizedBox(width: 12.w),
                          Expanded(
                            child: Text(rows[i].$2,
                                textAlign: TextAlign.right,
                                style: AppText.custom(
                                    size: 13.5,
                                    weight: FontWeight.w600,
                                    color: AppColors.textPrimary)),
                          ),
                        ],
                      ),
                    ),
                  if (needsAlways) ...[
                    SizedBox(height: 12.h),
                    Text(
                        'Allow location "all the time" so tracking keeps going '
                        'with the screen off.',
                        style: AppText.custom(
                            size: 12.5,
                            weight: FontWeight.w500,
                            color: _amber)),
                    TextButton(
                      onPressed: () async {
                        await ref.read(locationServiceProvider).requestAlways();
                        await ref.read(trackingEngineProvider).flush();
                      },
                      child: const Text('Allow all the time'),
                    ),
                  ],
                  SizedBox(height: 14.h),
                  SizedBox(
                    width: double.infinity,
                    height: 46.h,
                    child: OutlinedButton.icon(
                      onPressed: _copy,
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.borderInput),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12.r)),
                      ),
                      icon: Icon(PhosphorIconsRegular.copy,
                          size: 18.r, color: AppColors.textPrimary),
                      label: Text('Copy details',
                          style: AppText.custom(
                              size: 15,
                              weight: FontWeight.w600,
                              color: AppColors.textPrimary)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A track with a navy thumb to drag to the end; [onConfirmed] fires when it
/// is dragged (almost) all the way, then the thumb springs back.
class SwipeToConfirm extends StatefulWidget {
  const SwipeToConfirm({
    super.key,
    required this.label,
    required this.onConfirmed,
    this.icon = PhosphorIconsRegular.arrowRight,
  });

  final String label;
  final VoidCallback onConfirmed;
  final IconData icon;

  @override
  State<SwipeToConfirm> createState() => _SwipeToConfirmState();
}

class _SwipeToConfirmState extends State<SwipeToConfirm>
    with SingleTickerProviderStateMixin {
  // Created in initState, not lazily: a `late final` initializer first ran in
  // dispose() when the thumb had never been dragged, and creating a ticker
  // there looks up TickerMode on an element already deactivated (UAT-2G).
  late final AnimationController _back;
  double _dx = 0;
  double _from = 0;

  @override
  void initState() {
    super.initState();
    _back = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 220))
      ..addListener(_springBack);
  }

  void _springBack() {
    if (!mounted) return;
    setState(() => _dx = _from * (1 - _back.value));
  }

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _release(double max) {
    final hit = _dx >= max * 0.85;
    _from = _dx;
    _back.forward(from: 0);
    if (hit) widget.onConfirmed();
  }

  @override
  Widget build(BuildContext context) {
    final h = 58.h;
    final thumb = 54.r;
    final pad = 2.r;
    return LayoutBuilder(builder: (context, c) {
      final max = c.maxWidth - thumb - pad * 2;
      final progress = max <= 0 ? 0.0 : (_dx / max).clamp(0.0, 1.0);
      return Container(
        height: h,
        decoration: BoxDecoration(
          color: const Color(0xFFEEF0F5),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: 1 - progress * 0.8,
                child: Padding(
                  padding: EdgeInsets.only(left: thumb * 0.6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(widget.label,
                          style: AppText.custom(
                              size: 15,
                              weight: FontWeight.w700,
                              color: AppColors.navy)),
                      SizedBox(width: 6.w),
                      Icon(PhosphorIconsRegular.caretDoubleRight,
                          size: 16.r, color: AppColors.navy.withOpacity(0.6)),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: pad + _dx,
              child: Semantics(
                button: true,
                label: widget.label,
                onTap: widget.onConfirmed,
                child: GestureDetector(
                  onHorizontalDragStart: (_) => _back.stop(),
                  onHorizontalDragUpdate: (d) =>
                      setState(() => _dx = (_dx + d.delta.dx).clamp(0.0, max)),
                  onHorizontalDragEnd: (_) => _release(max),
                  child: Container(
                    width: thumb,
                    height: thumb,
                    decoration: BoxDecoration(
                      color: AppColors.navy,
                      borderRadius: BorderRadius.circular(14.r),
                      boxShadow: [
                        BoxShadow(
                            color: AppColors.navy.withOpacity(0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3)),
                      ],
                    ),
                    alignment: Alignment.center,
                    child:
                        Icon(widget.icon, size: 22.r, color: AppColors.white),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }
}
