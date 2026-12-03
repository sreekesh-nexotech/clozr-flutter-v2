import 'dart:async';
import 'dart:io';

import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/features/attendance/domain/entities/field_tracking.dart';
import 'package:clozrapp/features/attendance/infrastructure/location/location_service.dart';
import 'package:clozrapp/features/attendance/infrastructure/location/point_queue.dart';
import 'package:clozrapp/features/attendance/infrastructure/location/tracking_engine.dart';
import 'package:clozrapp/features/attendance/infrastructure/repositories/field_tracking_api_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

/// GPS without a phone: [emit] pushes a fix into the tracking stream.
class _FakeLocation extends LocationService {
  _FakeLocation(this.accessValue);
  LocationAccess accessValue;
  final _ctrl = StreamController<LocationFix>.broadcast();
  int? lastInterval;

  void emit(LocationFix f) => _ctrl.add(f);

  @override
  Future<LocationAccess> access() async => accessValue;

  @override
  Stream<LocationFix> track(
      {required int intervalSeconds, required String notificationText}) {
    lastInterval = intervalSeconds;
    return _ctrl.stream;
  }
}

/// Records every upload; [fail] makes the next ones throw.
class _FakeRepo extends FieldTrackingUnavailableRepository {
  final uploads = <(String, List<TrackPoint>, DeviceLocationState?)>[];
  AppError? fail;

  @override
  Future<PointsResult> uploadPoints(String sessionId, List<TrackPoint> points,
      {DeviceLocationState? deviceState}) async {
    final f = fail;
    if (f != null) throw f;
    uploads.add((sessionId, points, deviceState));
    return (received: points.length, accepted: points.length, rejected: 0);
  }
}

TrackingStatus _status(String session) => TrackingStatus(
      trackingEnabled: true,
      openSession: TrackingSession(
          sessionId: session,
          localDate: '2026-11-13',
          checkedInAt: DateTime.utc(2026, 11, 13, 8)),
      config: const TrackingConfig(
          sampleIntervalSeconds: 30,
          uploadIntervalSeconds: 3600,
          maxPointsPerBatch: 2),
    );

LocationFix _fix(int minute) => LocationFix(
    lat: 10 + minute / 1000,
    lng: 76,
    accuracyM: 8,
    recordedAt: DateTime.utc(2026, 11, 13, 9, minute));

void main() {
  late Directory dir;
  late PointQueue queue;
  late _FakeRepo repo;
  late _FakeLocation location;
  late TrackingEngine engine;
  var box = 0;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('ft_points_test');
    Hive.init(dir.path);
  });

  tearDownAll(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  setUp(() {
    queue = PointQueue(boxName: 'ft_points_${box++}');
    repo = _FakeRepo();
    location = _FakeLocation(LocationAccess.whileInUse);
    engine = TrackingEngine(() => repo, location, queue);
  });

  tearDown(() => engine.dispose());

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 50));

  test('records fixes at the server interval and uploads oldest first in '
      'batches', () async {
    await engine.sessionStarted(_status('s-1'));
    expect(location.lastInterval, 30);
    for (final m in [3, 1, 2]) {
      location.emit(_fix(m));
      await settle();
    }
    expect(await queue.length, 3);

    await engine.flush();
    // max 2 per batch → two requests, oldest first.
    expect(repo.uploads.length, 2);
    expect(repo.uploads[0].$2.map((p) => p.fix.recordedAt.minute), [1, 2]);
    expect(repo.uploads[1].$2.map((p) => p.fix.recordedAt.minute), [3]);
    expect(repo.uploads.first.$3!.permission, 'while_in_use');
    expect(await queue.length, 0);
    expect(engine.diagnostics.value.pending, 0);
  });

  test('every point gets its own client id', () async {
    await engine.sessionStarted(_status('s-1'));
    location.emit(_fix(1));
    location.emit(_fix(2));
    await settle();
    await engine.flush();
    final ids = repo.uploads.expand((u) => u.$2).map((p) => p.clientPointId);
    expect(ids.toSet().length, 2);
  });

  test('an empty upload still reports the device state (Paused)', () async {
    location.accessValue = LocationAccess.serviceOff;
    await engine.sessionStarted(_status('s-1'));
    await settle();
    await engine.flush();
    expect(repo.uploads, isNotEmpty);
    final last = repo.uploads.last;
    expect(last.$2, isEmpty);
    expect(last.$3!.locationEnabled, isFalse);
    expect(last.$3!.permission, 'denied');
  });

  test('offline keeps the points; they go up once the network is back',
      () async {
    await engine.sessionStarted(_status('s-1'));
    location.emit(_fix(1));
    await settle();
    repo.fail = const AppError(
        type: AppErrorType.network, message: 'offline');
    await engine.flush();
    expect(await queue.length, 1);

    repo.fail = null;
    engine.retrySoon();
    await settle();
    expect(await queue.length, 0);
    expect(repo.uploads.expand((u) => u.$2).length, 1);
  });

  test("points of a session the server doesn't know are dropped", () async {
    await engine.sessionStarted(_status('s-1'));
    location.emit(_fix(1));
    await settle();
    repo.fail = const AppError(
        type: AppErrorType.notFound, message: 'nope', statusCode: 404);
    await engine.flush();
    expect(await queue.length, 0);
  });

  test('after check-out the stream stops and the backlog still uploads',
      () async {
    await engine.sessionStarted(_status('s-1'));
    location.emit(_fix(1));
    await settle();
    await engine.sessionEnded();
    await settle();
    expect(engine.running, isFalse);
    location.emit(_fix(2)); // ignored: no session
    await settle();
    expect(repo.uploads.expand((u) => u.$2).length, 1);
    expect(repo.uploads.single.$1, 's-1');
    expect(await queue.length, 0);
  });
}
