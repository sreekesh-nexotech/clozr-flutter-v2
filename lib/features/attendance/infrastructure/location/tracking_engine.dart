import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_error.dart';
import '../../application/field_tracking_rules.dart';
import '../../application/tracking_hooks.dart';
import '../../domain/entities/field_tracking.dart';
import '../../domain/repositories/field_tracking_repository.dart';
import 'location_service.dart';
import 'point_queue.dart';

/// What the "Tracking details" panel shows.
@immutable
class TrackingDiagnostics {
  const TrackingDiagnostics({
    this.running = false,
    this.intervalSeconds = 30,
    this.lastFix,
    this.lastUploadAt,
    this.pending = 0,
    this.access,
  });

  final bool running;
  final int intervalSeconds;
  final LocationFix? lastFix;
  final DateTime? lastUploadAt;

  /// Points recorded but not yet accepted by the server.
  final int pending;
  final LocationAccess? access;

  TrackingDiagnostics copyWith({
    bool? running,
    int? intervalSeconds,
    LocationFix? lastFix,
    DateTime? lastUploadAt,
    int? pending,
    LocationAccess? access,
  }) =>
      TrackingDiagnostics(
        running: running ?? this.running,
        intervalSeconds: intervalSeconds ?? this.intervalSeconds,
        lastFix: lastFix ?? this.lastFix,
        lastUploadAt: lastUploadAt ?? this.lastUploadAt,
        pending: pending ?? this.pending,
        access: access ?? this.access,
      );
}

/// Records GPS while the member is checked in and uploads it in batches.
///
/// * Samples every `config.sample_interval_seconds` (foreground service on
///   Android) into the on-device [PointQueue].
/// * Uploads every `config.upload_interval_seconds`, oldest first, at most
///   `max_points_per_batch` per request, with `device_state` on every upload —
///   even an empty one, so a manager sees "Paused" promptly.
/// * A failed upload keeps the points and backs off; re-sends are safe
///   because each point carries a `client_point_id` made once on the phone.
/// * After check-out the stream stops and the backlog keeps flushing.
class TrackingEngine implements TrackingHooks {
  /// [repo] is read on each upload rather than held: the shell rebuilds the
  /// API client on reconnect, and the engine (with its GPS stream) must
  /// outlive that.
  TrackingEngine(this._repo, this._location, this._queue);

  final FieldTrackingRepository Function() _repo;
  final LocationService _location;
  final PointQueue _queue;
  static const _uuid = Uuid();

  final diagnostics = ValueNotifier(const TrackingDiagnostics());

  StreamSubscription<LocationFix>? _sub;
  Timer? _uploadTimer;
  String? _sessionId;
  TrackingConfig _config = const TrackingConfig();
  bool _flushing = false;
  DateTime? _backoffUntil;
  int _failures = 0;
  int? _battery;
  DateTime? _batteryAt;

  bool _disposed = false;

  /// Points being written right now; check-out waits for them so the last
  /// fix makes it into the final flush.
  final _writes = <Future<void>>{};

  bool get running => _sub != null;

  set _diag(TrackingDiagnostics v) {
    if (!_disposed) diagnostics.value = v;
  }

  @override
  Future<void> sessionStarted(TrackingStatus status) async {
    final session = status.openSession;
    if (session == null) return;
    _config = status.config;
    if (running && _sessionId == session.sessionId) return;
    await _stopStream();
    _sessionId = session.sessionId;

    final access = await _location.access();
    _diag = diagnostics.value.copyWith(
        running: access.granted,
        intervalSeconds: _config.sampleIntervalSeconds,
        access: access);
    _armUploads();
    if (!access.granted) {
      // Nothing to record, but keep telling the server why (Paused).
      unawaited(flush());
      return;
    }
    final since = clockText(session.checkedInAt.toLocal());
    _sub = _location
        .track(
            intervalSeconds: _config.sampleIntervalSeconds,
            notificationText: 'Since $since · Location sharing is on')
        .listen(_onFix, onError: (Object e) {
      // Location switched off or permission withdrawn mid-session.
      _diag = diagnostics.value.copyWith(running: false);
      unawaited(_refreshAccess());
    });
  }

  @override
  Future<void> sessionEnded() async {
    final wasRunning = _sessionId != null;
    await _stopStream();
    _sessionId = null;
    await Future.wait(_writes.toList());
    _diag = diagnostics.value.copyWith(running: false);
    // Late points are accepted for a closed session: drain the backlog.
    if (wasRunning || (await _queue.length) > 0) {
      _armUploads();
      unawaited(flush());
    }
  }

  void _onFix(LocationFix fix) {
    final session = _sessionId;
    if (session == null) return;
    // A failed write loses one point, not the stream.
    final write = _record(session, fix).catchError(
        (Object e) => debugPrint('Field tracking: point not saved: $e'));
    _writes.add(write);
    write.whenComplete(() => _writes.remove(write));
  }

  Future<void> _record(String session, LocationFix fix) async {
    final battery = await _batteryLevel();
    await _queue.add(TrackPoint(
        clientPointId: _uuid.v4(),
        sessionId: session,
        fix: fix,
        battery: battery));
    _diag = diagnostics.value
        .copyWith(lastFix: fix, pending: await _queue.length, running: true);
  }

  Future<int?> _batteryLevel() async {
    final at = _batteryAt;
    if (at != null && DateTime.now().difference(at).inMinutes < 5) {
      return _battery;
    }
    _batteryAt = DateTime.now();
    return _battery = await _location.batteryLevel();
  }

  Future<void> _refreshAccess() async {
    _diag = diagnostics.value.copyWith(access: await _location.access());
  }

  void _armUploads() {
    _uploadTimer?.cancel();
    _uploadTimer = Timer.periodic(
        Duration(seconds: _config.uploadIntervalSeconds), (_) => flush());
  }

  Future<void> _stopStream() async {
    await _sub?.cancel();
    _sub = null;
  }

  /// Uploads queued points (and the device state). Safe to call any time —
  /// on resume, when the network returns.
  Future<void> flush() async {
    if (_flushing) return;
    final until = _backoffUntil;
    if (until != null && DateTime.now().isBefore(until)) return;
    _flushing = true;
    try {
      final access = await _location.access();
      _diag = diagnostics.value.copyWith(access: access);
      final state = DeviceLocationState(
          locationEnabled: access != LocationAccess.serviceOff,
          permission: access.wire);

      var sentForOpen = false;
      while (true) {
        final batch = await _queue.oldest(_config.maxPointsPerBatch);
        if (batch.isEmpty) break;
        // One request per session: the oldest point's session goes first.
        final session = batch.first.$2.sessionId;
        final same = batch.where((e) => e.$2.sessionId == session).toList();
        try {
          await _repo().uploadPoints(session, [for (final e in same) e.$2],
              deviceState: session == _sessionId ? state : null);
        } on AppError catch (e) {
          if (e.statusCode == 404 || e.statusCode == 403) {
            // Not this user's session (or the role lost tracking): the
            // server will never take these points.
            await _queue.dropSession(session);
            continue;
          }
          if (e.statusCode == 400) {
            // A malformed batch would block the queue forever.
            await _queue.remove(same.map((e) => e.$1));
            continue;
          }
          rethrow;
        }
        await _queue.remove(same.map((e) => e.$1));
        if (session == _sessionId) sentForOpen = true;
      }

      final open = _sessionId;
      if (open != null && !sentForOpen) {
        await _repo().uploadPoints(open, const [], deviceState: state);
      }
      _failures = 0;
      _backoffUntil = null;
      _diag = diagnostics.value
          .copyWith(lastUploadAt: DateTime.now(), pending: await _queue.length);
      if (_sessionId == null && (await _queue.length) == 0) {
        _uploadTimer?.cancel();
        _uploadTimer = null;
      }
    } catch (_) {
      // Offline, throttled or a server error: keep everything, wait longer.
      _failures++;
      final seconds =
          min(600, _config.uploadIntervalSeconds * (1 << min(_failures, 4)));
      _backoffUntil = DateTime.now().add(Duration(seconds: seconds));
      _diag = diagnostics.value.copyWith(pending: await _queue.length);
    } finally {
      _flushing = false;
    }
  }

  /// Drop the wait after a failure (the network just came back).
  void retrySoon() {
    _backoffUntil = null;
    unawaited(flush());
  }

  Future<void> dispose() async {
    _disposed = true;
    _uploadTimer?.cancel();
    await _stopStream();
    diagnostics.dispose();
  }
}
