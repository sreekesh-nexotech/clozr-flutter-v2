import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart' as ph;

import '../../domain/entities/field_tracking.dart';

/// Where the member stands with location access.
enum LocationAccess {
  /// Phone location (GPS) is switched off.
  serviceOff,
  denied,

  /// Denied with "don't ask again": only Settings can fix it.
  deniedForever,
  whileInUse,
  always;

  bool get granted => this == whileInUse || this == always;

  /// The `device_state.permission` value the backend expects.
  String get wire => switch (this) {
        serviceOff || denied || deniedForever => 'denied',
        whileInUse => 'while_in_use',
        always => 'always',
      };
}

/// Why a fix could not be taken.
class LocationUnavailable implements Exception {
  const LocationUnavailable(this.access, this.message);
  final LocationAccess? access;
  final String message;
  @override
  String toString() => message;
}

/// GPS on the phone: permissions, a fresh best fix for check-ins, and the
/// position stream the tracking engine records while checked in.
///
/// Presence (check-in, points, place check-in) always comes from GPS here —
/// never from a map pick.
class LocationService {
  Future<LocationAccess> access() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return LocationAccess.serviceOff;
    }
    return switch (await Geolocator.checkPermission()) {
      LocationPermission.always => LocationAccess.always,
      LocationPermission.whileInUse => LocationAccess.whileInUse,
      LocationPermission.deniedForever => LocationAccess.deniedForever,
      _ => LocationAccess.denied,
    };
  }

  /// Raises the system "while using the app" dialog when it can still be
  /// shown.
  Future<LocationAccess> requestWhileInUse() async {
    final now = await access();
    if (now.granted ||
        now == LocationAccess.deniedForever ||
        now == LocationAccess.serviceOff) {
      return now;
    }
    await Geolocator.requestPermission();
    return access();
  }

  /// "Allow all the time". Android 11+ sends the member to Settings for this;
  /// iOS shows its upgrade prompt. Only asked after while-in-use is granted.
  Future<LocationAccess> requestAlways() async {
    final now = await requestWhileInUse();
    if (!now.granted || now == LocationAccess.always) return now;
    await ph.Permission.locationAlways.request();
    return access();
  }

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();

  /// Notifications, for the "Still checked in" reminder and the tracking
  /// notification on Android 13+.
  Future<bool> requestNotifications() async =>
      (await ph.Permission.notification.request()).isGranted;

  Future<bool> notificationsGranted() async =>
      (await ph.Permission.notification.status).isGranted;

  /// A fresh, accurate fix for a check-in: listens for up to [window] and
  /// keeps the most accurate reading no older than 30 s. Throws
  /// [LocationUnavailable] when access is missing or nothing arrives.
  Future<LocationFix> currentFix(
      {Duration window = const Duration(seconds: 6),
      double goodEnoughM = 15}) async {
    final a = await requestWhileInUse();
    if (!a.granted) throw LocationUnavailable(a, _accessMessage(a));

    LocationFix? best;
    final done = Completer<void>();
    StreamSubscription<Position>? sub;
    sub = Geolocator.getPositionStream(
      locationSettings: _settings(intervalSeconds: 1, foreground: null),
    ).listen((p) {
      final fix = fixOf(p);
      if (DateTime.now().toUtc().difference(fix.recordedAt).inSeconds > 30) {
        return;
      }
      if (best == null || (fix.accuracyM ?? 9999) < (best!.accuracyM ?? 9999)) {
        best = fix;
      }
      if ((fix.accuracyM ?? 9999) <= goodEnoughM && !done.isCompleted) {
        done.complete();
      }
    }, onError: (Object _) {
      if (!done.isCompleted) done.complete();
    });
    await done.future.timeout(window, onTimeout: () {});
    await sub.cancel();

    if (best != null) return best!;
    // Nothing from the stream (indoors, cold GPS): one last direct read.
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
      );
      return fixOf(p);
    } catch (_) {
      throw const LocationUnavailable(null,
          "Couldn't find your location. Move to an open area and try again.");
    }
  }

  /// The best fix to send with a check-out, or null when there is none — a
  /// phone with location off can still check out.
  Future<LocationFix?> fixIfAvailable() async {
    try {
      if (!(await access()).granted) return null;
      return await currentFix(window: const Duration(seconds: 4));
    } catch (_) {
      return null;
    }
  }

  /// Positions every [intervalSeconds] while checked in. On Android this runs
  /// as a location foreground service with an ongoing notification, so it
  /// keeps going with the screen off; iOS keeps it with the blue indicator.
  Stream<LocationFix> track(
          {required int intervalSeconds, required String notificationText}) =>
      Geolocator.getPositionStream(
        locationSettings: _settings(
            intervalSeconds: intervalSeconds,
            foreground: ForegroundNotificationConfig(
              notificationTitle: 'Clozr · Checked in',
              notificationText: notificationText,
              notificationChannelName: 'Attendance tracking',
              notificationIcon: const AndroidResource(
                  name: 'ic_stat_clozr', defType: 'drawable'),
              enableWakeLock: true,
              setOngoing: true,
            )),
      ).map(fixOf);

  /// Not read: `battery_plus` does not build on the pinned Flutter 3.24.5
  /// (its Gradle script needs `flutter.compileSdkVersion`). The backend
  /// treats `battery` as optional.
  Future<int?> batteryLevel() async => null;

  static LocationSettings _settings(
      {required int intervalSeconds,
      required ForegroundNotificationConfig? foreground}) {
    if (kIsWeb) {
      return const LocationSettings(accuracy: LocationAccuracy.high);
    }
    if (Platform.isAndroid) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        intervalDuration: Duration(seconds: intervalSeconds),
        foregroundNotificationConfig: foreground,
      );
    }
    if (Platform.isIOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 10,
        activityType: ActivityType.otherNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: foreground != null,
        allowBackgroundLocationUpdates: foreground != null,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high);
  }

  static LocationFix fixOf(Position p) => LocationFix(
        lat: p.latitude,
        lng: p.longitude,
        accuracyM: p.accuracy > 0 ? p.accuracy : null,
        speed: p.speed >= 0 ? p.speed : null,
        isMock: p.isMocked,
        recordedAt: p.timestamp.toUtc(),
      );

  static String _accessMessage(LocationAccess a) => switch (a) {
        LocationAccess.serviceOff =>
          'Turn on location on your phone to check in.',
        LocationAccess.deniedForever =>
          'Location is blocked for Clozr. Allow it in Settings to check in.',
        _ => 'Allow location access to check in.',
      };
}
