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
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../shell/application/providers/shell_providers.dart';
import '../application/attendance_day_controller.dart';

/// My Attendance — designs `myattend.png` (not checked in), `swipein.png`
/// (checked in), `checkout.png` (confirm sheet) and `swipeout.png` (checked
/// out). UI only: swiping records times in memory via
/// [attendanceDayProvider]; the place name and working hours are fixed
/// placeholders, and no location is read or sent.
class MyAttendanceScreen extends ConsumerStatefulWidget {
  const MyAttendanceScreen({super.key});

  @override
  ConsumerState<MyAttendanceScreen> createState() => _MyAttendanceScreenState();
}

// Placeholders until attendance settings / location are wired.
const _hours = '9:30 AM – 6:30 PM · Mon-Sat';
const _place = 'Near Edappally, Kochi';
const _placeShort = 'Near Edappally';

const _green = Color(0xFF3E8E4A);
const _greenTint = Color(0xFFE8F3EA);
const _blue = Color(0xFF1D4ED8);
const _grey = Color(0xFF9CA0A8);

String _today() {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  final d = DateTime.now();
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
}

/// "9:22 AM" — the designs use 12-hour time here.
String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// "0h 03m".
String _hm(Duration d) =>
    '${d.inHours}h ${(d.inMinutes % 60).toString().padLeft(2, '0')}m';

/// "00:03:36".
String _hms(Duration d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
}

class _MyAttendanceScreenState extends ConsumerState<MyAttendanceScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Repaint every second so the timer and "x min ago" stay live.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(attendanceDayProvider).checkedIn) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _confirmCheckOut() async {
    final ok = await showClozrSheet<bool>(
      context: context,
      builder: (_) => _CheckOutSheet(day: ref.read(attendanceDayProvider)),
    );
    if (ok == true) ref.read(attendanceDayProvider.notifier).checkOut();
  }

  @override
  Widget build(BuildContext context) {
    final day = ref.watch(attendanceDayProvider);
    final now = DateTime.now();
    return Scaffold(
      backgroundColor: AppColors.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _header(context),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 24.h),
                children: [
                  _statusCard(day, now),
                  SizedBox(height: 14.h),
                  _detailsCard(day, now),
                  SizedBox(height: 14.h),
                  _sessionsCard(day, now),
                  SizedBox(height: 14.h),
                  _routeCard(day),
                  SizedBox(height: 14.h),
                  _TrackingDetails(day: day),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Header ──
  Widget _header(BuildContext context) => Container(
        color: AppColors.white,
        padding: EdgeInsets.fromLTRB(6.w, 8.h, 16.w, 10.h),
        child: Row(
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
              child: Icon(PhosphorIconsFill.mapPin,
                  size: 20.r, color: AppColors.navy),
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
                  Text('Today · ${_today()}',
                      style: AppText.custom(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: AppColors.textMuted)),
                ],
              ),
            ),
            Material(
              color: AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12.r),
                side: const BorderSide(color: AppColors.borderCard),
              ),
              child: InkWell(
                onTap: () => context.push(Routes.attendanceHistory),
                customBorder: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r)),
                child: SizedBox(
                  width: 40.r,
                  height: 40.r,
                  child: Icon(PhosphorIconsRegular.clockCounterClockwise,
                      size: 20.r, color: AppColors.textPrimary),
                ),
              ),
            ),
          ],
        ),
      );

  // ── Status card ──
  Widget _statusCard(AttendanceDay day, DateTime now) {
    final inNow = day.checkedIn;
    final last = day.last;
    final title = inNow
        ? 'Checked in'
        : (last == null ? 'Not checked in' : 'Checked out');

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
              _sharingChip(inNow),
            ],
          ),
          if (last == null) ...[
            SizedBox(height: 4.h),
            Text('Working hours $_hours',
                style: AppText.custom(
                    size: 13,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
          ] else ...[
            SizedBox(height: 6.h),
            Text(_hms(day.total(now)),
                style: AppText.custom(
                    size: 40,
                    weight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.5,
                    height: 1.1)),
            Text('Hours today',
                style: AppText.custom(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: AppColors.textPlaceholder)),
            SizedBox(height: 6.h),
            if (inNow)
              Row(children: [
                Icon(PhosphorIconsFill.checkCircle, size: 16.r, color: _green),
                SizedBox(width: 6.w),
                Expanded(
                  child: Text('Checked in at ${_clock(last.start)} · $_place',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.custom(
                          size: 13.5, weight: FontWeight.w600, color: _green)),
                ),
              ])
            else
              Text('Checked out at ${_clock(last.end!)} · $_placeShort',
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textMuted)),
          ],
          SizedBox(height: 16.h),
          SwipeToConfirm(
            // A new key per state so the thumb starts at the left again.
            key: ValueKey(inNow),
            label: inNow ? 'Swipe to check out' : 'Swipe to check in',
            icon: inNow
                ? PhosphorIconsRegular.signOut
                : PhosphorIconsRegular.arrowRight,
            onConfirmed: inNow
                ? _confirmCheckOut
                : () => ref.read(attendanceDayProvider.notifier).checkIn(),
          ),
        ],
      ),
    );
  }

  Widget _sharingChip(bool on) => Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
        decoration: BoxDecoration(
          color: on ? _greenTint : AppColors.bgChipGrey,
          borderRadius: BorderRadius.circular(8.r),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _dot(on ? _green : _grey),
            SizedBox(width: 6.w),
            Text(on ? 'Sharing on' : 'Sharing off',
                style: AppText.custom(
                    size: 12,
                    weight: FontWeight.w600,
                    color: on ? _green : AppColors.textLabel)),
          ],
        ),
      );

  // ── Details card ──
  Widget _detailsCard(AttendanceDay day, DateTime now) {
    final inNow = day.checkedIn;
    final last = day.last;
    TextStyle strong() => AppText.custom(
        size: 14, weight: FontWeight.w600, color: AppColors.textPrimary);

    final attendance = inNow
        ? 'Checked in at ${_clock(last!.start)}'
        : (last == null
            ? 'Not checked in'
            : 'Checked out at ${_clock(last.end!)}');

    // Points every 5 minutes: "just now" right after one, else minutes since.
    String updated() {
      final m = now.difference(last!.start).inMinutes % 5;
      return m == 0 ? 'just now' : '$m min ago';
    }

    final n = day.sessions.length;
    return _card(
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 2.h),
      child: Column(
        children: [
          _row('Attendance', Text(attendance, style: strong())),
          _row(
            'Location sharing',
            Row(mainAxisSize: MainAxisSize.min, children: [
              _dot(inNow ? _green : _grey, 8),
              SizedBox(width: 8.w),
              Text(inNow ? 'On' : 'Off',
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w500,
                      color: inNow ? _green : AppColors.textMuted)),
            ]),
          ),
          inNow
              ? _row(
                  'Current location',
                  Text('$_place · updated ${updated()}',
                      textAlign: TextAlign.right, style: strong()),
                  wrap: true)
              : _row('Current location',
                  Text('Not shared while checked out', style: strong())),
          _row(
              'Hours today',
              Text(
                  '${_hm(day.total(now))} · $n ${n == 1 ? 'session' : 'sessions'}',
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
  Widget _sessionsCard(AttendanceDay day, DateTime now) {
    Widget session(AttendanceSession s, bool last) => Container(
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
                    Row(children: [
                      Text(
                          '${_clock(s.start)} – '
                          '${s.ongoing ? 'now' : _clock(s.end!)}',
                          style: AppText.custom(
                              size: 15,
                              weight: FontWeight.w700,
                              color: AppColors.textPrimary)),
                      if (s.ongoing) ...[
                        SizedBox(width: 8.w),
                        Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: 8.w, vertical: 3.h),
                          decoration: BoxDecoration(
                            color: _greenTint,
                            borderRadius: BorderRadius.circular(6.r),
                          ),
                          child: Text('Ongoing',
                              style: AppText.custom(
                                  size: 11.5,
                                  weight: FontWeight.w700,
                                  color: _green)),
                        ),
                      ],
                    ]),
                    SizedBox(height: 3.h),
                    Text(
                        '$_placeShort → '
                        '${s.ongoing ? 'checked in' : _placeShort}',
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w500,
                            color: AppColors.textPlaceholder)),
                  ],
                ),
              ),
              Text(_hm(s.length(now)),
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
          Text('Today’s sessions',
              style: AppText.custom(
                  size: 16,
                  weight: FontWeight.w700,
                  color: AppColors.textPrimary)),
          if (day.sessions.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: 12.h, bottom: 12.h),
              child: Text('No sessions yet today.',
                  style: AppText.custom(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: AppColors.textPlaceholder)),
            )
          else
            for (var i = 0; i < day.sessions.length; i++)
              session(day.sessions[i], i == day.sessions.length - 1),
        ],
      ),
    );
  }

  // ── Route ──
  Widget _routeCard(AttendanceDay day) {
    Widget legend(Color c, String l) => Padding(
          padding: EdgeInsets.only(left: 10.w),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _dot(c, 8),
            SizedBox(width: 5.w),
            Text(l,
                style: AppText.custom(
                    size: 12,
                    weight: FontWeight.w500,
                    color: AppColors.textMuted)),
          ]),
        );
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
              legend(_green, 'In'),
              legend(AppColors.navy, 'Out'),
              legend(_blue, 'Now'),
            ],
          ),
          SizedBox(height: 14.h),
          if (day.sessions.isEmpty)
            Container(
              width: double.infinity,
              height: 120.h,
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
                  Text('Your route appears here after you check in.',
                      textAlign: TextAlign.center,
                      style: AppText.custom(
                          size: 13,
                          weight: FontWeight.w500,
                          color: AppColors.textPlaceholder)),
                ],
              ),
            )
          else
            AttendanceRoutePlaceholder(checkedIn: day.checkedIn),
          SizedBox(height: 10.h),
          Text('This is the same view your manager sees.',
              style: AppText.custom(
                  size: 12.5,
                  weight: FontWeight.w500,
                  color: AppColors.textPlaceholder)),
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

/// A plain map-like panel with the day's markers, standing in for the real
/// map until location is wired.
class AttendanceRoutePlaceholder extends StatelessWidget {
  const AttendanceRoutePlaceholder({super.key, required this.checkedIn});
  final bool checkedIn;

  @override
  Widget build(BuildContext context) {
    Widget marker(Color c, {bool halo = false}) => Container(
          width: (halo ? 22 : 12).r,
          height: (halo ? 22 : 12).r,
          decoration: BoxDecoration(
            color: halo ? c.withOpacity(0.18) : c,
            shape: BoxShape.circle,
            border: halo ? null : Border.all(color: AppColors.white, width: 2),
          ),
          alignment: Alignment.center,
          child: halo ? _dot(c, 10) : null,
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14.r),
      child: Container(
        height: 150.h,
        color: const Color(0xFFF4F5F2),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _GridPainter())),
            Positioned(left: 70.w, top: 70.h, child: marker(_green)),
            if (!checkedIn)
              Positioned(left: 150.w, top: 52.h, child: marker(AppColors.navy)),
            if (checkedIn)
              Positioned(
                  left: 140.w, top: 60.h, child: marker(_blue, halo: true)),
          ],
        ),
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final road = Paint()
      ..color = const Color(0xFFE4E6E1)
      ..strokeWidth = 6;
    final lane = Paint()
      ..color = const Color(0xFFEAECE7)
      ..strokeWidth = 2;
    for (var x = 0.0; x < size.width; x += 46) {
      canvas.drawLine(Offset(x, 0), Offset(x + 30, size.height), lane);
    }
    for (var y = 20.0; y < size.height; y += 38) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y - 12), lane);
    }
    canvas.drawLine(Offset(0, size.height * 0.62),
        Offset(size.width, size.height * 0.38), road);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// "Check out now?" (design: `assets/checkout.png`). Pops true on Check out.
class _CheckOutSheet extends StatelessWidget {
  const _CheckOutSheet({required this.day});
  final AttendanceDay day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cur = day.current!;
    Widget row(String l, String v, {bool last = false}) => Container(
          padding: EdgeInsets.symmetric(vertical: 13.h),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: AppColors.borderGrey)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(l,
                    style: AppText.custom(
                        size: 14,
                        weight: FontWeight.w500,
                        color: AppColors.textMuted)),
              ),
              Text(v,
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w700,
                      color: AppColors.textPrimary)),
            ],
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
            Container(
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 2.h),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F5F7),
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Column(children: [
                row('Checked in at', _clock(cur.start)),
                row('This session', _hm(cur.length(now))),
                row('Total today', _hm(day.total(now)), last: true),
              ]),
            ),
            SizedBox(height: 14.h),
            Row(children: [
              Icon(PhosphorIconsFill.mapPin, size: 16.r, color: _blue),
              SizedBox(width: 8.w),
              Text(_place,
                  style: AppText.custom(
                      size: 14,
                      weight: FontWeight.w600,
                      color: AppColors.textPrimary)),
            ]),
            SizedBox(height: 6.h),
            Text('Location sharing stops when you check out.',
                style: AppText.custom(
                    size: 12.5,
                    weight: FontWeight.w500,
                    color: AppColors.textPlaceholder)),
            SizedBox(height: 18.h),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: SizedBox(
                    height: 50.h,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.borderInput),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r)),
                      ),
                      child: Text('Cancel',
                          style: AppText.custom(
                              size: 16,
                              weight: FontWeight.w600,
                              color: AppColors.textPrimary)),
                    ),
                  ),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  flex: 4,
                  child: SizedBox(
                    height: 50.h,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14.r)),
                      ),
                      icon: Icon(PhosphorIconsRegular.signOut,
                          size: 20.r, color: AppColors.white),
                      label: Text('Check out',
                          style: AppText.custom(
                              size: 16,
                              weight: FontWeight.w700,
                              color: AppColors.white)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// "Tracking details" (design: `assets/trackdets.png`) — collapsed by
/// default; opens to the tracking diagnostics and a Copy details button for
/// support. UI only: apart from the app version, the values are placeholders
/// until location and permissions are wired.
class _TrackingDetails extends ConsumerStatefulWidget {
  const _TrackingDetails({required this.day});
  final AttendanceDay day;

  @override
  ConsumerState<_TrackingDetails> createState() => _TrackingDetailsState();
}

class _TrackingDetailsState extends ConsumerState<_TrackingDetails> {
  bool _open = false;
  String _version = '';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _version = 'v${i.version}');
    }).catchError((_) {});
  }

  String get _device => Platform.isAndroid
      ? 'Android'
      : Platform.isIOS
          ? 'iOS'
          : Platform.operatingSystem;

  List<(String, String)> _rows() {
    final last = widget.day.last;
    final sent =
        last == null ? '—' : '${_clock(last.end ?? DateTime.now())} · ±18 m';
    return [
      ('Last location sent', sent),
      ('Waiting to sync', '0 points'),
      ('Capture interval', 'Every 5 min'),
      ('Location permission', 'While using the app'),
      ('Phone location', 'On'),
      ('Notifications', 'Allowed'),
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
                  Icon(PhosphorIconsRegular.wrench,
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
  late final AnimationController _back = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => setState(() => _dx = _from * (1 - _back.value)));
  double _dx = 0;
  double _from = 0;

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
