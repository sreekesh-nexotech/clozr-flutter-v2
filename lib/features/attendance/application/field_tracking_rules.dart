import '../../../core/network/app_error.dart';
import '../domain/entities/field_tracking.dart';

/// Pure Field Pulse logic: error wording, distances and durations. No Flutter,
/// no I/O — unit-tested directly.
///
/// The backend's error handler flattens most error codes to the HTTP status
/// (`{code: 403, message}`), so refusals are told apart by status, endpoint
/// and — where two share a status — by the server's sentence. Only
/// `OUTSIDE_VISIT_RADIUS` keeps a machine code.

/// Why a day check-in was refused.
enum CheckInRefusal {
  /// The role is not tracked.
  notTracked,
  outsideHours,
  alreadyCheckedIn,
  other,
}

CheckInRefusal checkInRefusal(AppError e) {
  if (e.statusCode == 409) return CheckInRefusal.alreadyCheckedIn;
  if (e.statusCode == 403) {
    final m = e.message.toLowerCase();
    if (m.contains('business hours') || m.contains('hours')) {
      return CheckInRefusal.outsideHours;
    }
    return CheckInRefusal.notTracked;
  }
  return CheckInRefusal.other;
}

/// The sentence shown when check-in fails.
String checkInErrorText(AppError e) => switch (checkInRefusal(e)) {
      CheckInRefusal.notTracked =>
        'Field tracking is not turned on for your role. Ask your admin to enable it.',
      CheckInRefusal.outsideHours =>
        'You can only check in during working hours.',
      CheckInRefusal.alreadyCheckedIn => 'You are already checked in.',
      CheckInRefusal.other => e.bareMessage,
    };

/// `(distance, radius)` when a place check-in failed for being too far away.
({int distanceM, int radiusM})? outsideVisitRadius(AppError e) {
  if (e.code != 'OUTSIDE_VISIT_RADIUS') return null;
  final c = e.causeMap;
  final d = c['distance_m'];
  final r = c['radius_m'];
  if (d is! num || r is! num) return null;
  return (distanceM: d.round(), radiusM: r.round());
}

/// The sentence shown when a place check-in fails.
String visitErrorText(AppError e) {
  final far = outsideVisitRadius(e);
  if (far != null) {
    return "You're ${formatDistance(far.distanceM)} away. "
        'Move within ${formatDistance(far.radiusM)} to check in.';
  }
  if (e.statusCode == 409) {
    final m = e.message.toLowerCase();
    if (m.contains('in progress')) {
      return 'Another check-in is in progress. Try again in a moment.';
    }
    return 'Check in for the day before checking in at a place.';
  }
  if (e.statusCode == 404) {
    return 'This place is no longer available.';
  }
  if (e.statusCode == 400 && e.message.toLowerCase().contains('no location')) {
    return 'This lead has no location yet. Pin it on the lead first.';
  }
  return e.bareMessage;
}

/// "640 m", "1.2 km", "12 km".
String formatDistance(int meters) {
  if (meters < 1000) return '$meters m';
  final km = meters / 1000;
  return km < 10 ? '${km.toStringAsFixed(1)} km' : '${km.round()} km';
}

/// "4h 36m", "50m", "0m".
String formatHoursMinutes(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  return h == 0 ? '${m}m' : '${h}h ${m}m';
}

/// The live timer: "0:50:55".
String formatTimer(Duration d) {
  final s = d.isNegative ? Duration.zero : d;
  final h = s.inHours;
  final m = (s.inMinutes % 60).toString().padLeft(2, '0');
  final sec = (s.inSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$sec';
}

/// "Updated 2 min ago" for the current-location row.
String updatedAgo(DateTime? at, DateTime now) {
  if (at == null) return '';
  final m = now.difference(at).inMinutes;
  if (m < 1) return 'Updated just now';
  if (m < 60) return 'Updated $m min ago';
  final h = m ~/ 60;
  return 'Updated $h h ago';
}

/// The first named place in [places] (newest first: last seen, then the
/// check-in place). The server sends "Near X" and names a place a moment after
/// the fix, so an empty label is normal: with a position ([located]) that
/// reads "Location found", without one "Locating…".
String placeLabel(Iterable<String?> places, {bool located = false}) {
  for (final p in places) {
    if (p != null && p.trim().isNotEmpty) return p.trim();
  }
  return located ? 'Location found' : 'Locating…';
}

/// Whether a GPS fix is good enough to pin a lead to where the member stands.
bool goodEnoughToPin(LocationFix fix) =>
    (fix.accuracyM ?? double.infinity) <= 50;

/// Today's total: closed sessions from the day plus the open one up to [now].
///
/// [dayHoursSeconds] is the server's total at the time it was read; the open
/// session's time since then is added so the number keeps ticking.
Duration totalToday(
    {required int dayHoursSeconds,
    DateTime? generatedAt,
    TrackingSession? open,
    required DateTime now}) {
  final base = Duration(seconds: dayHoursSeconds);
  if (open == null || generatedAt == null) return base;
  final extra = now.difference(generatedAt);
  return extra.isNegative ? base : base + extra;
}

/// `YYYY-MM-DD` for a local calendar date.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// `YYYY-MM`.
String isoMonth(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// "9:30 AM" from minutes after midnight (context `start_minutes`).
String clockFromMinutes(int minutes) {
  final m = minutes % 1440;
  final h24 = m ~/ 60;
  final h = h24 % 12 == 0 ? 12 : h24 % 12;
  return '$h:${(m % 60).toString().padLeft(2, '0')} ${h24 < 12 ? 'AM' : 'PM'}';
}

/// "9:22 AM" — the attendance designs use 12-hour time. Pass a local time.
String clockText(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'AM' : 'PM'}';
}

/// One check-in › check-out span as the sessions list shows it.
class SessionRow {
  const SessionRow(
      {required this.sessionId,
      required this.start,
      this.end,
      this.inPlace = '',
      this.outPlace = '',
      this.endReason = ''});
  final String sessionId;
  final DateTime start;

  /// Null while still open.
  final DateTime? end;
  final String inPlace;
  final String outPlace;
  final String endReason;

  bool get ongoing => end == null;
  Duration length(DateTime now) => (end ?? now).difference(start);
}

/// The status card's "Checked out at 6:05 PM · near Kakkanad" line for the
/// day's [last] session.
///
/// [last] can still be open here: the tracking status (no open session) and
/// the day's timeline come from two endpoints that refresh separately, so for
/// a moment right after a check-out the timeline has no `check_out` yet. That
/// used to be `last.end!` — a null-check crash on the attendance screen
/// (UAT-2H). Without an end time the line just says "Checked out".
String checkedOutText(SessionRow last, {bool withPlace = true}) {
  final end = last.end;
  if (end == null) return 'Checked out';
  final place =
      withPlace && last.outPlace.isNotEmpty ? ' · ${last.outPlace}' : '';
  return 'Checked out at ${clockText(end.toLocal())}$place';
}

/// The day's sessions, oldest first, rebuilt from its timeline's check-in /
/// check-out pairs (both carry `session_id`).
List<SessionRow> sessionsOf(DayDetail day) {
  final starts = <String, TimelineEntry>{};
  final ends = <String, TimelineEntry>{};
  final order = <String>[];
  for (final e in day.timeline) {
    final id = e.sessionId;
    if (id == null) continue;
    if (e.type == 'check_in' && e.at != null) {
      if (!starts.containsKey(id)) order.add(id);
      starts[id] = e;
    } else if (e.type == 'check_out' && e.at != null) {
      ends[id] = e;
    }
  }
  final rows = [
    for (final id in order)
      SessionRow(
        sessionId: id,
        start: starts[id]!.at!,
        end: ends[id]?.at,
        inPlace: starts[id]!.place,
        outPlace: ends[id]?.place ?? '',
        endReason: ends[id]?.endReason ?? '',
      ),
  ]..sort((a, b) => a.start.compareTo(b.start));
  return rows;
}

/// "In near Edappally · out near Palarivattom" (design M3/M6).
String sessionPlaces(SessionRow s, {String livePlace = ''}) {
  String near(String p) => p.trim().isEmpty
      ? ''
      : p.replaceFirst(RegExp(r'^Near ', caseSensitive: false), 'near ');
  final inText = near(s.inPlace);
  final first = inText.isEmpty ? 'Checked in' : 'In $inText';
  if (s.ongoing) {
    final now = near(livePlace);
    return now.isEmpty ? first : '$first · now $now';
  }
  if (s.endReason == 'auto_business_hours') return '$first · auto checked out';
  if (s.endReason == 'admin') return '$first · checked out by admin';
  final out = near(s.outPlace);
  return out.isEmpty ? first : '$first · out $out';
}

/// "Mon, 13 Nov".
String shortDate(DateTime d) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return '${days[d.weekday - 1]}, ${d.day} ${monthShort(d.month)}';
}

String monthShort(int m) => const [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ][m - 1];

String monthLong(int m) => const [
      'January', 'February', 'March', 'April', 'May', 'June', //
      'July', 'August', 'September', 'October', 'November', 'December'
    ][m - 1];

/// "9:30 AM – 6:30 PM · Mon–Sat" from the org's working hours.
String workingHoursText(TrackingContext c) {
  final s = c.startMinutes;
  final e = c.endMinutes;
  if (!c.restricted || s == null || e == null) return 'No fixed hours';
  return '${clockFromMinutes(s)} – ${clockFromMinutes(e)} · ${workingDaysText(c.workingDays)}';
}

/// "Mon–Sat", "Every day", "Mon, Wed, Fri" (Sunday = 0).
String workingDaysText(List<int> days) {
  const names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  final set = days.toSet();
  if (set.length == 7) return 'Every day';
  if (set.isEmpty) return 'No working days';
  // Monday-first order so Mon–Sat reads as a run.
  final order = [1, 2, 3, 4, 5, 6, 0].where(set.contains).toList();
  final pos = [
    for (final d in order) [1, 2, 3, 4, 5, 6, 0].indexOf(d)
  ];
  final contiguous = pos.last - pos.first == pos.length - 1;
  if (contiguous && order.length >= 3) {
    return '${names[order.first]}–${names[order.last]}';
  }
  return order.map((d) => names[d]).join(', ');
}
