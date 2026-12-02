import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../auth/application/providers/auth_providers.dart';

/// Remembers, per user on this phone, that the one-time attendance setup
/// (intro › location › reminders › all set) was finished, so CRM Home's
/// Check in goes straight to My Attendance afterwards.
///
/// Kept in its own Hive box on purpose: [AppCache] boxes are wiped on every
/// sign-in, which would bring the setup back after each login. Local only —
/// no server call.
class AttendanceSetupStore {
  AttendanceSetupStore._();

  static const _box = 'attendance_prefs';

  static Future<Box<String>> _open() async => Hive.isBoxOpen(_box)
      ? Hive.box<String>(_box)
      : Hive.openBox<String>(_box);

  static String _key(String userId) => 'setup_done.$userId';

  static Future<bool> isDone(String userId) async {
    if (userId.isEmpty) return false;
    try {
      return (await _open()).containsKey(_key(userId));
    } catch (_) {
      return false;
    }
  }

  static Future<void> markDone(String userId) async {
    if (userId.isEmpty) return;
    try {
      await (await _open()).put(_key(userId), DateTime.now().toIso8601String());
    } catch (_) {
      // Worst case the setup is shown once more.
    }
  }
}

/// The signed-in user's id, or '' when signed out.
String attendanceUserId(WidgetRef ref) =>
    ref.read(sessionControllerProvider).user?.id ?? '';
