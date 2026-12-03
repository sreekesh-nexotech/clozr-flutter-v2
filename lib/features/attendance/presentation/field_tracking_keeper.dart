import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/app_router.dart';
import '../../../app/router/routes.dart';
import '../../../core/network/connectivity_provider.dart';
import '../application/providers/field_tracking_providers.dart';
import '../application/tracking_controller.dart';
import '../domain/entities/field_tracking.dart';
import '../infrastructure/notifications/checkout_reminder.dart';
import 'attendance_actions.dart';

/// Keeps Field Pulse in step with the app's life, from inside the shell (so
/// only while signed in):
///
/// * App back in front → re-read `me/status/` (a session may have been
///   closed by the auto check-out or an admin) and upload queued points.
/// * Network back → upload queued points now instead of after the back-off.
/// * Checked in → the "Still checked in" reminder is scheduled for the end of
///   working hours; checked out → it is cancelled.
/// * A tap on the reminder → My Attendance; its Check out button checks out,
///   "I'm still working" asks again in 30 minutes.
class FieldTrackingKeeper extends ConsumerStatefulWidget {
  const FieldTrackingKeeper({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<FieldTrackingKeeper> createState() =>
      _FieldTrackingKeeperState();
}

class _FieldTrackingKeeperState extends ConsumerState<FieldTrackingKeeper>
    with WidgetsBindingObserver {
  StreamSubscription<ReminderAction>? _actions;
  ProviderSubscription<AsyncValue<TrackingStatus>>? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final reminder = ref.read(checkoutReminderProvider);
    _actions = reminder.actions.listen(_onReminder);
    unawaited(reminder.launchAction().then((a) {
      if (a != null) _onReminder(a);
    }).catchError((_) {}));
    // Make sure the controller exists (it reads status on creation), and
    // drain any points left from an earlier run.
    _status = ref.listenManual(trackingControllerProvider, (prev, next) {
      final before = prev?.valueOrNull;
      final now = next.valueOrNull;
      if (now == null) return;
      if (before == null ||
          before.checkedIn != now.checkedIn ||
          before.window?.closesAt != now.window?.closesAt) {
        _syncReminder(now);
      }
    }, fireImmediately: true);
    unawaited(ref.read(trackingEngineProvider).flush());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _actions?.cancel();
    _status?.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    unawaited(ref.read(trackingControllerProvider.notifier).refresh());
    unawaited(ref.read(trackingEngineProvider).flush());
  }

  Future<void> _onReminder(ReminderAction a) async {
    if (!mounted) return;
    final reminder = ref.read(checkoutReminderProvider);
    switch (a) {
      case ReminderAction.stillWorking:
        await reminder.snooze();
      case ReminderAction.checkOut:
        await ref.read(trackingControllerProvider.notifier).refresh();
        if (ref.read(trackingControllerProvider).valueOrNull?.checkedIn ??
            false) {
          await performCheckOut(ref);
        }
        appRouter.push(Routes.myAttendance);
      case ReminderAction.open:
        appRouter.push(Routes.myAttendance);
    }
  }

  void _syncReminder(TrackingStatus? s) {
    final reminder = ref.read(checkoutReminderProvider);
    final closes = s?.window?.closesAt;
    if (s == null || !s.checkedIn) {
      unawaited(reminder.cancel().catchError((_) {}));
    } else if (closes != null) {
      unawaited(reminder.scheduleAt(closes).catchError((_) {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(isOnlineProvider, (prev, next) {
      if (next.valueOrNull == true && prev?.valueOrNull == false) {
        ref.read(trackingEngineProvider).retrySoon();
      }
    });
    return widget.child;
  }
}
