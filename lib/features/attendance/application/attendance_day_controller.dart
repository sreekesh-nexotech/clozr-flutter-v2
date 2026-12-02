import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/providers/auth_providers.dart';

/// One check-in › check-out span.
class AttendanceSession {
  const AttendanceSession(this.start, [this.end]);
  final DateTime start;

  /// Null while still checked in.
  final DateTime? end;

  bool get ongoing => end == null;
  Duration length(DateTime now) => (end ?? now).difference(start);
}

/// Today's sessions on My Attendance.
class AttendanceDay {
  const AttendanceDay([this.sessions = const []]);
  final List<AttendanceSession> sessions;

  bool get checkedIn => sessions.isNotEmpty && sessions.last.ongoing;
  AttendanceSession? get current => checkedIn ? sessions.last : null;
  AttendanceSession? get last => sessions.isEmpty ? null : sessions.last;

  Duration total(DateTime now) =>
      sessions.fold(Duration.zero, (t, s) => t + s.length(now));
}

/// UI-only stand-in for attendance: swipe in / out just records times in
/// memory for this run of the app. No location is read and nothing is sent;
/// the real check-in API replaces this when attendance is integrated.
class AttendanceDayController extends StateNotifier<AttendanceDay> {
  AttendanceDayController() : super(const AttendanceDay());

  void checkIn() {
    if (state.checkedIn) return;
    state =
        AttendanceDay([...state.sessions, AttendanceSession(DateTime.now())]);
  }

  void checkOut() {
    final cur = state.current;
    if (cur == null) return;
    state = AttendanceDay([
      ...state.sessions.sublist(0, state.sessions.length - 1),
      AttendanceSession(cur.start, DateTime.now()),
    ]);
  }
}

/// Starts fresh for each signed-in user.
final attendanceDayProvider =
    StateNotifierProvider<AttendanceDayController, AttendanceDay>((ref) {
  ref.watch(sessionControllerProvider.select((s) => s.user?.id));
  return AttendanceDayController();
});
