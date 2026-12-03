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

/// A server place label, or "Locating…" while the server is still naming it.
/// The server sends "Near X"; it is shown as-is.
String placeLabel(String place) => place.trim().isEmpty ? 'Locating…' : place;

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
