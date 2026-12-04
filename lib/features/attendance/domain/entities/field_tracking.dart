import 'package:equatable/equatable.dart';

/// Field Pulse (`/api/v1/field-tracking/`): a tracked field member checks in
/// for the day, the phone uploads GPS points while checked in, and the member
/// can check in at a *place* — an admin-created field site or a lead that has
/// its own location pin.
///
/// Times from the server are UTC instants; they are kept as [DateTime]s in UTC
/// and turned into local clock times only when shown.

/// The working-hours window the server enforces on check-in.
class TrackingWindow extends Equatable {
  const TrackingWindow({
    this.source,
    this.isOpen = true,
    this.timezone = '',
    this.opensAt,
    this.closesAt,
  });

  /// `work_timing` | `business_hours` | null (no restriction).
  final String? source;

  /// Advisory only: an exempt role may check in while this is false.
  final bool isOpen;
  final String timezone;
  final DateTime? opensAt;

  /// Grace included. The server auto checks out 2 h after this.
  final DateTime? closesAt;

  bool get restricted => source != null;

  @override
  List<Object?> get props => [source, isOpen, timezone, opensAt, closesAt];
}

/// Server constants handed to the phone. Defaults match the backend.
class TrackingConfig extends Equatable {
  const TrackingConfig({
    this.sampleIntervalSeconds = 30,
    this.uploadIntervalSeconds = 60,
    this.maxPointsPerBatch = 500,
    this.stopRadiusM = 150,
    this.stopMinMinutes = 15,
    this.gapMinutes = 10,
    this.needsAttentionMinutes = 15,
    this.leadVisitRadiusM = 200,
  });

  final int sampleIntervalSeconds;
  final int uploadIntervalSeconds;
  final int maxPointsPerBatch;
  final int stopRadiusM;
  final int stopMinMinutes;
  final int gapMinutes;
  final int needsAttentionMinutes;
  final int leadVisitRadiusM;

  @override
  List<Object?> get props => [
        sampleIntervalSeconds,
        uploadIntervalSeconds,
        maxPointsPerBatch,
        stopRadiusM,
        stopMinMinutes,
        gapMinutes,
        needsAttentionMinutes,
        leadVisitRadiusM,
      ];
}

/// One check-in › check-out span.
class TrackingSession extends Equatable {
  const TrackingSession({
    required this.sessionId,
    required this.localDate,
    required this.checkedInAt,
    this.checkInPlace = '',
    this.checkedOutAt,
    this.endReason = '',
    this.lastPointAt,
  });

  final String sessionId;

  /// `YYYY-MM-DD` in the org's time zone.
  final String localDate;
  final DateTime checkedInAt;

  /// "Near Palayam, Kozhikode" — filled in by the server a little after
  /// check-in, so it may be empty at first.
  final String checkInPlace;
  final DateTime? checkedOutAt;

  /// `manual` | `auto_business_hours` | `admin` | '' while open.
  final String endReason;
  final DateTime? lastPointAt;

  bool get isOpen => checkedOutAt == null;

  Duration length(DateTime now) =>
      (checkedOutAt ?? now).difference(checkedInAt);

  @override
  List<Object?> get props => [
        sessionId,
        localDate,
        checkedInAt,
        checkInPlace,
        checkedOutAt,
        endReason,
        lastPointAt,
      ];
}

/// A check-in at a field site or at a lead.
class Visit extends Equatable {
  const Visit({
    required this.visitId,
    required this.targetType,
    this.siteId,
    this.leadId,
    this.targetName = '',
    this.targetLat,
    this.targetLng,
    this.radiusM = 0,
    this.localDate = '',
    required this.checkedInAt,
    this.checkedOutAt,
    this.durationSeconds = 0,
    this.distanceM = 0,
    this.checkInAccuracyM,
    this.isMock = false,
    this.endReason = '',
  });

  final String visitId;

  /// `site` | `lead`.
  final String targetType;
  final String? siteId;
  final String? leadId;
  final String targetName;
  final double? targetLat;
  final double? targetLng;
  final int radiusM;
  final String localDate;
  final DateTime checkedInAt;
  final DateTime? checkedOutAt;
  final int durationSeconds;

  /// How far from the pin the member was at check-in.
  final int distanceM;
  final double? checkInAccuracyM;
  final bool isMock;

  /// `manual` | `next_visit` | `session_closed` | '' while open.
  final String endReason;

  bool get isOpen => checkedOutAt == null;
  bool get isLead => targetType == 'lead';

  @override
  List<Object?> get props => [
        visitId,
        targetType,
        siteId,
        leadId,
        targetName,
        targetLat,
        targetLng,
        radiusM,
        localDate,
        checkedInAt,
        checkedOutAt,
        durationSeconds,
        distanceM,
        checkInAccuracyM,
        isMock,
        endReason,
      ];
}

/// `GET me/status/` — what the phone needs to know right now.
class TrackingStatus extends Equatable {
  const TrackingStatus({
    this.trackingEnabled = false,
    this.openSession,
    this.openVisit,
    this.today = '',
    this.window,
    this.config = const TrackingConfig(),
  });

  /// False: the user's role is not tracked — hide check-in entirely.
  final bool trackingEnabled;
  final TrackingSession? openSession;
  final Visit? openVisit;
  final String today;
  final TrackingWindow? window;
  final TrackingConfig config;

  bool get checkedIn => openSession != null;

  TrackingStatus copyWith({
    TrackingSession? openSession,
    bool clearSession = false,
    Visit? openVisit,
    bool clearVisit = false,
  }) =>
      TrackingStatus(
        trackingEnabled: trackingEnabled,
        openSession: clearSession ? null : (openSession ?? this.openSession),
        openVisit: clearVisit ? null : (openVisit ?? this.openVisit),
        today: today,
        window: window,
        config: config,
      );

  @override
  List<Object?> get props =>
      [trackingEnabled, openSession, openVisit, today, window, config];
}

/// `GET context/` — the org's working hours, flattened.
class TrackingContext extends Equatable {
  const TrackingContext({
    this.today = '',
    this.timezone = '',
    this.restricted = false,
    this.workingDays = const [1, 2, 3, 4, 5, 6],
    this.startMinutes,
    this.endMinutes,
    this.lateAfterMinutes = 0,
    this.autoCheckoutAfterMinutes = 120,
    this.isTracked = false,
    this.canViewTeam = false,
    this.canExport = false,
    this.canManageSites = false,
    this.userId = '',
    this.firstDay = '',
    this.teams = const [],
  });

  final String today;
  final String timezone;
  final bool restricted;

  /// Sunday = 0.
  final List<int> workingDays;

  /// Minutes after the org's midnight.
  final int? startMinutes;
  final int? endMinutes;
  final int lateAfterMinutes;
  final int autoCheckoutAfterMinutes;
  final bool isTracked;

  /// Sees someone besides themselves: the team view (webapp
  /// `viewer.can_view_team`). False → only the user's own pages.
  final bool canViewTeam;
  final bool canExport;
  final bool canManageSites;
  final String userId;

  /// `YYYY-MM-DD` of the org's first-ever check-in (the team view's earliest
  /// day).
  final String firstDay;

  /// Teams with a visible tracked member, for the team filter.
  final List<TeamRef> teams;

  @override
  List<Object?> get props => [
        today,
        timezone,
        restricted,
        workingDays,
        startMinutes,
        endMinutes,
        lateAfterMinutes,
        autoCheckoutAfterMinutes,
        isTracked,
        canViewTeam,
        canExport,
        canManageSites,
        userId,
        firstDay,
        teams,
      ];
}

/// A team, as the team filter lists it.
class TeamRef extends Equatable {
  const TeamRef({required this.id, required this.name});
  final String id;
  final String name;

  @override
  List<Object?> get props => [id, name];
}

/// A tracked member as a viewer sees them (roster rows, member day header).
class TeamMember extends Equatable {
  const TeamMember({
    required this.id,
    required this.name,
    this.email = '',
    this.phone = '',
    this.designation = '',
    this.teams = const [],
    this.reportsTo = '',
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String designation;
  final List<TeamRef> teams;

  /// The manager's name, on the member day only.
  final String reportsTo;

  String get teamText => teams.map((t) => t.name).join(', ');

  @override
  List<Object?> get props =>
      [id, name, email, phone, designation, teams, reportsTo];
}

/// The visit a member is at right now (roster `current_visit`).
class CurrentVisit extends Equatable {
  const CurrentVisit(
      {required this.targetType, required this.targetName, this.since});

  /// `site` | `lead`.
  final String targetType;
  final String targetName;
  final DateTime? since;

  @override
  List<Object?> get props => [targetType, targetName, since];
}

/// One member's day on the team view (`GET members/roster/` row).
class RosterRow extends Equatable {
  const RosterRow({
    required this.member,
    this.status = '',
    this.locationSharing = LocationSharing.unknown,
    this.locationSharingSince,
    this.dayStatus = DayStatus.noCheckIn,
    this.firstCheckInAt,
    this.isLate = false,
    this.lastCheckOutAt,
    this.hoursSeconds = 0,
    this.sessionsCount = 0,
    this.lastSeen,
    this.flags = const [],
    this.openSessionId,
    this.lastEndReason = '',
    this.visitsCount = 0,
    this.currentVisit,
    this.trackingSince,
  });

  final TeamMember member;

  /// `checked_in` | `needs_attention` | `not_checked_in` | `checked_out`.
  final String status;
  final LocationSharing locationSharing;
  final DateTime? locationSharingSince;
  final DayStatus dayStatus;
  final DateTime? firstCheckInAt;
  final bool isLate;
  final DateTime? lastCheckOutAt;
  final int hoursSeconds;
  final int sessionsCount;
  final LastSeen? lastSeen;
  final List<DayFlag> flags;
  final String? openSessionId;

  /// How the day's last closed session ended (`manual`,
  /// `auto_business_hours`, `admin`).
  final String lastEndReason;
  final int visitsCount;
  final CurrentVisit? currentVisit;
  final DateTime? trackingSince;

  @override
  List<Object?> get props => [
        member,
        status,
        locationSharing,
        locationSharingSince,
        dayStatus,
        firstCheckInAt,
        isLate,
        lastCheckOutAt,
        hoursSeconds,
        sessionsCount,
        lastSeen,
        flags,
        openSessionId,
        lastEndReason,
        visitsCount,
        currentVisit,
        trackingSince,
      ];
}

/// `GET members/roster/?date=` — every visible tracked member for a day.
class Roster extends Equatable {
  const Roster(
      {required this.date,
      this.rows = const [],
      this.truncated = false,
      this.generatedAt});

  final String date;
  final List<RosterRow> rows;

  /// Capped at 2000 rows by the server.
  final bool truncated;
  final DateTime? generatedAt;

  @override
  List<Object?> get props => [date, rows, truncated, generatedAt];
}

/// One row of the team visits log (`GET members/visits/`).
class TeamVisit extends Equatable {
  const TeamVisit(
      {required this.visit, required this.memberId, this.memberName = ''});
  final Visit visit;
  final String memberId;
  final String memberName;

  @override
  List<Object?> get props => [visit, memberId, memberName];
}

/// A page of the team visits log.
class TeamVisitPage extends Equatable {
  const TeamVisitPage(
      {this.count = 0, this.hasMore = false, this.visits = const []});
  final int count;
  final bool hasMore;

  /// Newest first.
  final List<TeamVisit> visits;

  @override
  List<Object?> get props => [count, hasMore, visits];
}

/// How a day ended up (server `day_status`).
enum DayStatus {
  present,
  incomplete,

  /// A working day with no check-in.
  noCheckIn,

  /// A non-working day with no check-in.
  nonWorking,

  /// Today, no check-in yet.
  notYet,

  /// Before the member's first-ever check-in.
  beforeTracking,
  future;

  static DayStatus parse(Object? raw) => switch (raw) {
        'present' => present,
        'incomplete' => incomplete,
        'none' => noCheckIn,
        'off' => nonWorking,
        'notyet' => notYet,
        'pre' => beforeTracking,
        'future' => future,
        _ => noCheckIn,
      };
}

/// `location_sharing.state`.
enum LocationSharing {
  on,
  off,
  denied,
  noRecent,
  unknown;

  static LocationSharing parse(Object? raw) => switch (raw) {
        'on' => on,
        'off' => off,
        'denied' => denied,
        'no_recent' => noRecent,
        _ => unknown,
      };
}

/// A flag the server raised on the day: low accuracy, simulated location,
/// auto check-out, checked out by an admin.
class DayFlag extends Equatable {
  const DayFlag({required this.kind, this.at, this.accuracyM});

  /// `lowacc` | `sim` | `auto` | `admin`.
  final String kind;
  final DateTime? at;
  final double? accuracyM;

  @override
  List<Object?> get props => [kind, at, accuracyM];
}

/// Where the phone was last seen.
class LastSeen extends Equatable {
  const LastSeen(
      {this.at,
      required this.lat,
      required this.lng,
      this.accuracyM,
      this.place = ''});

  final DateTime? at;
  final double lat;
  final double lng;
  final double? accuracyM;
  final String place;

  @override
  List<Object?> get props => [at, lat, lng, accuracyM, place];
}

/// One row of a day's timeline. Fields that do not apply to [type] are null.
class TimelineEntry extends Equatable {
  const TimelineEntry({
    required this.type,
    this.sessionId,
    this.at,
    this.startedAt,
    this.endedAt,
    this.durationSeconds = 0,
    this.lat,
    this.lng,
    this.accuracyM,
    this.place = '',
    this.number,
    this.distanceM,
    this.isOngoing = false,
    this.reason = '',
    this.endReason = '',
    this.visit,
  });

  /// `check_in` | `check_out` | `stop` | `move` | `gap` | `paused` | `break`
  /// | `visit`.
  final String type;
  final String? sessionId;

  /// Check-in / check-out instant.
  final DateTime? at;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final int durationSeconds;
  final double? lat;
  final double? lng;
  final double? accuracyM;
  final String place;

  /// Stop number.
  final int? number;
  final int? distanceM;
  final bool isOngoing;
  final String reason;
  final String endReason;

  /// Set when [type] is `visit`.
  final Visit? visit;

  /// The instant the row sorts on.
  DateTime? get time => at ?? startedAt;

  @override
  List<Object?> get props => [
        type,
        sessionId,
        at,
        startedAt,
        endedAt,
        durationSeconds,
        lat,
        lng,
        accuracyM,
        place,
        number,
        distanceM,
        isOngoing,
        reason,
        endReason,
        visit,
      ];
}

/// A point on the map, `(lat, lng)`.
typedef GeoPoint = ({double lat, double lng});

/// A dashed "no location" connector between two route runs.
typedef RouteGap = ({GeoPoint from, GeoPoint to});

/// `GET me/day/` — a whole day.
class DayDetail extends Equatable {
  const DayDetail({
    required this.date,
    this.dayStatus = DayStatus.noCheckIn,
    this.isLive = false,
    this.liveStatus = '',
    this.locationSharing = LocationSharing.unknown,
    this.locationSharingSince,
    this.lastSeen,
    this.flags = const [],
    this.openSessionId,
    this.hoursSeconds = 0,
    this.sessionsCount = 0,
    this.stopsCount = 0,
    this.visitsCount = 0,
    this.firstCheckInAt,
    this.lastCheckOutAt,
    this.isLate = false,
    this.timeWithoutLocationSeconds = 0,
    this.timeline = const [],
    this.visits = const [],
    this.route = const [],
    this.gaps = const [],
    this.generatedAt,
    this.member,
  });

  /// `YYYY-MM-DD`.
  final String date;

  /// Whose day it is (`members/{id}/day/` only; null on `me/day/`).
  final TeamMember? member;
  final DayStatus dayStatus;
  final bool isLive;

  /// `checked_in` | `needs_attention` | `not_checked_in` | `checked_out`.
  final String liveStatus;
  final LocationSharing locationSharing;
  final DateTime? locationSharingSince;
  final LastSeen? lastSeen;
  final List<DayFlag> flags;
  final String? openSessionId;
  final int hoursSeconds;
  final int sessionsCount;
  final int stopsCount;
  final int visitsCount;
  final DateTime? firstCheckInAt;
  final DateTime? lastCheckOutAt;
  final bool isLate;
  final int timeWithoutLocationSeconds;
  final List<TimelineEntry> timeline;
  final List<Visit> visits;

  /// Solid polylines, one per run. Never join them.
  final List<List<GeoPoint>> route;
  final List<RouteGap> gaps;

  /// When the server computed this day — the open session's hours count up
  /// to here.
  final DateTime? generatedAt;

  bool get autoCheckedOut => flags.any((f) => f.kind == 'auto');

  @override
  List<Object?> get props => [
        date,
        dayStatus,
        isLive,
        liveStatus,
        locationSharing,
        locationSharingSince,
        lastSeen,
        flags,
        openSessionId,
        hoursSeconds,
        sessionsCount,
        stopsCount,
        visitsCount,
        firstCheckInAt,
        lastCheckOutAt,
        isLate,
        timeWithoutLocationSeconds,
        timeline,
        visits,
        route,
        gaps,
        generatedAt,
        member,
      ];
}

/// One row of `GET me/month/`.
class MonthDay extends Equatable {
  const MonthDay({
    required this.date,
    this.dayStatus = DayStatus.noCheckIn,
    this.isToday = false,
    this.open = false,
    this.hoursSeconds = 0,
    this.sessionsCount = 0,
    this.firstCheckInAt,
    this.lastCheckOutAt,
    this.isLate = false,
    this.flags = const [],
  });

  /// Local calendar date (no time).
  final DateTime date;
  final DayStatus dayStatus;
  final bool isToday;

  /// A session is still open.
  final bool open;
  final int hoursSeconds;
  final int sessionsCount;
  final DateTime? firstCheckInAt;
  final DateTime? lastCheckOutAt;
  final bool isLate;
  final List<DayFlag> flags;

  @override
  List<Object?> get props => [
        date,
        dayStatus,
        isToday,
        open,
        hoursSeconds,
        sessionsCount,
        firstCheckInAt,
        lastCheckOutAt,
        isLate,
        flags,
      ];
}

class MonthAttendance extends Equatable {
  const MonthAttendance(
      {required this.month, this.trackingSince, this.days = const []});

  /// `YYYY-MM`.
  final String month;
  final DateTime? trackingSince;

  /// Newest first.
  final List<MonthDay> days;

  int get daysPresent => days
      .where((d) =>
          d.dayStatus == DayStatus.present ||
          d.dayStatus == DayStatus.incomplete)
      .length;

  int get incomplete =>
      days.where((d) => d.dayStatus == DayStatus.incomplete).length;

  /// Average over days with any time logged.
  Duration get averageHours {
    final worked = days.where((d) => d.hoursSeconds > 0).toList();
    if (worked.isEmpty) return Duration.zero;
    final total = worked.fold<int>(0, (t, d) => t + d.hoursSeconds);
    return Duration(seconds: total ~/ worked.length);
  }

  @override
  List<Object?> get props => [month, trackingSince, days];
}

/// A pinned lead near the member (`GET me/nearby/`).
class NearbyLead extends Equatable {
  const NearbyLead({
    required this.leadId,
    required this.name,
    this.organizationName = '',
    this.mobileNo = '',
    this.mobileCountryCode = '',
    this.address = '',
    this.statusName = '',
    this.statusColor = '',
    this.isConverted = false,
    required this.lat,
    required this.lng,
    this.distanceM = 0,
    this.lastVisitedAt,
    this.visitedToday = false,
  });

  final String leadId;
  final String name;
  final String organizationName;
  final String mobileNo;
  final String mobileCountryCode;
  final String address;
  final String statusName;
  final String statusColor;
  final bool isConverted;
  final double lat;
  final double lng;
  final int distanceM;
  final DateTime? lastVisitedAt;
  final bool visitedToday;

  @override
  List<Object?> get props => [
        leadId,
        name,
        organizationName,
        mobileNo,
        mobileCountryCode,
        address,
        statusName,
        statusColor,
        isConverted,
        lat,
        lng,
        distanceM,
        lastVisitedAt,
        visitedToday,
      ];
}

/// A field site near the member (`GET me/nearby/`), or one row of `sites/`.
class FieldSite extends Equatable {
  const FieldSite({
    required this.siteId,
    required this.name,
    this.address = '',
    required this.lat,
    required this.lng,
    this.radiusM = 150,
    this.isActive = true,
    this.distanceM,
    this.lastVisitedAt,
    this.visitedToday = false,
  });

  final String siteId;
  final String name;
  final String address;
  final double lat;
  final double lng;
  final int radiusM;
  final bool isActive;

  /// Only set on a nearby result.
  final int? distanceM;
  final DateTime? lastVisitedAt;
  final bool visitedToday;

  @override
  List<Object?> get props => [
        siteId,
        name,
        address,
        lat,
        lng,
        radiusM,
        isActive,
        distanceM,
        lastVisitedAt,
        visitedToday,
      ];
}

class NearbyPlaces extends Equatable {
  const NearbyPlaces(
      {this.origin,
      this.radiusM = 5000,
      this.leads = const [],
      this.sites = const []});

  final GeoPoint? origin;
  final int radiusM;

  /// Nearest first.
  final List<NearbyLead> leads;

  /// Nearest first.
  final List<FieldSite> sites;

  bool get isEmpty => leads.isEmpty && sites.isEmpty;

  @override
  List<Object?> get props => [origin, radiusM, leads, sites];
}

/// A GPS fix taken on the phone.
class LocationFix extends Equatable {
  const LocationFix({
    required this.lat,
    required this.lng,
    this.accuracyM,
    this.speed,
    this.isMock = false,
    required this.recordedAt,
  });

  final double lat;
  final double lng;
  final double? accuracyM;

  /// m/s.
  final double? speed;
  final bool isMock;
  final DateTime recordedAt;

  @override
  List<Object?> get props => [lat, lng, accuracyM, speed, isMock, recordedAt];
}

/// One queued GPS point waiting to upload.
class TrackPoint extends Equatable {
  const TrackPoint({
    required this.clientPointId,
    required this.sessionId,
    required this.fix,
    this.battery,
  });

  /// Made once on the phone so a re-sent batch is a no-op on the server.
  final String clientPointId;
  final String sessionId;
  final LocationFix fix;
  final int? battery;

  Map<String, dynamic> toJson() => {
        'client_point_id': clientPointId,
        'recorded_at': fix.recordedAt.toUtc().toIso8601String(),
        'lat': fix.lat,
        'lng': fix.lng,
        if (fix.accuracyM != null) 'accuracy_m': fix.accuracyM,
        if (fix.speed != null && fix.speed! >= 0) 'speed': fix.speed,
        if (battery != null) 'battery': battery,
        'is_mock': fix.isMock,
      };

  /// The queue's own storage format (adds [sessionId]).
  Map<String, dynamic> toStorage() => {...toJson(), 'session_id': sessionId};

  static TrackPoint? fromStorage(Map<String, dynamic> m) {
    final id = m['client_point_id'];
    final session = m['session_id'];
    final at = m['recorded_at'] is String
        ? DateTime.tryParse(m['recorded_at'] as String)
        : null;
    final lat = m['lat'];
    final lng = m['lng'];
    if (id is! String || session is! String || at == null) return null;
    if (lat is! num || lng is! num) return null;
    return TrackPoint(
      clientPointId: id,
      sessionId: session,
      battery: m['battery'] is num ? (m['battery'] as num).toInt() : null,
      fix: LocationFix(
        lat: lat.toDouble(),
        lng: lng.toDouble(),
        accuracyM: (m['accuracy_m'] as num?)?.toDouble(),
        speed: (m['speed'] as num?)?.toDouble(),
        isMock: m['is_mock'] == true,
        recordedAt: at,
      ),
    );
  }

  @override
  List<Object?> get props => [clientPointId, sessionId, fix, battery];
}

/// What the phone reports about its own location settings with each upload.
class DeviceLocationState extends Equatable {
  const DeviceLocationState({this.locationEnabled, this.permission});

  final bool? locationEnabled;

  /// `granted` | `denied` | `while_in_use` | `always`.
  final String? permission;

  Map<String, dynamic> toJson() => {
        'location_enabled': locationEnabled,
        'permission': permission,
      };

  @override
  List<Object?> get props => [locationEnabled, permission];
}

/// `POST me/points/` answer.
typedef PointsResult = ({int received, int accepted, int rejected});
