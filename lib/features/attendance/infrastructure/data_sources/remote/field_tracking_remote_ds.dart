import '../../../../../core/network/api_endpoints.dart';
import '../../../../../core/network/api_service.dart';
import '../../../domain/entities/field_tracking.dart';

/// Remote Field Pulse (`/field-tracking/`). HTTP + JSON → entity mapping only.
/// The mappers are static and lenient (a malformed row is skipped, a missing
/// field reads as its default) so they can be unit-tested on raw JSON.
class FieldTrackingRemoteDataSource {
  const FieldTrackingRemoteDataSource(this._api);

  final ApiService _api;

  static Map<String, dynamic> _fix(LocationFix f) => {
        'lat': _round6(f.lat),
        'lng': _round6(f.lng),
        if (f.accuracyM != null) 'accuracy_m': f.accuracyM,
        'is_mock': f.isMock,
      };

  static double _round6(double v) => (v * 1e6).roundToDouble() / 1e6;

  Future<TrackingStatus> status() async =>
      mapStatus(_map(await _api.get(ApiEndpoints.ftStatus, quiet: true)));

  Future<TrackingContext> context() async =>
      mapContext(_map(await _api.get(ApiEndpoints.ftContext, quiet: true)));

  Future<TrackingSession> checkIn(LocationFix fix) async =>
      _session(await _api.post(ApiEndpoints.ftCheckIn, body: _fix(fix)));

  Future<TrackingSession> checkOut([LocationFix? fix]) async =>
      _session(await _api.post(ApiEndpoints.ftCheckOut,
          body: fix == null
              ? const <String, dynamic>{}
              : {'lat': _round6(fix.lat), 'lng': _round6(fix.lng)}));

  /// A background write: no list refresh, no toast — the tracking engine
  /// retries on its own.
  Future<PointsResult> uploadPoints(String sessionId, List<TrackPoint> points,
      {DeviceLocationState? deviceState}) async {
    final body =
        _map(await _api.post(ApiEndpoints.ftPoints, background: true, body: {
      'session_id': sessionId,
      if (deviceState != null) 'device_state': deviceState.toJson(),
      'points': [for (final p in points) p.toJson()],
    }));
    return (
      received: _int(body['received']),
      accepted: _int(body['accepted']),
      rejected: _int(body['rejected']),
    );
  }

  Future<DayDetail> day([String? date]) async => mapDay(_map(await _api
      .get(ApiEndpoints.ftDay, query: date == null ? null : {'date': date})));

  Future<MonthAttendance> month([String? month]) async =>
      mapMonth(_map(await _api.get(ApiEndpoints.ftMonth,
          query: month == null ? null : {'month': month})));

  Future<NearbyPlaces> nearby(
          {LocationFix? fix, int radiusM = 5000, String kind = 'all'}) async =>
      mapNearby(_map(await _api.get(ApiEndpoints.ftNearby, query: {
        if (fix != null) 'lat': _round6(fix.lat),
        if (fix != null) 'lng': _round6(fix.lng),
        'radius_m': radiusM,
        'kind': kind,
      })));

  Future<Visit> visitCheckIn(LocationFix fix,
      {String? siteId, String? leadId}) async {
    assert((siteId == null) != (leadId == null),
        'Send exactly one of siteId or leadId.');
    return _visit(await _api.post(ApiEndpoints.ftVisitCheckIn, body: {
      ..._fix(fix),
      if (siteId != null) 'site_id': siteId,
      if (leadId != null) 'lead_id': leadId,
    }));
  }

  Future<Visit> visitCheckOut([LocationFix? fix]) async =>
      _visit(await _api.post(ApiEndpoints.ftVisitCheckOut,
          body: fix == null
              ? const <String, dynamic>{}
              : {'lat': _round6(fix.lat), 'lng': _round6(fix.lng)}));

  Future<List<Visit>> visits([String? date]) async {
    final body = _map(await _api.get(ApiEndpoints.ftVisits,
        query: date == null ? null : {'date': date}));
    return _list(body['visits'], mapVisit);
  }

  Future<List<FieldSite>> sites({String? search}) async {
    final body = await _api.getAllPages(ApiEndpoints.ftSites, query: {
      'active': 'true',
      if (search != null && search.isNotEmpty) 'search': search,
    });
    final rows = body is Map ? body['results'] : body;
    return _list(rows, mapSite);
  }

  // ── Team (viewers) ──────────────────────────────────────────────────────────
  Future<Roster> roster(String date) async => mapRoster(
      _map(await _api.get(ApiEndpoints.ftRoster, query: {'date': date})));

  Future<DayDetail> memberDay(String userId, String date) async => mapDay(_map(
      await _api.get(ApiEndpoints.ftMemberDay(userId), query: {'date': date})));

  Future<MonthAttendance> memberMonth(String userId, String month) async =>
      mapMonth(_map(await _api
          .get(ApiEndpoints.ftMemberMonth(userId), query: {'month': month})));

  Future<TeamVisitPage> teamVisits(
          {required String from,
          required String to,
          String? teamId,
          String? memberId,
          int page = 1}) async =>
      mapTeamVisitPage(_map(await _api.get(ApiEndpoints.ftTeamVisits, query: {
        'from': from,
        'to': to,
        'page': page,
        if (teamId != null) 'team': teamId,
        if (memberId != null) 'member': memberId,
      })));

  static TrackingSession _session(dynamic body) {
    final s = mapSession(body);
    if (s == null) {
      throw const FormatException('Unexpected response from the server.');
    }
    return s;
  }

  static Visit _visit(dynamic body) {
    final v = mapVisit(body);
    if (v == null) {
      throw const FormatException('Unexpected response from the server.');
    }
    return v;
  }

  // ── mappers ────────────────────────────────────────────────────────────────
  static Map<String, dynamic> _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : const <String, dynamic>{};
  static int _int(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;
  static int? _intOrNull(Object? v) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}');
  static double? _double(Object? v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
  static String _str(Object? v) => v is String ? v : '';
  static String? _strOrNull(Object? v) =>
      v is String && v.isNotEmpty ? v : null;
  static bool _bool(Object? v) => v == true;
  static DateTime? _date(Object? v) =>
      v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toUtc() : null;

  /// `YYYY-MM-DD` as a local calendar date (no time zone shift).
  static DateTime? _calendarDate(Object? v) {
    if (v is! String || v.length < 10) return null;
    final p = DateTime.tryParse(v.substring(0, 10));
    return p == null ? null : DateTime(p.year, p.month, p.day);
  }

  static List<T> _list<T>(Object? raw, T? Function(Object?) map) => [
        if (raw is List)
          for (final r in raw)
            if (map(r) case final T v) v,
      ];

  static GeoPoint? _point(Object? v) {
    if (v is List && v.length >= 2) {
      final lat = _double(v[0]);
      final lng = _double(v[1]);
      if (lat != null && lng != null) return (lat: lat, lng: lng);
    }
    if (v is Map) {
      final lat = _double(v['lat']);
      final lng = _double(v['lng']);
      if (lat != null && lng != null) return (lat: lat, lng: lng);
    }
    return null;
  }

  static TrackingStatus mapStatus(Map<String, dynamic> m) => TrackingStatus(
        trackingEnabled: _bool(m['tracking_enabled']),
        openSession: mapSession(m['open_session']),
        openVisit: mapVisit(m['open_visit']),
        today: _str(m['today']),
        window: mapWindow(m['window']),
        config: mapConfig(m['config']),
      );

  static TrackingWindow? mapWindow(Object? raw) {
    if (raw is! Map) return null;
    return TrackingWindow(
      source: _strOrNull(raw['source']),
      isOpen: raw['is_open'] != false,
      timezone: _str(raw['timezone']),
      opensAt: _date(raw['opens_at']),
      closesAt: _date(raw['closes_at']),
    );
  }

  static TrackingConfig mapConfig(Object? raw) {
    if (raw is! Map) return const TrackingConfig();
    const d = TrackingConfig();
    int pick(String key, int fallback) {
      final v = _int(raw[key], fallback);
      return v > 0 ? v : fallback;
    }

    return TrackingConfig(
      sampleIntervalSeconds:
          pick('sample_interval_seconds', d.sampleIntervalSeconds),
      uploadIntervalSeconds:
          pick('upload_interval_seconds', d.uploadIntervalSeconds),
      maxPointsPerBatch: pick('max_points_per_batch', d.maxPointsPerBatch),
      stopRadiusM: pick('stop_radius_m', d.stopRadiusM),
      stopMinMinutes: pick('stop_min_minutes', d.stopMinMinutes),
      gapMinutes: pick('gap_minutes', d.gapMinutes),
      needsAttentionMinutes:
          pick('needs_attention_minutes', d.needsAttentionMinutes),
      leadVisitRadiusM: pick('lead_visit_radius_m', d.leadVisitRadiusM),
    );
  }

  static TrackingSession? mapSession(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['session_id']);
    final at = _date(raw['checked_in_at']);
    if (id.isEmpty || at == null) return null;
    return TrackingSession(
      sessionId: id,
      localDate: _str(raw['local_date']),
      checkedInAt: at,
      checkInPlace: _str(raw['check_in_place']),
      checkedOutAt: _date(raw['checked_out_at']),
      endReason: _str(raw['end_reason']),
      lastPointAt: _date(raw['last_point_at']),
    );
  }

  static Visit? mapVisit(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['visit_id']);
    final at = _date(raw['checked_in_at']);
    if (id.isEmpty || at == null) return null;
    return Visit(
      visitId: id,
      targetType: _str(raw['target_type']).isEmpty
          ? (raw['lead_id'] != null ? 'lead' : 'site')
          : _str(raw['target_type']),
      siteId: _strOrNull(raw['site_id']),
      leadId: _strOrNull(raw['lead_id']),
      targetName: _str(raw['target_name']),
      targetLat: _double(raw['target_lat']),
      targetLng: _double(raw['target_lng']),
      radiusM: _int(raw['radius_m']),
      localDate: _str(raw['local_date']),
      checkedInAt: at,
      checkedOutAt: _date(raw['checked_out_at']),
      durationSeconds: _int(raw['duration_seconds']),
      distanceM: _int(raw['distance_m']),
      checkInAccuracyM: _double(raw['check_in_accuracy_m']),
      isMock: _bool(raw['is_mock']),
      endReason: _str(raw['end_reason']),
    );
  }

  static TrackingContext mapContext(Map<String, dynamic> m) {
    final s = _map(m['settings']);
    final viewer = _map(m['viewer']);
    final days = s['working_days'];
    return TrackingContext(
      today: _str(m['today']),
      timezone: _str(m['timezone']),
      restricted: _bool(s['restricted']),
      workingDays: days is List
          ? [
              for (final d in days)
                if (_intOrNull(d) case final int i) i
            ]
          : const [1, 2, 3, 4, 5, 6],
      startMinutes: _intOrNull(s['start_minutes']),
      endMinutes: _intOrNull(s['end_minutes']),
      lateAfterMinutes: _int(s['late_after_minutes']),
      autoCheckoutAfterMinutes: _int(s['auto_checkout_after_minutes'], 120),
      isTracked: _bool(viewer['is_tracked']),
      canViewTeam: _bool(viewer['can_view_team']),
      canExport: _bool(viewer['can_export']),
      canManageSites: _bool(viewer['can_manage_sites']),
      userId: _str(viewer['user_id']),
      firstDay: _str(m['first_day']),
      teams: _list(m['teams'], mapTeamRef),
    );
  }

  static TeamRef? mapTeamRef(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['team_id']);
    final name = _str(raw['name']);
    if (id.isEmpty && name.isEmpty) return null;
    return TeamRef(id: id, name: name);
  }

  /// A `user` block; [teams] overrides `user.teams` (roster rows carry them
  /// beside the user).
  static TeamMember? mapTeamMember(Object? raw, {Object? teams}) {
    if (raw is! Map) return null;
    final id = _str(raw['user_id']);
    if (id.isEmpty) return null;
    final manager = raw['manager'];
    final name = _str(raw['name']);
    return TeamMember(
      id: id,
      name: name.isEmpty ? _str(raw['email']) : name,
      email: _str(raw['email']),
      phone: _str(raw['phone']),
      designation: _str(raw['designation']),
      teams: _list(teams ?? raw['teams'], mapTeamRef),
      reportsTo: manager is Map ? _str(manager['name']) : '',
    );
  }

  static CurrentVisit? mapCurrentVisit(Object? raw) {
    if (raw is! Map || _str(raw['target_name']).isEmpty) return null;
    return CurrentVisit(
      targetType: _str(raw['target_type']),
      targetName: _str(raw['target_name']),
      since: _date(raw['since']),
    );
  }

  static RosterRow? mapRosterRow(Object? raw) {
    if (raw is! Map) return null;
    final member = mapTeamMember(raw['user'], teams: raw['teams']);
    if (member == null) return null;
    final sharing = _map(raw['location_sharing']);
    return RosterRow(
      member: member,
      status: _str(raw['status']),
      locationSharing: LocationSharing.parse(sharing['state']),
      locationSharingSince: _date(sharing['since']),
      dayStatus: DayStatus.parse(raw['day_status']),
      firstCheckInAt: _date(raw['first_check_in_at']),
      isLate: _bool(raw['is_late']),
      lastCheckOutAt: _date(raw['last_check_out_at']),
      hoursSeconds: _int(raw['hours_seconds']),
      sessionsCount: _int(raw['sessions_count']),
      lastSeen: mapLastSeen(raw['last_seen']),
      flags: _list(raw['flag_events'], mapFlag),
      openSessionId: _strOrNull(raw['open_session_id']),
      lastEndReason: _str(raw['last_end_reason']),
      visitsCount: _int(raw['visits_count']),
      currentVisit: mapCurrentVisit(raw['current_visit']),
      trackingSince: _calendarDate(raw['tracking_since']),
    );
  }

  static Roster mapRoster(Map<String, dynamic> m) => Roster(
        date: _str(m['date']),
        rows: _list(m['rows'], mapRosterRow),
        truncated: _bool(m['truncated']),
        generatedAt: _date(m['generated_at']),
      );

  static TeamVisit? mapTeamVisit(Object? raw) {
    if (raw is! Map) return null;
    final visit = mapVisit(raw);
    final user = _map(raw['user']);
    if (visit == null) return null;
    final name = _str(user['name']);
    return TeamVisit(
      visit: visit,
      memberId: _str(user['user_id']),
      memberName: name.isEmpty ? _str(user['email']) : name,
    );
  }

  static TeamVisitPage mapTeamVisitPage(Map<String, dynamic> m) =>
      TeamVisitPage(
        count: _int(m['count']),
        hasMore: m['next'] != null,
        visits: _list(m['results'], mapTeamVisit),
      );

  static DayFlag? mapFlag(Object? raw) {
    if (raw is! Map || _str(raw['kind']).isEmpty) return null;
    return DayFlag(
      kind: _str(raw['kind']),
      at: _date(raw['at']),
      accuracyM: _double(raw['accuracy_m']),
    );
  }

  static LastSeen? mapLastSeen(Object? raw) {
    if (raw is! Map) return null;
    final lat = _double(raw['lat']);
    final lng = _double(raw['lng']);
    if (lat == null || lng == null) return null;
    return LastSeen(
      at: _date(raw['at']),
      lat: lat,
      lng: lng,
      accuracyM: _double(raw['accuracy_m']),
      place: _str(raw['place']),
    );
  }

  static TimelineEntry? mapTimelineEntry(Object? raw) {
    if (raw is! Map || _str(raw['type']).isEmpty) return null;
    final type = _str(raw['type']);
    return TimelineEntry(
      type: type,
      sessionId: _strOrNull(raw['session_id']),
      at: _date(raw['at']),
      startedAt: _date(raw['started_at']) ??
          (type == 'visit' ? _date(raw['checked_in_at']) : null),
      endedAt: _date(raw['ended_at']) ??
          (type == 'visit' ? _date(raw['checked_out_at']) : null),
      durationSeconds: _int(raw['duration_seconds']),
      lat: _double(raw['lat']),
      lng: _double(raw['lng']),
      accuracyM: _double(raw['accuracy_m']),
      place: _str(raw['place']),
      number: _intOrNull(raw['number']),
      distanceM: _intOrNull(raw['distance_m']),
      isOngoing: _bool(raw['is_ongoing']),
      reason: _str(raw['reason']),
      endReason: _str(raw['end_reason']),
      visit: type == 'visit' ? mapVisit(raw) : null,
    );
  }

  static DayDetail mapDay(Map<String, dynamic> m) {
    final summary = _map(m['summary']);
    final stats = _map(m['stats']);
    final sharing = _map(summary['location_sharing']);
    final route = m['route'];
    final gaps = m['gaps'];
    return DayDetail(
      date: _str(m['date']),
      member: mapTeamMember(m['user']),
      dayStatus: DayStatus.parse(m['day_status']),
      isLive: _bool(m['is_live']),
      liveStatus: _str(summary['status']),
      locationSharing: LocationSharing.parse(sharing['state']),
      locationSharingSince: _date(sharing['since']),
      lastSeen: mapLastSeen(summary['last_seen']),
      flags: _list(summary['flag_events'], mapFlag),
      openSessionId: _strOrNull(summary['open_session_id']),
      hoursSeconds: _int(stats['hours_seconds']),
      sessionsCount: _int(stats['sessions_count']),
      stopsCount: _int(stats['stops_count']),
      visitsCount: _int(stats['visits_count']),
      firstCheckInAt: _date(stats['first_check_in_at']),
      lastCheckOutAt: _date(stats['last_check_out_at']),
      isLate: _bool(stats['is_late']),
      timeWithoutLocationSeconds: _int(stats['time_without_location_seconds']),
      timeline: _list(m['timeline'], mapTimelineEntry),
      visits: _list(m['visits'], mapVisit),
      route: [
        if (route is List)
          for (final run in route)
            if (run is List)
              [
                for (final p in run)
                  if (_point(p) case final GeoPoint g) g,
              ],
      ].where((r) => r.isNotEmpty).toList(),
      gaps: [
        if (gaps is List)
          for (final g in gaps)
            if (g is Map)
              if ((_point(g['from']), _point(g['to']))
                  case (final GeoPoint f, final GeoPoint t))
                (from: f, to: t),
      ],
      generatedAt: _date(m['generated_at']),
    );
  }

  static MonthDay? mapMonthDay(Object? raw) {
    if (raw is! Map) return null;
    final date = _calendarDate(raw['date']);
    if (date == null) return null;
    return MonthDay(
      date: date,
      dayStatus: DayStatus.parse(raw['day_status']),
      isToday: _bool(raw['is_today']),
      open: _bool(raw['open']),
      hoursSeconds: _int(raw['hours_seconds']),
      sessionsCount: _int(raw['sessions_count']),
      firstCheckInAt: _date(raw['first_check_in_at']),
      lastCheckOutAt: _date(raw['last_check_out_at']),
      isLate: _bool(raw['is_late']),
      flags: _list(raw['flag_events'], mapFlag),
    );
  }

  static MonthAttendance mapMonth(Map<String, dynamic> m) => MonthAttendance(
        month: _str(m['month']),
        trackingSince: _calendarDate(m['tracking_since']),
        days: _list(m['days'], mapMonthDay),
      );

  static NearbyLead? mapNearbyLead(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['lead_id']);
    final lat = _double(raw['lat']);
    final lng = _double(raw['lng']);
    if (id.isEmpty || lat == null || lng == null) return null;
    final status = _map(raw['status']);
    return NearbyLead(
      leadId: id,
      name: _str(raw['name']),
      organizationName: _str(raw['organization_name']),
      mobileNo: _str(raw['mobile_no']),
      mobileCountryCode: _str(raw['mobile_country_code']),
      address: _str(raw['address']),
      statusName: _str(status['name']),
      statusColor: _str(status['color']),
      isConverted: _bool(raw['is_converted']),
      lat: lat,
      lng: lng,
      distanceM: _int(raw['distance_m']),
      lastVisitedAt: _date(raw['last_visited_at']),
      visitedToday: _bool(raw['visited_today']),
    );
  }

  /// A nearby site (`lat`/`lng`) or a `sites/` row (`latitude`/`longitude`).
  static FieldSite? mapSite(Object? raw) {
    if (raw is! Map) return null;
    final id = _str(raw['site_id']);
    final lat = _double(raw['lat'] ?? raw['latitude']);
    final lng = _double(raw['lng'] ?? raw['longitude']);
    if (id.isEmpty || lat == null || lng == null) return null;
    return FieldSite(
      siteId: id,
      name: _str(raw['name']),
      address: _str(raw['address']),
      lat: lat,
      lng: lng,
      radiusM: _int(raw['radius_m'], 150),
      isActive: raw['is_active'] != false,
      distanceM: _intOrNull(raw['distance_m']),
      lastVisitedAt: _date(raw['last_visited_at']),
      visitedToday: _bool(raw['visited_today']),
    );
  }

  static NearbyPlaces mapNearby(Map<String, dynamic> m) => NearbyPlaces(
        origin: _point(m['origin']),
        radiusM: _int(m['radius_m'], 5000),
        leads: _list(m['leads'], mapNearbyLead),
        sites: _list(m['sites'], mapSite),
      );
}
