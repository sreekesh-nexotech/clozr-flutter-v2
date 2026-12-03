import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/api_config.dart';
import '../../../../core/network/network_providers.dart';
import '../../../auth/application/providers/auth_providers.dart';
import '../../domain/entities/field_tracking.dart';
import '../../domain/repositories/field_tracking_repository.dart';
import '../../infrastructure/data_sources/remote/field_tracking_remote_ds.dart';
import '../../infrastructure/repositories/field_tracking_api_repository.dart';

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
