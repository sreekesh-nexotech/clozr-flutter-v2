import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/features/attendance/application/field_tracking_rules.dart';
import 'package:clozrapp/features/attendance/domain/entities/field_tracking.dart';
import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/features/attendance/infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import 'package:flutter_test/flutter_test.dart';

AppError _err(int status, String message,
        {String? code, Map<String, dynamic>? extra}) =>
    AppError(
        type: AppErrorType.unknown,
        message: message,
        statusCode: status,
        code: code,
        extra: extra);

void main() {
  group('check-in refusals (codes are flattened to the HTTP status)', () {
    test('403 outside hours vs not tracked are told apart by the sentence', () {
      expect(
          checkInRefusal(
              _err(403, 'Check-in is only allowed during business hours.')),
          CheckInRefusal.outsideHours);
      expect(
          checkInRefusal(
              _err(403, 'Field tracking is not enabled for your role.')),
          CheckInRefusal.notTracked);
      expect(checkInRefusal(_err(409, 'You are already checked in.')),
          CheckInRefusal.alreadyCheckedIn);
      expect(checkInRefusal(_err(500, 'Server error.')), CheckInRefusal.other);
    });

    test('copy', () {
      expect(
          checkInErrorText(
              _err(403, 'Check-in is only allowed during business hours.')),
          'You can only check in during working hours.');
    });
  });

  group('place check-in errors', () {
    test('outside the radius says how far', () {
      final e = _err(400, 'You are 640 m from this place.',
          code: 'OUTSIDE_VISIT_RADIUS',
          extra: {
            'cause': {'distance_m': 640, 'radius_m': 150}
          });
      expect(outsideVisitRadius(e), (distanceM: 640, radiusM: 150));
      expect(visitErrorText(e),
          "You're 640 m away. Move within 150 m to check in.");
    });

    test('far away uses km', () {
      final e = _err(400, '',
          code: 'OUTSIDE_VISIT_RADIUS',
          extra: {
            'cause': {'distance_m': 12400, 'radius_m': 200}
          });
      expect(visitErrorText(e),
          "You're 12 km away. Move within 200 m to check in.");
    });

    test('other refusals', () {
      expect(
          visitErrorText(
              _err(409, 'Check in for the day before checking in at a place.')),
          'Check in for the day before checking in at a place.');
      expect(visitErrorText(_err(409, 'Another check-in at a place is in progress.')),
          'Another check-in is in progress. Try again in a moment.');
      expect(
          visitErrorText(_err(
              400, 'This lead has no location yet. Add it on the lead first.')),
          'This lead has no location yet. Pin it on the lead first.');
      expect(visitErrorText(_err(404, 'Site not found.')),
          'This place is no longer available.');
    });
  });

  test('formatting', () {
    expect(formatDistance(14), '14 m');
    expect(formatDistance(1250), '1.3 km');
    expect(formatHoursMinutes(const Duration(hours: 4, minutes: 36)), '4h 36m');
    expect(formatHoursMinutes(const Duration(minutes: 50)), '50m');
    expect(formatTimer(const Duration(minutes: 50, seconds: 55)), '0:50:55');
    expect(clockFromMinutes(570), '9:30 AM');
    expect(clockFromMinutes(1110), '6:30 PM');
    expect(clockFromMinutes(0), '12:00 AM');
    expect(isoDate(DateTime(2026, 3, 4)), '2026-03-04');
    expect(isoMonth(DateTime(2026, 11, 13)), '2026-11');
    expect(placeLabel(['']), 'Locating…');
    expect(placeLabel(['', null], located: true), 'Location found');
    expect(placeLabel(['Near Kakkanad', 'Near Palayam']), 'Near Kakkanad');
    expect(placeLabel(['  ', 'Near Palayam']), 'Near Palayam');
  });

  test('updated ago', () {
    final now = DateTime(2026, 1, 1, 12);
    expect(updatedAgo(null, now), '');
    expect(updatedAgo(now.subtract(const Duration(seconds: 20)), now),
        'Updated just now');
    expect(updatedAgo(now.subtract(const Duration(minutes: 2)), now),
        'Updated 2 min ago');
  });

  test('pinning a lead needs a fix within 50 m', () {
    LocationFix fix(double? acc) => LocationFix(
        lat: 1, lng: 1, accuracyM: acc, recordedAt: DateTime(2026));
    expect(goodEnoughToPin(fix(12)), isTrue);
    expect(goodEnoughToPin(fix(80)), isFalse);
    expect(goodEnoughToPin(fix(null)), isFalse);
  });

  test("today's total keeps ticking past the server's reading", () {
    final read = DateTime.utc(2026, 1, 1, 10);
    final open = TrackingSession(
        sessionId: 's', localDate: '', checkedInAt: DateTime.utc(2026, 1, 1, 8));
    expect(
        totalToday(
            dayHoursSeconds: 7200,
            generatedAt: read,
            open: open,
            now: read.add(const Duration(minutes: 5))),
        const Duration(hours: 2, minutes: 5));
    expect(
        totalToday(
            dayHoursSeconds: 7200,
            generatedAt: read,
            open: null,
            now: read.add(const Duration(minutes: 5))),
        const Duration(hours: 2));
  });

  group('sessions from the day timeline', () {
    final day = FieldTrackingRemoteDataSource.mapDay(jsonDecode(
            File('test/fixtures/field_tracking/day.json').readAsStringSync())
        as Map<String, dynamic>);

    test('pairs check-in / check-out by session, oldest first', () {
      final rows = sessionsOf(day);
      expect(rows.length, 2);
      expect(rows.first.start, DateTime.utc(2026, 11, 12, 3, 53));
      expect(rows.first.end, DateTime.utc(2026, 11, 12, 7, 47));
      expect(rows.first.inPlace, 'Near Kakkanad');
      expect(rows.first.outPlace, 'Near Kaloor');
      expect(rows.last.ongoing, isFalse);
    });

    test('place line', () {
      final rows = sessionsOf(day);
      expect(sessionPlaces(rows.first), 'In near Kakkanad · out near Kaloor');
      final open = SessionRow(
          sessionId: 's', start: DateTime.utc(2026), inPlace: 'Near Palarivattom');
      expect(sessionPlaces(open, livePlace: 'Near Kakkanad'),
          'In near Palarivattom · now near Kakkanad');
      final auto = SessionRow(
          sessionId: 's',
          start: DateTime.utc(2026),
          end: DateTime.utc(2026, 1, 1, 1),
          endReason: 'auto_business_hours');
      expect(sessionPlaces(auto), 'Checked in · auto checked out');
    });

    test('an open session has no end', () {
      final open = FieldTrackingRemoteDataSource.mapDay({
        'timeline': [
          {
            'type': 'check_in',
            'at': '2026-11-13T08:22:00Z',
            'session_id': 's-9',
            'place': ''
          }
        ]
      });
      final rows = sessionsOf(open);
      expect(rows.single.ongoing, isTrue);
      expect(sessionPlaces(rows.single), 'Checked in');
    });
  });

  test('working hours text', () {
    expect(workingDaysText([1, 2, 3, 4, 5, 6]), 'Mon–Sat');
    expect(workingDaysText([0, 1, 2, 3, 4, 5, 6]), 'Every day');
    expect(workingDaysText([1, 3, 5]), 'Mon, Wed, Fri');
    expect(
        workingHoursText(const TrackingContext(
            restricted: true, startMinutes: 570, endMinutes: 1110)),
        '9:30 AM – 6:30 PM · Mon–Sat');
    expect(workingHoursText(const TrackingContext()), 'No fixed hours');
    expect(shortDate(DateTime(2026, 11, 13)), 'Fri, 13 Nov');
  });
}
