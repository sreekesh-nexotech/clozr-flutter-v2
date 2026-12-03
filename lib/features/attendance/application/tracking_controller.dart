import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/providers/auth_providers.dart';
import '../domain/entities/field_tracking.dart';
import '../domain/repositories/field_tracking_repository.dart';
import 'providers/field_tracking_providers.dart';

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

/// Replaced by the real engine once location packages are wired in.
final trackingHooksProvider =
    Provider<TrackingHooks>((ref) => const NoTrackingHooks());

/// The member's live Field Pulse state: whether they are tracked, the open
/// day session, the open place visit, and the server's window and config.
///
/// Writes throw `AppError`; the state only changes once the server agrees.
class TrackingController extends StateNotifier<AsyncValue<TrackingStatus>> {
  TrackingController(this._repo, this._hooks, this._onChanged)
      : super(const AsyncLoading()) {
    refresh();
  }

  final FieldTrackingRepository _repo;
  final TrackingHooks _hooks;
  final void Function() _onChanged;

  TrackingStatus? get current => state.valueOrNull;

  /// Re-reads `me/status/` (app start, resume, pull-to-refresh). A failure
  /// keeps the last known state rather than blanking the screen.
  Future<void> refresh() async {
    try {
      final s = await _repo.status();
      if (!mounted) return;
      state = AsyncData(s);
      await _follow(s);
    } catch (e, st) {
      if (!mounted) return;
      if (state.hasValue) return;
      state = AsyncError(e, st);
    }
  }

  Future<void> _follow(TrackingStatus s) async {
    if (s.trackingEnabled && s.openSession != null) {
      await _hooks.sessionStarted(s);
    } else {
      await _hooks.sessionEnded();
    }
  }

  Future<TrackingSession> checkIn(LocationFix fix) async {
    final session = await _repo.checkIn(fix);
    final base = current ?? const TrackingStatus(trackingEnabled: true);
    final next = base.copyWith(openSession: session, clearVisit: true);
    if (mounted) state = AsyncData(next);
    await _hooks.sessionStarted(next);
    _onChanged();
    return session;
  }

  /// Check-out also closes any open place visit on the server. The engine
  /// flushes queued points before it stops (late points are accepted).
  Future<TrackingSession> checkOut([LocationFix? fix]) async {
    final session = await _repo.checkOut(fix);
    final base = current;
    if (mounted && base != null) {
      state = AsyncData(base.copyWith(clearSession: true, clearVisit: true));
    }
    await _hooks.sessionEnded();
    _onChanged();
    return session;
  }

  Future<Visit> visitCheckIn(LocationFix fix,
      {String? siteId, String? leadId}) async {
    final visit =
        await _repo.visitCheckIn(fix, siteId: siteId, leadId: leadId);
    final base = current;
    if (mounted && base != null) state = AsyncData(base.copyWith(openVisit: visit));
    _onChanged();
    return visit;
  }

  Future<Visit> visitCheckOut([LocationFix? fix]) async {
    final visit = await _repo.visitCheckOut(fix);
    final base = current;
    if (mounted && base != null) state = AsyncData(base.copyWith(clearVisit: true));
    _onChanged();
    return visit;
  }
}

/// Starts fresh for each signed-in user.
final trackingControllerProvider = StateNotifierProvider<TrackingController,
    AsyncValue<TrackingStatus>>((ref) {
  ref.watch(sessionControllerProvider.select((s) => s.user?.id));
  return TrackingController(
    ref.watch(fieldTrackingRepositoryProvider),
    ref.watch(trackingHooksProvider),
    () => invalidateFieldTrackingViews(ref),
  );
});
