import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/routes.dart';
import '../../crm/presentation/components/check_in_card.dart';
import '../application/attendance_setup_store.dart';
import '../application/field_tracking_rules.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/tracking_controller.dart';
import 'attendance_actions.dart';

/// CRM Home's attendance card on live data (designs M1 / M2).
///
/// * Hidden unless the member's role is tracked (`me/status/`).
/// * Not checked in: "Working hours start 9:30 AM" and a Check in button —
///   the first time it runs the one-time setup (permissions), after that it
///   checks in on the spot with a fresh GPS fix.
/// * Checked in: "Checked in · 4h 36m", "Location on · Near Kakkanad"; the
///   card opens My Attendance.
class HomeAttendanceCard extends ConsumerStatefulWidget {
  const HomeAttendanceCard({super.key, this.bottomGap = 0});

  /// Space below the card, only when it shows.
  final double bottomGap;

  @override
  ConsumerState<HomeAttendanceCard> createState() => _HomeAttendanceCardState();
}

class _HomeAttendanceCardState extends ConsumerState<HomeAttendanceCard> {
  Timer? _tick;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // The hours on the card move once a minute.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _checkIn() async {
    final done = await AttendanceSetupStore.isDone(attendanceUserId(ref));
    if (!mounted) return;
    if (!done) {
      await context.push(Routes.attendance);
      return;
    }
    setState(() => _busy = true);
    try {
      await performCheckIn(context, ref);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(trackingControllerProvider).valueOrNull;
    if (status == null || !status.trackingEnabled) {
      return const SizedBox.shrink();
    }
    final ctx = ref.watch(trackingContextProvider).valueOrNull;
    final open = status.openSession;
    final Widget card;
    if (open == null) {
      final start = ctx?.startMinutes;
      card = CheckInCard(
        workStartLabel: ctx != null && ctx.restricted && start != null
            ? clockFromMinutes(start)
            : null,
        busy: _busy,
        onPressed: _checkIn,
      );
    } else {
      final now = DateTime.now().toUtc();
      final day = ref.watch(myDayProvider('')).valueOrNull;
      final total = day == null
          ? open.length(now)
          : totalToday(
              dayHoursSeconds: day.hoursSeconds,
              generatedAt: day.generatedAt,
              open: open,
              now: now);
      final place = placeLabel([day?.lastSeen?.place, open.checkInPlace],
          located: day?.lastSeen != null);
      final visit = status.openVisit;
      card = CheckInCard(
        checkedIn: true,
        title: 'Checked in · ${formatHoursMinutes(total)}',
        subtitle: visit != null
            ? 'At ${visit.targetName}'
            : 'Location on · $place',
        onTap: () => context.push(Routes.myAttendance),
      );
    }
    return Padding(
      padding: EdgeInsets.only(bottom: widget.bottomGap),
      child: card,
    );
  }
}
