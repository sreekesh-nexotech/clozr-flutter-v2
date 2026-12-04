import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/features/attendance/application/field_tracking_rules.dart';
import 'package:clozrapp/features/attendance/application/team_rules.dart';
import 'package:clozrapp/features/attendance/domain/entities/field_tracking.dart';
import 'package:clozrapp/features/attendance/infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Ds = FieldTrackingRemoteDataSource;

Map<String, dynamic> _fixture(String name) => jsonDecode(
        File('test/fixtures/field_tracking/$name.json').readAsStringSync())
    as Map<String, dynamic>;

/// Field Pulse team view (managers): roster / visits / member-day mapping and
/// the webapp's grouping, wording and order rules.
void main() {
  final roster = _Ds.mapRoster(_fixture('roster'));
  final now = DateTime.utc(2026, 11, 13, 9, 30);
  String clock(int h, int m) =>
      clockText(DateTime.utc(2026, 11, 13, h, m).toLocal());
  TeamRowView view(String id, {bool isToday = true}) => teamRowView(
      roster.rows.firstWhere((r) => r.member.id == id),
      isToday: isToday,
      now: now);

  group('mapping', () {
    test('roster rows keep the member, live state and visit; a row with no '
        'user is skipped', () {
      expect(roster.date, '2026-11-13');
      expect(roster.rows.length, 6);
      final n = roster.rows.first;
      expect(n.member.name, 'Nikhil Das');
      expect(n.member.phone, '+91 98470 11207');
      expect(n.member.teamText, 'Kochi Field Sales');
      expect(n.status, 'needs_attention');
      expect(n.locationSharing, LocationSharing.noRecent);
      expect(n.locationSharingSince, DateTime.utc(2026, 11, 13, 9, 3));
      expect(n.flags.single.kind, 'lowacc');
      expect(n.flags.single.accuracyM, 140);
      expect(n.visitsCount, 2);
      expect(n.currentVisit?.targetName, 'Kozhikode depot');
      expect(n.trackingSince, DateTime(2026, 10, 1));
      expect(roster.rows[2].lastEndReason, 'admin');
    });

    test('context carries the viewer and the teams', () {
      final c = _Ds.mapContext(_fixture('context'));
      expect(c.userId, 'u-1');
      expect(c.canViewTeam, isFalse);
      expect(c.isTracked, isTrue);
      expect(c.firstDay, '2026-10-01');
      expect(c.teams, [const TeamRef(id: 't-1', name: 'Kochi Field Sales')]);
    });

    test('a member day names whose day it is', () {
      final d = _Ds.mapDay(_fixture('day'));
      expect(d.member?.id, 'u-1');
      expect(d.member?.name, 'Arjun Menon');
      expect(d.member?.reportsTo, '');
    });

    test('team visits: a page with the member; name falls back to email', () {
      final p = _Ds.mapTeamVisitPage(_fixture('team_visits'));
      expect(p.count, 3);
      expect(p.hasMore, isTrue);
      expect(p.visits.length, 2);
      expect(p.visits.first.memberName, 'Nikhil Das');
      expect(p.visits.first.visit.isOpen, isTrue);
      expect(p.visits[1].memberName, 'ravi@example.com');
      expect(p.visits[1].visit.isMock, isTrue);
    });
  });

  group('today', () {
    test('no recent location needs attention, with how long', () {
      final v = view('u-nikhil');
      expect(v.group, TeamGroup.attention);
      expect(v.statusLabel, 'Needs attention');
      expect(v.statusSub, 'No recent location');
      expect(v.sharingLabel, 'No recent location');
      expect(v.sharingSub, 'since ${clock(9, 3)}');
      expect(v.seen, 'Near Thondayad, Kozhikode');
      expect(v.seenSub, '27 min ago');
      expect(v.ago, '27 min ago');
      expect(v.visitNow, 'At Kozhikode depot since ${clock(8, 35)}');
      expect(v.hours, formatHoursMinutes(const Duration(seconds: 19320)));
      expect(v.visits, '2');
    });

    test('checked in with location on', () {
      final v = view('u-asha');
      expect(v.group, TeamGroup.checkedIn);
      expect(v.sharingLabel, 'On');
      expect(v.seen, 'Near Kaloor, Kochi');
      expect(v.seenSub, '8 min ago');
      expect(v.visits, '—');
    });

    test('checked out by admin; an unnamed place reads "Location found"', () {
      final v = view('u-ravi');
      expect(v.group, TeamGroup.checkedOut);
      expect(v.statusSub, 'By admin · ${clock(9, 0)}');
      expect(v.seen, '—');
      expect(v.seenSub, 'Checked out');
      expect(v.placeText, 'Location found');
      expect(v.ago, 'Checked out ${clock(9, 0)}');
    });

    test('location off is paused; no position means no pin', () {
      final v = view('u-beena');
      expect(v.group, TeamGroup.attention);
      expect(v.statusSub, 'Paused');
      expect(v.sharingSub, 'Location off');
      expect(v.position, isNull);
      expect(v.placeText, 'No location today');
    });

    test('chip counts, and members not tracked yet are left out', () {
      final base =
          teamBaseRows(roster, isToday: true, nonWorking: false, now: now);
      expect(base.length, 5);
      int count(TeamGroup g) => base.where((r) => r.group == g).length;
      expect(count(TeamGroup.attention), 2);
      expect(count(TeamGroup.checkedIn), 1);
      expect(count(TeamGroup.notCheckedIn), 1);
      expect(count(TeamGroup.checkedOut), 1);
      expect(teamChips(isToday: true).length, 5);
    });

    test('default order: needs attention, not checked in, in, out', () {
      final base =
          teamBaseRows(roster, isToday: true, nonWorking: false, now: now);
      expect(sortTeamRows(base, TeamSort.priority).map((r) => r.name), [
        'Beena P',
        'Nikhil Das',
        'Zara T',
        'Asha Menon',
        'Ravi K',
      ]);
      expect(sortTeamRows(base, TeamSort.hours).first.name, 'Asha Menon');
      expect(sortTeamRows(base, TeamSort.firstCheckIn).first.name, 'Ravi K');
      expect(sortTeamRows(base, TeamSort.firstCheckIn).last.name, 'Zara T');
    });

    test('team and name filters', () {
      expect(
          teamBaseRows(roster,
              isToday: true,
              nonWorking: false,
              now: now,
              teamIds: {'t-2'}).map((r) => r.name),
          ['Asha Menon', 'Beena P']);
      expect(
          teamBaseRows(roster,
              isToday: true, nonWorking: false, now: now, query: 'NIK')
              .map((r) => r.name),
          ['Nikhil Das']);
    });
  });

  group('a past day', () {
    test('groups by day status; late shows under the badge', () {
      final v = view('u-nikhil', isToday: false);
      expect(v.group, TeamGroup.present);
      expect(v.statusSub, 'Late check-in');
      expect(v.sharingLabel, '—');
      expect(v.visitNow, '');
      expect(view('u-ravi', isToday: false).seen, clock(9, 0));
      expect(teamChips(isToday: false),
          [null, TeamGroup.present, TeamGroup.incomplete, TeamGroup.noCheckIn]);
    });

    test('a non-working day lists only those who checked in anyway', () {
      final base =
          teamBaseRows(roster, isToday: false, nonWorking: true, now: now);
      expect(base.map((r) => r.name), isNot(contains('Zara T')));
      expect(isNonWorkingDay(DateTime(2026, 11, 15), const [1, 2, 3, 4, 5, 6]),
          isTrue);
      expect(isNonWorkingDay(DateTime(2026, 11, 13), const [1, 2, 3, 4, 5, 6]),
          isFalse);
    });
  });

  group('words', () {
    test('place labels get one "Near"', () {
      expect(nearText('Kaloor'), 'Near Kaloor');
      expect(nearText('Near Kaloor'), 'Near Kaloor');
      expect(nearText('  '), '');
    });

    test('flags', () {
      expect(flagText(const DayFlag(kind: 'lowacc', accuracyM: 140)),
          'Low accuracy at check-in (±140 m)');
      expect(flagText(DayFlag(kind: 'auto', at: DateTime.utc(2026, 11, 13, 9))),
          'Auto checked out at ${clock(9, 0)}');
      expect(flagText(const DayFlag(kind: 'sim')), 'Location may be simulated');
    });

    test('timeline rows', () {
      final start = DateTime.utc(2026, 11, 13, 6);
      final stop = timelineLine(
          TimelineEntry(
              type: 'stop',
              number: 2,
              startedAt: start,
              endedAt: start.add(const Duration(minutes: 45)),
              place: 'Palayam'),
          now);
      expect(stop.title, 'Stop 2');
      expect(stop.sub, 'Near Palayam');
      expect(stop.time, '${clock(6, 0)} – ${clock(6, 45)}');
      expect(stop.duration, formatHoursMinutes(const Duration(minutes: 45)));

      final gap = timelineLine(
          TimelineEntry(type: 'gap', startedAt: start, isOngoing: true), now);
      expect(gap.title, 'No location');
      expect(gap.warn, isTrue);
      expect(gap.time, '${clock(6, 0)} – now');

      expect(
          timelineLine(
                  TimelineEntry(
                      type: 'check_out',
                      at: start,
                      endReason: 'auto_business_hours'),
                  now)
              .title,
          'Auto checked out');
      expect(
          timelineLine(
                  const TimelineEntry(type: 'move', distanceM: 4200), now)
              .sub,
          '4.2 km');
    });
  });
}
