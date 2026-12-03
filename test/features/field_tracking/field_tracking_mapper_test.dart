import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/features/attendance/domain/entities/field_tracking.dart';
import 'package:clozrapp/features/attendance/infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import 'package:flutter_test/flutter_test.dart';

/// Responses shaped after the backend's `docs/apis/field-tracking.md` and its
/// serializers (`feat/field-tracking`).
Map<String, dynamic> _fixture(String name) => jsonDecode(
        File('test/fixtures/field_tracking/$name.json').readAsStringSync())
    as Map<String, dynamic>;

void main() {
  group('status', () {
    test('a tracked member with an open session and visit', () {
      final s = FieldTrackingRemoteDataSource.mapStatus(_fixture('status'));
      expect(s.trackingEnabled, isTrue);
      expect(s.checkedIn, isTrue);
      expect(s.openSession!.checkInPlace, 'Near Palarivattom, Kochi');
      expect(s.openSession!.checkedInAt, DateTime.utc(2026, 11, 13, 8, 22));
      expect(s.openSession!.isOpen, isTrue);
      expect(s.openVisit!.targetType, 'site');
      expect(s.openVisit!.radiusM, 150);
      expect(s.window!.restricted, isTrue);
      expect(s.window!.closesAt, DateTime.utc(2026, 11, 13, 13, 15));
      expect(s.config.sampleIntervalSeconds, 30);
      expect(s.config.leadVisitRadiusM, 200);
    });

    test('an untracked member has no session or window', () {
      final s =
          FieldTrackingRemoteDataSource.mapStatus(_fixture('status_untracked'));
      expect(s.trackingEnabled, isFalse);
      expect(s.openSession, isNull);
      expect(s.openVisit, isNull);
      expect(s.window, isNull);
    });

    test('a missing config falls back to the backend defaults', () {
      final s = FieldTrackingRemoteDataSource.mapStatus(
          {'tracking_enabled': true, 'config': {'sample_interval_seconds': 0}});
      expect(s.config, const TrackingConfig());
    });
  });

  test('context flattens working hours', () {
    final c = FieldTrackingRemoteDataSource.mapContext(_fixture('context'));
    expect(c.startMinutes, 570);
    expect(c.endMinutes, 1110);
    expect(c.workingDays, [1, 2, 3, 4, 5, 6]);
    expect(c.isTracked, isTrue);
    expect(c.canViewTeam, isFalse);
  });

  group('day', () {
    late DayDetail d;
    setUp(() => d = FieldTrackingRemoteDataSource.mapDay(_fixture('day')));

    test('stats and summary', () {
      expect(d.dayStatus, DayStatus.present);
      expect(d.hoursSeconds, 31800);
      expect(d.sessionsCount, 2);
      expect(d.visitsCount, 1);
      expect(d.locationSharing, LocationSharing.on);
      expect(d.lastSeen!.place, 'Near Vyttila');
      expect(d.flags.single.kind, 'lowacc');
      expect(d.flags.single.accuracyM, 140);
      expect(d.autoCheckedOut, isFalse);
      expect(d.generatedAt, DateTime.utc(2026, 11, 13, 10, 40));
    });

    test('timeline keeps every type in order, visits carry their target', () {
      expect(d.timeline.map((e) => e.type).toList(), [
        'check_in',
        'stop',
        'visit',
        'move',
        'check_out',
        'break',
        'check_in',
        'gap',
        'check_out',
      ]);
      final visit = d.timeline[2];
      expect(visit.visit!.targetName, 'Anjali Varghese');
      expect(visit.visit!.isLead, isTrue);
      expect(visit.startedAt, DateTime.utc(2026, 11, 12, 4, 10));
      expect(d.timeline[1].number, 1);
      expect(d.timeline[3].distanceM, 9800);
      expect(d.timeline.first.time, DateTime.utc(2026, 11, 12, 3, 53));
    });

    test('route runs stay separate and empty runs are dropped', () {
      expect(d.route.length, 3);
      expect(d.route.first.first, (lat: 10.0159, lng: 76.3419));
      expect(d.gaps.single.from, (lat: 9.98, lng: 76.305));
    });
  });

  group('month', () {
    late MonthAttendance m;
    setUp(() => m = FieldTrackingRemoteDataSource.mapMonth(_fixture('month')));

    test('rows map their statuses; a bad row is skipped', () {
      expect(m.days.length, 5);
      expect(m.days.map((d) => d.dayStatus).toList(), [
        DayStatus.present,
        DayStatus.present,
        DayStatus.nonWorking,
        DayStatus.incomplete,
        DayStatus.noCheckIn,
      ]);
      expect(m.days.first.isToday, isTrue);
      expect(m.days.first.open, isTrue);
      expect(m.days.first.date, DateTime(2026, 11, 13));
      expect(m.trackingSince, DateTime(2026, 10, 1));
    });

    test('summary tiles', () {
      expect(m.daysPresent, 3);
      expect(m.incomplete, 1);
      // (16620 + 31800 + 36720) / 3
      expect(m.averageHours, const Duration(seconds: 28380));
    });
  });

  test('nearby keeps valid leads and sites, nearest first', () {
    final n = FieldTrackingRemoteDataSource.mapNearby(_fixture('nearby'));
    expect(n.origin, (lat: 10.0159, lng: 76.3419));
    expect(n.leads.single.name, 'Anjali Varghese');
    expect(n.leads.single.statusName, 'Qualified');
    expect(n.leads.single.distanceM, 18);
    expect(n.sites.single.visitedToday, isTrue);
    expect(n.sites.single.distanceM, 0);
  });

  test('a sites/ row reads latitude/longitude strings', () {
    final rows = _fixture('sites')['results'] as List;
    final s = FieldTrackingRemoteDataSource.mapSite(rows.single)!;
    expect(s.lat, 10.0159);
    expect(s.lng, 76.3419);
    expect(s.distanceM, isNull);
  });

  group('track points', () {
    final p = TrackPoint(
      clientPointId: 'p-1',
      sessionId: 's-1',
      battery: 81,
      fix: LocationFix(
        lat: 10.0159,
        lng: 76.3419,
        accuracyM: 12,
        speed: -1,
        recordedAt: DateTime.utc(2026, 11, 13, 4, 35),
      ),
    );

    test('upload body drops an unknown (negative) speed', () {
      expect(p.toJson(), {
        'client_point_id': 'p-1',
        'recorded_at': '2026-11-13T04:35:00.000Z',
        'lat': 10.0159,
        'lng': 76.3419,
        'accuracy_m': 12.0,
        'battery': 81,
        'is_mock': false,
      });
    });

    test('round-trips through the queue storage', () {
      final back = TrackPoint.fromStorage(p.toStorage())!;
      expect(back.clientPointId, 'p-1');
      expect(back.sessionId, 's-1');
      expect(back.fix.recordedAt, p.fix.recordedAt);
      expect(back.battery, 81);
      expect(TrackPoint.fromStorage({'lat': 1}), isNull);
    });
  });
}
