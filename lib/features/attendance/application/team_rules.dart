import '../domain/entities/field_tracking.dart';
import 'field_tracking_rules.dart';

/// Field Pulse team view rules — a port of the webapp's `status.ts` and
/// `teamRows.ts`, so a manager sees the same groups, counts, order and words
/// on the phone as on the web.

/// Where a member is right now (today only), from the roster row.
enum LiveState { checkedIn, paused, noRecent, checkedOut, notCheckedIn }

LiveState liveStateOf(RosterRow r) => switch (r.status) {
      'checked_in' => LiveState.checkedIn,
      'checked_out' => LiveState.checkedOut,
      'needs_attention' => r.locationSharing == LocationSharing.noRecent
          ? LiveState.noRecent
          : LiveState.paused,
      _ => LiveState.notCheckedIn,
    };

/// The chip a row belongs to: live groups today, the day status for a past
/// date.
enum TeamGroup {
  checkedIn,
  attention,
  notCheckedIn,
  checkedOut,
  present,
  incomplete,
  noCheckIn,
  nonWorking,
  other,
}

TeamGroup teamGroupOf(RosterRow r, {required bool isToday}) {
  if (isToday) {
    return switch (liveStateOf(r)) {
      LiveState.checkedIn => TeamGroup.checkedIn,
      LiveState.paused || LiveState.noRecent => TeamGroup.attention,
      LiveState.checkedOut => TeamGroup.checkedOut,
      LiveState.notCheckedIn => TeamGroup.notCheckedIn,
    };
  }
  return switch (r.dayStatus) {
    DayStatus.present => TeamGroup.present,
    DayStatus.incomplete => TeamGroup.incomplete,
    DayStatus.noCheckIn => TeamGroup.noCheckIn,
    DayStatus.nonWorking => TeamGroup.nonWorking,
    _ => TeamGroup.other,
  };
}

/// The colour family of a group's badge.
enum GroupTone { green, amber, grey, blue, red }

String groupLabel(TeamGroup g) => switch (g) {
      TeamGroup.checkedIn => 'Checked in',
      TeamGroup.attention => 'Needs attention',
      TeamGroup.notCheckedIn => 'Not checked in',
      TeamGroup.checkedOut => 'Checked out',
      TeamGroup.present => 'Present',
      TeamGroup.incomplete => 'Incomplete',
      TeamGroup.noCheckIn => 'No check-in',
      TeamGroup.nonWorking => 'Non-working day',
      TeamGroup.other => '—',
    };

GroupTone groupTone(TeamGroup g) => switch (g) {
      TeamGroup.checkedIn || TeamGroup.present => GroupTone.green,
      TeamGroup.attention || TeamGroup.incomplete => GroupTone.amber,
      TeamGroup.checkedOut => GroupTone.blue,
      TeamGroup.noCheckIn => GroupTone.red,
      _ => GroupTone.grey,
    };

/// The status chips above the list. Null = "All".
List<TeamGroup?> teamChips({required bool isToday}) => isToday
    ? const [
        null,
        TeamGroup.checkedIn,
        TeamGroup.attention,
        TeamGroup.notCheckedIn,
        TeamGroup.checkedOut,
      ]
    : const [
        null,
        TeamGroup.present,
        TeamGroup.incomplete,
        TeamGroup.noCheckIn,
      ];

/// Default order: what needs a manager's eye first.
int groupPriority(TeamGroup g) => switch (g) {
      TeamGroup.attention || TeamGroup.incomplete => 0,
      TeamGroup.notCheckedIn || TeamGroup.noCheckIn => 1,
      TeamGroup.checkedIn || TeamGroup.present => 2,
      TeamGroup.checkedOut || TeamGroup.nonWorking => 3,
      TeamGroup.other => 9,
    };

/// "Near Kaloor, Kochi" from a server place label (with or without its own
/// "Near "); '' when unknown.
String nearText(String place) {
  final p = place.trim();
  if (p.isEmpty) return '';
  return p.toLowerCase().startsWith('near ') ? p : 'Near $p';
}

/// A day flag, worded for the manager.
String flagText(DayFlag f) {
  final at = f.at == null ? '' : clockText(f.at!.toLocal());
  return switch (f.kind) {
    'lowacc' => f.accuracyM != null
        ? 'Low accuracy at check-in (±${f.accuracyM!.round()} m)'
        : 'Low location accuracy',
    'sim' => at.isEmpty
        ? 'Location may be simulated'
        : 'Location may be simulated (reported by the phone at $at)',
    'auto' => at.isEmpty ? 'Auto checked out' : 'Auto checked out at $at',
    'admin' =>
      at.isEmpty ? 'Checked out by admin' : 'Checked out by admin at $at',
    _ => f.kind,
  };
}

/// How location sharing reads on a row (today only).
enum SharingTone { on, warn, none }

/// One member's row on the team list (and pin on the team map), ready to
/// render.
class TeamRowView {
  const TeamRowView({
    required this.row,
    required this.group,
    required this.statusSub,
    required this.sharingLabel,
    required this.sharingTone,
    required this.sharingSub,
    required this.firstCheckIn,
    required this.seen,
    required this.seenSub,
    required this.hours,
    required this.placeText,
    required this.ago,
    required this.visits,
    required this.visitNow,
  });

  final RosterRow row;
  final TeamGroup group;

  /// Under the status badge: "Paused", "2:30 PM", "Late check-in"…
  final String statusSub;
  final String sharingLabel;
  final SharingTone sharingTone;
  final String sharingSub;
  final String firstCheckIn;

  /// Last seen (today) or last check-out time (past dates).
  final String seen;
  final String seenSub;
  final String hours;

  /// "Near Kaloor, Kochi" or "No location today".
  final String placeText;

  /// "38 min ago" · "Checked out 2:30 PM" (map card).
  final String ago;

  /// Visits that day, "—" when none.
  final String visits;

  /// "At Kozhikode depot since 11:05 AM" while a visit is open (today).
  final String visitNow;

  String get id => row.member.id;
  String get name => row.member.name;
  String get statusLabel => groupLabel(group);
  GroupTone get tone => groupTone(group);
  GeoPoint? get position => row.lastSeen == null
      ? null
      : (lat: row.lastSeen!.lat, lng: row.lastSeen!.lng);
}

String _minsAgo(DateTime? at, DateTime now) =>
    '${at == null ? 0 : now.difference(at).inMinutes.clamp(0, 1 << 30)} min ago';

String _clock(DateTime? t) => t == null ? '—' : clockText(t.toLocal());

TeamRowView teamRowView(RosterRow r,
    {required bool isToday, required DateTime now}) {
  final g = teamGroupOf(r, isToday: isToday);
  final live = liveStateOf(r);
  final seenAt = r.lastSeen?.at;
  final near = nearText(r.lastSeen?.place ?? '');

  var sub = '';
  if (isToday && live == LiveState.paused) {
    sub = 'Paused';
  } else if (isToday && live == LiveState.noRecent) {
    sub = 'No recent location';
  } else if (g == TeamGroup.checkedOut) {
    sub = '${r.lastEndReason == 'admin' ? 'By admin · ' : ''}'
        '${_clock(r.lastCheckOutAt)}';
  } else if (g == TeamGroup.present && r.isLate) {
    sub = 'Late check-in';
  } else if (g == TeamGroup.incomplete) {
    sub = 'Auto checked out';
  }

  var sharing = ('—', SharingTone.none, '');
  if (isToday && live == LiveState.checkedIn) {
    sharing = ('On', SharingTone.on, '');
  } else if (isToday && live == LiveState.paused) {
    sharing = (
      'Paused',
      SharingTone.warn,
      r.locationSharing == LocationSharing.denied
          ? 'Permission denied'
          : 'Location off'
    );
  } else if (isToday && live == LiveState.noRecent) {
    sharing = (
      'No recent location',
      SharingTone.warn,
      'since ${_clock(r.locationSharingSince)}'
    );
  }

  var seen = '—';
  var seenSub = '';
  if (isToday &&
      (g == TeamGroup.checkedIn || g == TeamGroup.attention) &&
      seenAt != null) {
    seen = near.isEmpty ? 'Location found' : near;
    seenSub = _minsAgo(seenAt, now);
  } else if (isToday && g == TeamGroup.checkedOut) {
    seen = near.isEmpty ? '—' : near;
    seenSub = 'Checked out';
  } else if (!isToday && r.lastCheckOutAt != null) {
    seen = _clock(r.lastCheckOutAt);
    seenSub = near;
  }

  final ago = switch (g) {
    TeamGroup.attention => _minsAgo(r.locationSharingSince ?? seenAt, now),
    TeamGroup.checkedIn => _minsAgo(seenAt, now),
    TeamGroup.checkedOut => 'Checked out ${_clock(r.lastCheckOutAt)}',
    _ => '',
  };

  final cv = r.currentVisit;
  return TeamRowView(
    row: r,
    group: g,
    statusSub: sub,
    sharingLabel: sharing.$1,
    sharingTone: sharing.$2,
    sharingSub: sharing.$3,
    firstCheckIn: _clock(r.firstCheckInAt),
    seen: seen,
    seenSub: seenSub,
    hours: r.hoursSeconds > 0
        ? formatHoursMinutes(Duration(seconds: r.hoursSeconds))
        : '—',
    placeText: near.isNotEmpty
        ? near
        : (r.lastSeen != null ? 'Location found' : 'No location today'),
    ago: ago,
    visits: r.visitsCount > 0 ? '${r.visitsCount}' : '—',
    visitNow: isToday && cv != null
        ? 'At ${cv.targetName}'
            '${cv.since == null ? '' : ' since ${_clock(cv.since)}'}'
        : '',
  );
}

/// The list's sort orders (the webapp's column sorts).
enum TeamSort { priority, name, firstCheckIn, hours }

List<TeamRowView> sortTeamRows(List<TeamRowView> rows, TeamSort sort) {
  int byName(TeamRowView a, TeamRowView b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());
  final out = [...rows];
  out.sort((a, b) => switch (sort) {
        TeamSort.name => byName(a, b),
        TeamSort.firstCheckIn =>
          (a.row.firstCheckInAt?.millisecondsSinceEpoch ?? 1 << 53).compareTo(
              b.row.firstCheckInAt?.millisecondsSinceEpoch ?? 1 << 53),
        // Most hours first.
        TeamSort.hours => b.row.hoursSeconds.compareTo(a.row.hoursSeconds),
        TeamSort.priority => switch (
              groupPriority(a.group).compareTo(groupPriority(b.group))) {
            0 => byName(a, b),
            final c => c,
          },
      });
  return out;
}

/// The rows a manager can see for a day, before the chip: team and name
/// filters applied, members not tracked yet dropped, and — on a non-working
/// day — only those who checked in anyway.
List<TeamRowView> teamBaseRows(
  Roster roster, {
  required bool isToday,
  required bool nonWorking,
  required DateTime now,
  Set<String> teamIds = const {},
  String query = '',
}) {
  final needle = query.trim().toLowerCase();
  return [
    for (final r in roster.rows)
      if (r.dayStatus != DayStatus.beforeTracking &&
          (teamIds.isEmpty ||
              r.member.teams.any((t) => teamIds.contains(t.id))) &&
          (needle.isEmpty || r.member.name.toLowerCase().contains(needle)) &&
          (!nonWorking || r.sessionsCount > 0))
        teamRowView(r, isToday: isToday, now: now),
  ];
}

/// Whether [date] is outside the org's working days (`workingDays`, Sunday
/// = 0).
bool isNonWorkingDay(DateTime date, List<int> workingDays) =>
    !workingDays.contains(date.weekday % 7);

/// One row of a member's day timeline, as the webapp's day view words it.
class TimelineLine {
  const TimelineLine(
      {required this.type,
      required this.time,
      required this.title,
      this.sub = '',
      this.duration = '',
      this.warn = false});

  final String type;
  final String time;
  final String title;
  final String sub;
  final String duration;

  /// Amber rows: no location, location paused.
  final bool warn;
}

TimelineLine timelineLine(TimelineEntry e, DateTime now) {
  String clock(DateTime? t) => t == null ? '' : clockText(t.toLocal());
  String range() {
    final from = clock(e.startedAt);
    final to = e.endedAt == null ? 'now' : clock(e.endedAt);
    return '$from – $to';
  }

  String length() {
    final start = e.startedAt;
    if (start == null) return '';
    final end = e.endedAt ?? now;
    return formatHoursMinutes(end.difference(start));
  }

  return switch (e.type) {
    'check_in' => TimelineLine(
        type: e.type,
        time: clock(e.at),
        title: 'Checked in',
        sub: [
          nearText(e.place),
          if (e.accuracyM != null) '±${e.accuracyM!.round()} m',
        ].where((s) => s.isNotEmpty).join(' · ')),
    'check_out' => TimelineLine(
        type: e.type,
        time: clock(e.at),
        title: switch (e.endReason) {
          'auto_business_hours' => 'Auto checked out',
          'admin' => 'Checked out by admin',
          _ => 'Checked out',
        },
        sub: nearText(e.place)),
    'stop' => TimelineLine(
        type: e.type,
        time: range(),
        title: 'Stop ${e.number ?? ''}'.trim(),
        sub: nearText(e.place),
        duration: length()),
    'move' => TimelineLine(
        type: e.type,
        time: range(),
        title: 'On the move',
        sub: (e.distanceM ?? 0) >= 100
            ? '${((e.distanceM ?? 0) / 1000).toStringAsFixed(1)} km'
            : '',
        duration: length()),
    'break' => TimelineLine(
        type: e.type,
        time: range(),
        title: 'Not checked in',
        duration: length()),
    'gap' => TimelineLine(
        type: e.type,
        time: range(),
        title: 'No location',
        sub: e.reason,
        duration: length(),
        warn: true),
    'paused' => TimelineLine(
        type: e.type,
        time: range(),
        title: 'Location paused',
        sub: e.reason,
        duration: length(),
        warn: true),
    'visit' => TimelineLine(
        type: e.type,
        time: range(),
        title:
            'Visited ${(e.visit?.targetName ?? '').isNotEmpty ? e.visit!.targetName : (e.visit?.isLead ?? false) ? 'a lead' : 'a site'}',
        sub: [
          (e.visit?.isLead ?? false) ? 'Lead' : 'Site',
          if (e.visit != null) '${e.visit!.distanceM} m from the pin',
          if (e.visit?.isMock ?? false) 'mock location',
        ].join(' · '),
        duration: length()),
    _ => TimelineLine(type: e.type, time: clock(e.time), title: e.type),
  };
}
