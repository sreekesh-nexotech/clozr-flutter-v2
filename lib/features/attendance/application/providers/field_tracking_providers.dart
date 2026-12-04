import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/api_config.dart';
import '../../../../core/network/network_providers.dart';
import '../../../auth/application/providers/auth_providers.dart';
import '../../domain/entities/field_tracking.dart';
import '../../domain/repositories/field_tracking_repository.dart';
import '../../infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import '../../infrastructure/location/location_service.dart';
import '../../infrastructure/location/point_queue.dart';
import '../../infrastructure/location/tracking_engine.dart';
import '../../infrastructure/notifications/checkout_reminder.dart';
import '../../infrastructure/repositories/field_tracking_api_repository.dart';
import '../tracking_hooks.dart';

/// DI seam: API-backed when a base URL is configured; otherwise Field Pulse is
/// off (the member reads as not tracked and check-in stays hidden).
final fieldTrackingRepositoryProvider =
    Provider<FieldTrackingRepository>((ref) {
  if (!ApiConfig.apiEnabled) return const FieldTrackingUnavailableRepository();
  return FieldTrackingApiRepository(
      FieldTrackingRemoteDataSource(ref.watch(apiServiceProvider)));
});

/// The org's working hours. Re-read per signed-in user.
final trackingContextProvider = FutureProvider<TrackingContext>((ref) {
  ref.watch(sessionControllerProvider.select((s) => s.user?.id));
  return ref.watch(fieldTrackingRepositoryProvider).context();
});

/// One day of the member's own attendance. Key: `YYYY-MM-DD`, or '' for the
/// org's today.
final myDayProvider =
    FutureProvider.autoDispose.family<DayDetail, String>((ref, date) {
  return ref
      .watch(fieldTrackingRepositoryProvider)
      .day(date.isEmpty ? null : date);
});

/// One month of the member's own attendance. Key: `YYYY-MM`.
final myMonthProvider =
    FutureProvider.autoDispose.family<MonthAttendance, String>((ref, month) {
  return ref
      .watch(fieldTrackingRepositoryProvider)
      .month(month.isEmpty ? null : month);
});

/// Refresh the day and month views after a check-in, check-out or visit.
void invalidateFieldTrackingViews(Ref ref) {
  ref.invalidate(myDayProvider);
  ref.invalidate(myMonthProvider);
}

// ── Team view (managers: `context.viewer.can_view_team`) ─────────────────────

/// Every visible tracked member for a day. Key: `YYYY-MM-DD`.
final rosterProvider =
    FutureProvider.autoDispose.family<Roster, String>((ref, date) {
  return ref.watch(fieldTrackingRepositoryProvider).roster(date);
});

/// A member's day as their manager sees it.
typedef MemberDayKey = ({String memberId, String date});

final memberDayProvider =
    FutureProvider.autoDispose.family<DayDetail, MemberDayKey>((ref, k) {
  return ref
      .watch(fieldTrackingRepositoryProvider)
      .memberDay(k.memberId, k.date);
});

/// A member's month (`YYYY-MM`) as their manager sees it.
typedef MemberMonthKey = ({String memberId, String month});

final memberMonthProvider = FutureProvider.autoDispose
    .family<MonthAttendance, MemberMonthKey>((ref, k) {
  return ref
      .watch(fieldTrackingRepositoryProvider)
      .memberMonth(k.memberId, k.month);
});

final locationServiceProvider =
    Provider<LocationService>((ref) => LocationService());

final pointQueueProvider = Provider<PointQueue>((ref) => PointQueue());

/// GPS recording + batched uploads. One per signed-in user.
final trackingEngineProvider = Provider<TrackingEngine>((ref) {
  ref.watch(sessionControllerProvider.select((s) => s.user?.id));
  final engine = TrackingEngine(() => ref.read(fieldTrackingRepositoryProvider),
      ref.watch(locationServiceProvider), ref.watch(pointQueueProvider));
  ref.onDispose(engine.dispose);
  return engine;
});

/// What the controller drives after a check-in / check-out. Tests override
/// this with [NoTrackingHooks].
final trackingHooksProvider =
    Provider<TrackingHooks>((ref) => ref.watch(trackingEngineProvider));

/// Field sites and pinned leads near the member, nearest first. Uses a fresh
/// GPS fix when one is at hand, else the server's last uploaded position.
/// Needs an open day session (the server answers 409 otherwise).
final nearbyPlacesProvider =
    FutureProvider.autoDispose<NearbyPlaces>((ref) async {
  final fix = await ref.read(locationServiceProvider).fixIfAvailable();
  return ref.watch(fieldTrackingRepositoryProvider).nearby(fix: fix);
});

/// The local "Still checked in" reminder.
final checkoutReminderProvider =
    Provider<CheckoutReminder>((ref) => CheckoutReminder());
