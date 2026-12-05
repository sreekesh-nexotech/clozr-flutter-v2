import '../entities/record_form.dart';

/// Forms & Checklists on a record (rulebook §9.19) — fill only; design is web.
///
/// Every method throws `AppError` on failure (the app-wide convention).
abstract class RecordFormsRepository {
  Future<AvailableTemplates> available(RecordRef record, {String? kind});

  /// A record's forms / checklists; a customer's list also carries its
  /// converted leads' forms, read-only (`fromLead`).
  Future<List<SubmissionSummary>> submissions(RecordRef record, {String? kind});

  /// [viaCustomerId]: read a converted lead's form through its customer.
  Future<SubmissionDetail> submission(String id, {String? viaCustomerId});

  Future<SubmissionDetail> start(String templateId, RecordRef record,
      {Map<String, dynamic>? answers});

  /// PATCH merge (an explicit null clears), optimistic on [rowVersion].
  Future<SubmissionDetail> saveAnswers(
      String id, Map<String, dynamic> answers, int rowVersion);

  Future<SubmissionDetail> submit(String id, {int? rowVersion});

  Future<SubmissionDetail> tick(String id, String fieldId,
      {required bool checked, String? note});

  Future<SubmissionDetail> reopen(String id);

  Future<SubmissionDetail> continueOnCustomer(String id, String customerId);

  Future<void> delete(String id);

  /// Adds one file to a form's File field; the server returns the form with
  /// a new row version. Never touches the unsaved local draft.
  Future<SubmissionDetail> uploadFile(
    String id, {
    required String fieldId,
    required String path,
    required String name,
    void Function(double progress)? onProgress,
  });

  Future<SubmissionDetail> removeFile(String id, String attachmentId);

  /// The on-demand PDF bytes.
  Future<List<int>> pdf(String id, {String? viaCustomerId});

  /// Unsaved answers kept on the device between visits (cleared on save).
  Map<String, dynamic>? localDraft(String id);
  Future<void> saveLocalDraft(String id, Map<String, dynamic> values);
  Future<void> clearLocalDraft(String id);
}
