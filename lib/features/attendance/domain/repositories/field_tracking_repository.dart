import '../entities/field_tracking.dart';

/// Field Pulse for the signed-in member (`/api/v1/field-tracking/me/…`).
///
/// Every method throws `AppError` on failure (the app-wide convention).
abstract class FieldTrackingRepository {
  Future<TrackingStatus> status();

  Future<TrackingContext> context();

  /// Presence must come from a GPS [fix], never from a map pick.
  Future<TrackingSession> checkIn(LocationFix fix);

  /// [fix] is optional: a phone with location off can still check out.
  Future<TrackingSession> checkOut([LocationFix? fix]);

  Future<PointsResult> uploadPoints(String sessionId, List<TrackPoint> points,
      {DeviceLocationState? deviceState});

  /// [date] `YYYY-MM-DD`; null = the org's today.
  Future<DayDetail> day([String? date]);

  /// [month] `YYYY-MM`; null = this month.
  Future<MonthAttendance> month([String? month]);

  /// Places near [fix] (or the last uploaded position when null). Needs an
  /// open day session.
  Future<NearbyPlaces> nearby(
      {LocationFix? fix, int radiusM = 5000, String kind = 'all'});

  /// Exactly one of [siteId] / [leadId].
  Future<Visit> visitCheckIn(LocationFix fix, {String? siteId, String? leadId});

  Future<Visit> visitCheckOut([LocationFix? fix]);

  Future<List<Visit>> visits([String? date]);

  Future<List<FieldSite>> sites({String? search});
}
