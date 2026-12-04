import '../../../../core/network/app_error.dart';
import '../../domain/entities/field_tracking.dart';
import '../../domain/repositories/field_tracking_repository.dart';
import '../data_sources/remote/field_tracking_remote_ds.dart';

/// API-backed Field Pulse.
class FieldTrackingApiRepository implements FieldTrackingRepository {
  const FieldTrackingApiRepository(this._remote);

  final FieldTrackingRemoteDataSource _remote;

  @override
  Future<TrackingStatus> status() => _remote.status();

  @override
  Future<TrackingContext> context() => _remote.context();

  @override
  Future<TrackingSession> checkIn(LocationFix fix) => _remote.checkIn(fix);

  @override
  Future<TrackingSession> checkOut([LocationFix? fix]) => _remote.checkOut(fix);

  @override
  Future<PointsResult> uploadPoints(String sessionId, List<TrackPoint> points,
          {DeviceLocationState? deviceState}) =>
      _remote.uploadPoints(sessionId, points, deviceState: deviceState);

  @override
  Future<DayDetail> day([String? date]) => _remote.day(date);

  @override
  Future<MonthAttendance> month([String? month]) => _remote.month(month);

  @override
  Future<NearbyPlaces> nearby(
          {LocationFix? fix, int radiusM = 5000, String kind = 'all'}) =>
      _remote.nearby(fix: fix, radiusM: radiusM, kind: kind);

  @override
  Future<Visit> visitCheckIn(LocationFix fix,
          {String? siteId, String? leadId}) =>
      _remote.visitCheckIn(fix, siteId: siteId, leadId: leadId);

  @override
  Future<Visit> visitCheckOut([LocationFix? fix]) => _remote.visitCheckOut(fix);

  @override
  Future<List<Visit>> visits([String? date]) => _remote.visits(date);

  @override
  Future<List<FieldSite>> sites({String? search}) =>
      _remote.sites(search: search);

  @override
  Future<Roster> roster(String date) => _remote.roster(date);

  @override
  Future<DayDetail> memberDay(String userId, String date) =>
      _remote.memberDay(userId, date);

  @override
  Future<MonthAttendance> memberMonth(String userId, String month) =>
      _remote.memberMonth(userId, month);

  @override
  Future<TeamVisitPage> teamVisits(
          {required String from,
          required String to,
          String? teamId,
          String? memberId,
          int page = 1}) =>
      _remote.teamVisits(
          from: from, to: to, teamId: teamId, memberId: memberId, page: page);
}

/// Mock mode (no API): the member is not tracked, so check-in stays hidden.
/// Every write refuses.
class FieldTrackingUnavailableRepository implements FieldTrackingRepository {
  const FieldTrackingUnavailableRepository();

  static const _off = AppError(
      type: AppErrorType.forbidden,
      message: 'Field tracking needs a connection to the Clozr server.');

  @override
  Future<TrackingStatus> status() async => const TrackingStatus();

  @override
  Future<TrackingContext> context() async => const TrackingContext();

  @override
  Future<TrackingSession> checkIn(LocationFix fix) => throw _off;

  @override
  Future<TrackingSession> checkOut([LocationFix? fix]) => throw _off;

  @override
  Future<PointsResult> uploadPoints(String sessionId, List<TrackPoint> points,
          {DeviceLocationState? deviceState}) =>
      throw _off;

  @override
  Future<DayDetail> day([String? date]) async => DayDetail(date: date ?? '');

  @override
  Future<MonthAttendance> month([String? month]) async =>
      MonthAttendance(month: month ?? '');

  @override
  Future<NearbyPlaces> nearby(
          {LocationFix? fix, int radiusM = 5000, String kind = 'all'}) async =>
      const NearbyPlaces();

  @override
  Future<Visit> visitCheckIn(LocationFix fix,
          {String? siteId, String? leadId}) =>
      throw _off;

  @override
  Future<Visit> visitCheckOut([LocationFix? fix]) => throw _off;

  @override
  Future<List<Visit>> visits([String? date]) async => const [];

  @override
  Future<List<FieldSite>> sites({String? search}) async => const [];

  @override
  Future<Roster> roster(String date) => throw _off;

  @override
  Future<DayDetail> memberDay(String userId, String date) => throw _off;

  @override
  Future<MonthAttendance> memberMonth(String userId, String month) =>
      throw _off;

  @override
  Future<TeamVisitPage> teamVisits(
          {required String from,
          required String to,
          String? teamId,
          String? memberId,
          int page = 1}) =>
      throw _off;
}
