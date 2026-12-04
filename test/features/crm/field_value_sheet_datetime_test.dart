import 'package:clozrapp/features/crm/application/record_rows.dart';
import 'package:clozrapp/features/crm/presentation/components/field_value_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

/// The long-press editor for a date-and-time custom field: picking the date
/// goes straight on to the time, so the field is never saved as a bare date.
void main() {
  Future<FieldValueResult?> Function() host(
      WidgetTester tester, InlineKind kind, Object? initial) {
    late BuildContext ctx;
    return () async {
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Builder(builder: (c) {
            ctx = c;
            return const Scaffold();
          }),
        ),
      ));
      FieldValueResult? result;
      showFieldValueSheet(ctx, label: 'Visit at', kind: kind, initial: initial)
          .then((r) => result = r);
      await tester.pumpAndSettle();
      return result;
    };
  }

  testWidgets('date and time: the time picker follows the date',
      (tester) async {
    await host(tester, InlineKind.datetime, '2026-11-10T17:30')();

    await tester.tap(find.text('10/11/2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // The time picker opens on its own, seeded with the stored 17:30.
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();

    // Dismissing it keeps the stored time.
    expect(find.text('12/11/2026'), findsOneWidget);
    expect(find.text('17:30'), findsOneWidget);
  });

  testWidgets('a date-only field opens no time picker', (tester) async {
    await host(tester, InlineKind.date, '2026-11-10')();

    await tester.tap(find.text('10/11/2026'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('12'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.byType(TimePickerDialog), findsNothing);
    expect(find.text('12/11/2026'), findsOneWidget);
  });
}
