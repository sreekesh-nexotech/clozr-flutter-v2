import 'package:clozrapp/features/attendance/domain/entities/field_tracking.dart';
import 'package:clozrapp/features/attendance/presentation/my_attendance_screen.dart';
import 'package:clozrapp/features/crm/presentation/components/check_in_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child) => ProviderScope(
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );

void main() {
  testWidgets('home card, not checked in: working hours and Check in',
      (tester) async {
    var pressed = 0;
    await tester.pumpWidget(_host(CheckInCard(
        workStartLabel: '9:30 AM', onPressed: () => pressed++)));
    expect(find.text('Not checked in'), findsOneWidget);
    expect(find.text('Working hours start 9:30 AM'), findsOneWidget);
    await tester.tap(find.text('Check in'));
    expect(pressed, 1);
  });

  testWidgets('home card, checked in: time and place, tap opens',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(_host(CheckInCard(
      checkedIn: true,
      title: 'Checked in · 4h 36m',
      subtitle: 'Location on · Near Kakkanad',
      onTap: () => opened++,
    )));
    expect(find.text('Checked in · 4h 36m'), findsOneWidget);
    expect(find.text('Location on · Near Kakkanad'), findsOneWidget);
    expect(find.text('Check in'), findsNothing);
    await tester.tap(find.text('Checked in · 4h 36m'));
    expect(opened, 1);
  });

  testWidgets('check-out sheet: three tiles and the warning', (tester) async {
    final status = TrackingStatus(
      trackingEnabled: true,
      openSession: TrackingSession(
        sessionId: 's-1',
        localDate: '2026-11-13',
        checkedInAt: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
      ),
    );
    await tester.pumpWidget(_host(CheckOutSheet(status: status)));
    expect(find.text('Check out now?'), findsOneWidget);
    expect(find.text('Checked in'), findsOneWidget);
    expect(find.text('This session'), findsOneWidget);
    expect(find.text('Total today'), findsOneWidget);
    expect(find.text('Location sharing stops when you check out.'),
        findsOneWidget);
    expect(find.text('Check out'), findsOneWidget);
  });
}
