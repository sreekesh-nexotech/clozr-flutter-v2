import '../domain/entities/field_tracking.dart';

/// Hooks the tracking engine (GPS stream + upload queue) hangs off. The
/// controller calls them after the server confirms a check-in or check-out,
/// and on every status read so the engine follows a session opened or closed
/// elsewhere (another phone, an admin, the auto check-out sweep).
abstract class TrackingHooks {
  Future<void> sessionStarted(TrackingStatus status);
  Future<void> sessionEnded();
}

class NoTrackingHooks implements TrackingHooks {
  const NoTrackingHooks();
  @override
  Future<void> sessionStarted(TrackingStatus status) async {}
  @override
  Future<void> sessionEnded() async {}
}
