import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/features/attendance/application/providers/field_tracking_providers.dart';
import 'package:clozrapp/features/attendance/application/team_rules.dart';
import 'package:clozrapp/features/attendance/domain/entities/field_tracking.dart';
import 'package:clozrapp/features/attendance/infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import 'package:clozrapp/features/attendance/infrastructure/repositories/field_tracking_api_repository.dart';
import 'package:clozrapp/features/attendance/presentation/team/team_attendance_screen.dart';
import 'package:clozrapp/features/attendance/presentation/team/team_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

final _roster = FieldTrackingRemoteDataSource.mapRoster(jsonDecode(
        File('test/fixtures/field_tracking/roster.json').readAsStringSync())
    as Map<String, dynamic>);

class _Repo extends FieldTrackingUnavailableRepository {
  final asked = <String>[];

  @override
  Future<Roster> roster(String date) async {
    asked.add(date);
    return _roster;
  }
}

Widget _host(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(home: child),
      ),
    );

void main() {
  testWidgets('a member row: status, live visit, call and open',
      (tester) async {
    var opened = 0;
    final v = teamRowView(_roster.rows.first,
        isToday: true, now: DateTime.utc(2026, 11, 13, 9, 30));
    await tester.pumpWidget(_host(Scaffold(
        body: SingleChildScrollView(
            child: TeamMemberTile(
                view: v, isToday: true, onOpen: () => opened++)))));
    expect(find.text('Nikhil Das'), findsOneWidget);
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.textContaining('At Kozhikode depot'), findsOneWidget);
    expect(find.byTooltip('Call Nikhil Das'), findsOneWidget);
    await tester.tap(find.text('Nikhil Das'));
    expect(opened, 1);
  });

  testWidgets('team screen: today\'s roster, chips with counts, chip filter',
      (tester) async {
    final repo = _Repo();
    await tester.pumpWidget(_host(
      const TeamAttendanceScreen(
        ctx: TrackingContext(
          today: '2026-11-13',
          firstDay: '2026-10-01',
          canViewTeam: true,
          teams: [
            TeamRef(id: 't-1', name: 'Kochi Field Sales'),
            TeamRef(id: 't-2', name: 'Calicut'),
          ],
        ),
      ),
      overrides: [fieldTrackingRepositoryProvider.overrideWithValue(repo)],
    ));
    await tester.pumpAndSettle();

    expect(repo.asked, ['2026-11-13']);
    expect(find.textContaining('Today ·'), findsOneWidget);
    expect(find.text('All · 5'), findsOneWidget);
    expect(find.text('Needs attention · 2'), findsOneWidget);
    expect(find.text('Teams'), findsOneWidget);
    // A tracked-yet-never-checked-in member is left out.
    expect(find.text('New Joiner'), findsNothing);

    await tester.ensureVisible(find.text('Checked out · 1'));
    await tester.tap(find.text('Checked out · 1'));
    await tester.pumpAndSettle();
    expect(find.text('Ravi K'), findsOneWidget);
    expect(find.text('Asha Menon'), findsNothing);

    // Leave the screen so its poll timer is cancelled.
    await tester.pumpWidget(const SizedBox());
  });
}
