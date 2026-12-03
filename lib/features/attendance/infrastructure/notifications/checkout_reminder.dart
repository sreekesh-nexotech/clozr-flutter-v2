import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// What the member tapped on the "Still checked in" reminder.
enum ReminderAction { open, checkOut, stillWorking }

/// The end-of-day "Still checked in" reminder (design: System · Check-out
/// reminder). The backend sends no push for attendance, so the phone
/// schedules it itself while the member is checked in: at the end of working
/// hours (`window.closes_at`), with Check out and I'm still working buttons.
/// It is cancelled at check-out.
///
/// Both buttons open the app, which then does the check-out (or snoozes) —
/// the work needs the signed-in API client.
class CheckoutReminder {
  CheckoutReminder({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  final _actions = StreamController<ReminderAction>.broadcast();
  bool _ready = false;
  Future<void>? _initializing;

  static const _id = 7101;
  static const _channelId = 'attendance_reminders';
  static const _category = 'attendance_checkout';
  static const _snooze = Duration(minutes: 30);

  /// Taps on the reminder while the app runs.
  Stream<ReminderAction> get actions => _actions.stream;

  Future<void> init() => _initializing ??= _init();

  Future<void> _init() async {
    if (kIsWeb) return;
    tzdata.initializeTimeZones();
    await _plugin.initialize(
      InitializationSettings(
        android: const AndroidInitializationSettings('ic_stat_clozr'),
        iOS: DarwinInitializationSettings(
          // Asked from the attendance setup instead.
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(_category, actions: [
              DarwinNotificationAction.plain('check_out', 'Check out',
                  options: {DarwinNotificationActionOption.foreground}),
              DarwinNotificationAction.plain(
                  'still_working', "I'm still working",
                  options: {DarwinNotificationActionOption.foreground}),
            ]),
          ],
        ),
      ),
      onDidReceiveNotificationResponse: (r) {
        final a = actionOf(r);
        if (a != null) _actions.add(a);
      },
    );
    _ready = true;
  }

  /// The tap that launched the app from closed, if it was this reminder.
  Future<ReminderAction?> launchAction() async {
    await init();
    if (!_ready) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    final r = details?.notificationResponse;
    if (details?.didNotificationLaunchApp != true || r == null) return null;
    return actionOf(r);
  }

  @visibleForTesting
  static ReminderAction? actionOf(NotificationResponse r) {
    if (r.id != _id && r.payload != 'attendance_checkout') return null;
    return switch (r.actionId) {
      'check_out' => ReminderAction.checkOut,
      'still_working' => ReminderAction.stillWorking,
      _ => ReminderAction.open,
    };
  }

  /// Schedules the reminder for [at] (UTC instant). A time already passed
  /// schedules nothing — the member is reminded once per window, and again
  /// only when they snooze.
  Future<void> scheduleAt(DateTime at) async {
    await init();
    if (!_ready) return;
    final when = at.toUtc();
    if (!when.isAfter(DateTime.now().toUtc())) return;
    await _plugin.zonedSchedule(
      _id,
      'Still checked in',
      'Working hours have ended. You’re still checked in.',
      tz.TZDateTime.from(when, tz.UTC),
      _details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: 'attendance_checkout',
    );
  }

  /// "I'm still working": ask again later.
  Future<void> snooze() => scheduleAt(DateTime.now().toUtc().add(_snooze));

  Future<void> cancel() async {
    await init();
    if (!_ready) return;
    await _plugin.cancel(_id);
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      _channelId,
      'Attendance reminders',
      channelDescription: 'Reminds you to check out after working hours.',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      actions: [
        AndroidNotificationAction('check_out', 'Check out',
            showsUserInterface: true),
        AndroidNotificationAction('still_working', "I'm still working",
            showsUserInterface: true),
      ],
    ),
    iOS: DarwinNotificationDetails(categoryIdentifier: _category),
  );
}
