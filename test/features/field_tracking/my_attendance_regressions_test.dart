import 'package:clozrapp/features/attendance/application/field_tracking_rules.dart';
import 'package:clozrapp/features/attendance/infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import 'package:clozrapp/features/attendance/presentation/my_attendance_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

Widget _host(Widget child) => ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(home: Scaffold(body: child)),
    );

void main() {
  group('status card "Checked out" line (UAT-2H)', () {
    test('a day whose last session has no check-out yet does not crash', () {
      // Tracking status already says "no open session" while me/day/ still
      // shows the session open — the state that hit `sessions.last.end!`.
      final day = FieldTrackingRemoteDataSource.mapDay({
        'timeline': [
          {
            'type': 'check_in',
            'at': '2026-12-04T08:22:00Z',
            'session_id': 's-1',
            'place': 'Near Kakkanad'
          }
        ]
      });
      final last = sessionsOf(day).last;
      expect(last.end, isNull);
      expect(checkedOutText(last), 'Checked out');
      expect(checkedOutText(last, withPlace: false), 'Checked out');
    });

    test('a closed session shows its time and place', () {
      final last = SessionRow(
        sessionId: 's-1',
        start: DateTime.utc(2026, 12, 4, 3, 50),
        end: DateTime(2026, 12, 4, 18, 5).toUtc(),
        outPlace: 'Near Kaloor',
      );
      expect(checkedOutText(last), 'Checked out at 6:05 PM · Near Kaloor');
      expect(checkedOutText(last, withPlace: false), 'Checked out at 6:05 PM');
    });
  });

  testWidgets(
      'SwipeToConfirm disposed before it was ever dragged does not look up a '
      'deactivated ancestor (UAT-2G)', (tester) async {
    await tester.pumpWidget(_host(
        SwipeToConfirm(label: 'Swipe to check in', onConfirmed: () {})));
    // Replace it (the screen swaps it for a spinner while busy, or the route
    // is popped) without the thumb ever having been dragged.
    await tester.pumpWidget(_host(const SizedBox()));
    expect(tester.takeException(), isNull);
  });

  testWidgets('SwipeToConfirm still confirms and springs back', (tester) async {
    var confirmed = 0;
    await tester.pumpWidget(_host(SizedBox(
      width: 390,
      // A short label: the test font (Ahem) draws every glyph a full em wide.
      child: SwipeToConfirm(label: 'Go', onConfirmed: () => confirmed++),
    )));
    final thumb = find.byIcon(PhosphorIconsRegular.arrowRight);
    await tester.drag(thumb, const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(confirmed, 1);
    await tester.pumpWidget(_host(const SizedBox()));
    expect(tester.takeException(), isNull);
  });
}
