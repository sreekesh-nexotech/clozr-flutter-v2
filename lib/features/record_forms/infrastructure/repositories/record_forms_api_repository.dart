import '../../../../core/storage/app_cache.dart';
import '../../domain/entities/record_form.dart';
import '../../domain/repositories/record_forms_repository.dart';
import '../data_sources/remote/record_forms_remote_ds.dart';

/// API-backed Forms & Checklists. Unsaved answers live in the `crm_cache` Hive
/// box (cleared on logout, so no tenant data survives a session switch).
class RecordFormsApiRepository implements RecordFormsRepository {
  const RecordFormsApiRepository(this._remote);

  final RecordFormsRemoteDataSource _remote;

  static String _draftKey(String id) => 'record_form_draft:$id';

  @override
  Future<AvailableTemplates> available(RecordRef record, {String? kind}) =>
      _remote.available(record, kind: kind);

  @override
  Future<List<SubmissionSummary>> submissions(RecordRef record,
          {String? kind}) =>
      _remote.submissions(record, kind: kind);

  @override
  Future<SubmissionDetail> submission(String id, {String? viaCustomerId}) =>
      _remote.submission(id, viaCustomerId: viaCustomerId);

  @override
  Future<SubmissionDetail> start(String templateId, RecordRef record,
          {Map<String, dynamic>? answers}) =>
      _remote.start(templateId, record, answers: answers);

  @override
  Future<SubmissionDetail> saveAnswers(
      String id, Map<String, dynamic> answers, int rowVersion) async {
    final detail = await _remote.saveAnswers(id, answers, rowVersion);
    await clearLocalDraft(id);
    return detail;
  }

  @override
  Future<SubmissionDetail> submit(String id, {int? rowVersion}) async {
    final detail = await _remote.submit(id, rowVersion: rowVersion);
    await clearLocalDraft(id);
    return detail;
  }

  @override
  Future<SubmissionDetail> tick(String id, String fieldId,
          {required bool checked, String? note}) =>
      _remote.tick(id, fieldId, checked: checked, note: note);

  @override
  Future<SubmissionDetail> reopen(String id) => _remote.reopen(id);

  @override
  Future<SubmissionDetail> continueOnCustomer(String id, String customerId) =>
      _remote.continueOnCustomer(id, customerId);

  @override
  Future<void> delete(String id) async {
    await _remote.delete(id);
    await clearLocalDraft(id);
  }

  @override
  Future<SubmissionDetail> uploadFile(
    String id, {
    required String fieldId,
    required String path,
    required String name,
    void Function(double progress)? onProgress,
  }) =>
      _remote.uploadFile(id,
          fieldId: fieldId, path: path, name: name, onProgress: onProgress);

  @override
  Future<SubmissionDetail> removeFile(String id, String attachmentId) =>
      _remote.removeFile(id, attachmentId);

  @override
  Future<List<int>> pdf(String id, {String? viaCustomerId}) =>
      _remote.pdf(id, viaCustomerId: viaCustomerId);

  @override
  Map<String, dynamic>? localDraft(String id) {
    final cached = AppCache.get(AppCache.crmCache, _draftKey(id));
    final data = cached?.data;
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  @override
  Future<void> saveLocalDraft(String id, Map<String, dynamic> values) =>
      AppCache.put(AppCache.crmCache, _draftKey(id), values);

  @override
  Future<void> clearLocalDraft(String id) =>
      AppCache.remove(AppCache.crmCache, _draftKey(id));
}

/// Offline / demo builds (no API base URL): the feature has nothing to show.
class RecordFormsUnavailableRepository implements RecordFormsRepository {
  const RecordFormsUnavailableRepository();

  static Never _none() =>
      throw UnsupportedError('Forms & Checklists need the server.');

  @override
  Future<AvailableTemplates> available(RecordRef record,
          {String? kind}) async =>
      const AvailableTemplates();
  @override
  Future<List<SubmissionSummary>> submissions(RecordRef record,
          {String? kind}) async =>
      const [];
  @override
  Future<SubmissionDetail> submission(String id, {String? viaCustomerId}) =>
      _none();
  @override
  Future<SubmissionDetail> start(String templateId, RecordRef record,
          {Map<String, dynamic>? answers}) =>
      _none();
  @override
  Future<SubmissionDetail> saveAnswers(
          String id, Map<String, dynamic> answers, int rowVersion) =>
      _none();
  @override
  Future<SubmissionDetail> submit(String id, {int? rowVersion}) => _none();
  @override
  Future<SubmissionDetail> tick(String id, String fieldId,
          {required bool checked, String? note}) =>
      _none();
  @override
  Future<SubmissionDetail> reopen(String id) => _none();
  @override
  Future<SubmissionDetail> continueOnCustomer(String id, String customerId) =>
      _none();
  @override
  Future<void> delete(String id) => _none();
  @override
  Future<SubmissionDetail> uploadFile(
    String id, {
    required String fieldId,
    required String path,
    required String name,
    void Function(double progress)? onProgress,
  }) =>
      _none();
  @override
  Future<SubmissionDetail> removeFile(String id, String attachmentId) =>
      _none();
  @override
  Future<List<int>> pdf(String id, {String? viaCustomerId}) => _none();
  @override
  Map<String, dynamic>? localDraft(String id) => null;
  @override
  Future<void> saveLocalDraft(String id, Map<String, dynamic> values) async {}
  @override
  Future<void> clearLocalDraft(String id) async {}
}
