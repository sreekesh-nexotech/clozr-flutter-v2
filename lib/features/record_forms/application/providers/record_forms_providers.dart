import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/api_config.dart';
import '../../../../core/network/network_providers.dart';
import '../../domain/entities/record_form.dart';
import '../../domain/repositories/record_forms_repository.dart';
import '../../infrastructure/data_sources/remote/record_forms_remote_ds.dart';
import '../../infrastructure/repositories/record_forms_api_repository.dart';

/// DI seam: API-backed when a base URL is configured; otherwise the feature
/// shows nothing (there is no offline seed for forms).
final recordFormsRepositoryProvider = Provider<RecordFormsRepository>((ref) {
  if (!ApiConfig.apiEnabled) return const RecordFormsUnavailableRepository();
  return RecordFormsApiRepository(
      RecordFormsRemoteDataSource(ref.watch(apiServiceProvider)));
});

/// A record's forms or checklists. Key: `(record, kind)`.
final recordSubmissionsProvider = FutureProvider.autoDispose
    .family<List<SubmissionSummary>, (RecordRef, String)>((ref, key) {
  final (record, kind) = key;
  if (record.id.isEmpty) return Future.value(const []);
  return ref
      .watch(recordFormsRepositoryProvider)
      .submissions(record, kind: kind);
});

/// Active templates the record offers for "+ New form" / "+ Start checklist".
final availableRecordFormsProvider = FutureProvider.autoDispose
    .family<AvailableTemplates, (RecordRef, String)>((ref, key) {
  final (record, kind) = key;
  if (record.id.isEmpty) return Future.value(const AvailableTemplates());
  return ref.watch(recordFormsRepositoryProvider).available(record, kind: kind);
});

/// Refresh everything shown on record pages after a write (a customer page
/// lists its converted leads' forms too, so all record lists go).
void invalidateRecordForms(WidgetRef ref) {
  ref.invalidate(recordSubmissionsProvider);
  ref.invalidate(availableRecordFormsProvider);
}
