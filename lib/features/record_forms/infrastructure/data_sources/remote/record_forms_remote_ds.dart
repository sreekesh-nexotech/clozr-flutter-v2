import 'package:dio/dio.dart';

import '../../../../../core/network/api_endpoints.dart';
import '../../../../../core/network/api_service.dart';
import '../../../domain/entities/record_form.dart';

/// Remote Forms & Checklists (`/record-forms/`). HTTP + JSON → entity mapping
/// only. The mappers are static and lenient (a malformed row is skipped, a
/// missing field reads as its default) so they can be unit-tested on raw JSON.
class RecordFormsRemoteDataSource {
  const RecordFormsRemoteDataSource(this._api);

  final ApiService _api;

  static Map<String, dynamic> _record(RecordRef r) =>
      {'record_kind': r.kind, 'record_id': r.id};

  Future<AvailableTemplates> available(RecordRef record, {String? kind}) async {
    final body = await _api.get(ApiEndpoints.recordFormsAvailable,
        query: {..._record(record), if (kind != null) 'kind': kind},
        quiet: true);
    return mapAvailable(body);
  }

  Future<List<SubmissionSummary>> submissions(RecordRef record,
      {String? kind}) async {
    final body = await _api.getAllPages(ApiEndpoints.recordFormSubmissions,
        query: {..._record(record), if (kind != null) 'kind': kind},
        quiet: true);
    final rows = body is Map && body['results'] is List
        ? body['results'] as List
        : (body is List ? body : const []);
    return [
      for (final r in rows)
        if (r is Map)
          if (mapSummary(Map<String, dynamic>.from(r)) case final s?) s,
    ];
  }

  Future<SubmissionDetail> submission(String id,
          {String? viaCustomerId}) async =>
      _detail(await _api.get(ApiEndpoints.recordFormSubmission(id),
          query:
              viaCustomerId == null ? null : {'customer_id': viaCustomerId}));

  Future<SubmissionDetail> start(String templateId, RecordRef record,
          {Map<String, dynamic>? answers}) async =>
      _detail(await _api.post(ApiEndpoints.recordFormSubmissions, body: {
        'template_id': templateId,
        ..._record(record),
        if (answers != null) 'answers': answers,
      }));

  Future<SubmissionDetail> saveAnswers(
          String id, Map<String, dynamic> answers, int rowVersion) async =>
      _detail(await _api.patch(ApiEndpoints.recordFormSubmission(id),
          body: {'answers': answers, 'row_version': rowVersion}));

  Future<SubmissionDetail> submit(String id, {int? rowVersion}) async =>
      _detail(await _api.post(ApiEndpoints.recordFormAction(id, 'submit'),
          body: {if (rowVersion != null) 'row_version': rowVersion}));

  Future<SubmissionDetail> tick(String id, String fieldId,
          {required bool checked, String? note}) async =>
      _detail(await _api.post(ApiEndpoints.recordFormAction(id, 'tick'), body: {
        'field_id': fieldId,
        'checked': checked,
        if (note != null) 'note': note,
      }));

  Future<SubmissionDetail> reopen(String id) async =>
      _detail(await _api.post(ApiEndpoints.recordFormAction(id, 'reopen')));

  Future<SubmissionDetail> continueOnCustomer(
          String id, String customerId) async =>
      _detail(await _api.post(
          ApiEndpoints.recordFormAction(id, 'continue-on-customer'),
          query: {'customer_id': customerId}));

  Future<void> delete(String id) =>
      _api.delete(ApiEndpoints.recordFormSubmission(id));

  /// One file into a form's File field (multipart `field_id` + `file`).
  /// Runs in the background: the sheet shows its own progress and errors.
  Future<SubmissionDetail> uploadFile(
    String id, {
    required String fieldId,
    required String path,
    required String name,
    void Function(double progress)? onProgress,
  }) async =>
      _detail(await _api.postForm(
        ApiEndpoints.recordFormFiles(id),
        FormData.fromMap({
          'field_id': fieldId,
          'file': await MultipartFile.fromFile(path, filename: name),
        }),
        background: true,
        onSendProgress: onProgress == null
            ? null
            : (sent, total) => onProgress(total > 0 ? sent / total : 0),
      ));

  Future<SubmissionDetail> removeFile(String id, String attachmentId) async =>
      _detail(
          await _api.delete(ApiEndpoints.recordFormFile(id, attachmentId)));

  Future<List<int>> pdf(String id, {String? viaCustomerId}) async {
    final path = ApiEndpoints.recordFormAction(id, 'pdf');
    final (bytes, _) = await _api.getBytes(viaCustomerId == null
        ? path
        : '$path?customer_id=${Uri.encodeQueryComponent(viaCustomerId)}');
    return bytes;
  }

  static SubmissionDetail _detail(dynamic body) {
    final detail =
        body is Map ? mapDetail(Map<String, dynamic>.from(body)) : null;
    if (detail == null) {
      throw const FormatException('Unexpected response from the server.');
    }
    return detail;
  }

  // ── mappers ────────────────────────────────────────────────────────────────
  static int _int(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;
  static String _str(Object? v) => v is String ? v : '';
  static String _name(Object? ref) => ref is Map ? _str(ref['name']) : '';
  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v) : null;

  static FormSchemaDef mapSchema(Object? raw) {
    final sections = raw is Map && raw['sections'] is List
        ? raw['sections'] as List
        : const [];
    var index = 0;
    return FormSchemaDef(sections: [
      for (final s in sections)
        if (s is Map)
          FormSection(
            sectionId: _str(s['section_id']).isEmpty
                ? 'section_${++index}'
                : _str(s['section_id']),
            title: _str(s['title']),
            items: [
              for (final i
                  in (s['items'] is List ? s['items'] as List : const []))
                if (i is Map && _str(i['field_id']).isNotEmpty)
                  FormItem(
                    fieldId: _str(i['field_id']),
                    label: _str(i['label']),
                    helpText: _str(i['help_text']),
                    type: i['type'] is String ? i['type'] as String : null,
                    required: i['required'] == true,
                    choices: [
                      for (final c in (i['choices'] is List
                          ? i['choices'] as List
                          : const []))
                        '$c'
                    ],
                    decimalPlaces: i['decimal_places'] is num
                        ? (i['decimal_places'] as num).toInt()
                        : null,
                    note: i['note'] is String ? i['note'] as String : null,
                    accept: i['accept'] is List
                        ? [for (final a in i['accept'] as List) '$a']
                        : kDefaultFileAccept,
                    maxFiles: _int(i['max_files'], 1),
                  ),
            ],
          ),
    ]);
  }

  static AvailableTemplates mapAvailable(Object? body) {
    if (body is! Map) return const AvailableTemplates();
    final rows = body['results'] is List ? body['results'] as List : const [];
    return AvailableTemplates(
      canStart: body['can_start'] == true,
      templates: [
        for (final r in rows)
          if (r is Map && _str(r['template_id']).isNotEmpty)
            AvailableTemplate(
              templateId: _str(r['template_id']),
              kind: _str(r['kind']),
              name: _str(r['name']),
              description: _str(r['description']),
              allowMultiple: r['allow_multiple'] != false,
              alreadyStartedId: r['already_started'] is String
                  ? r['already_started'] as String
                  : null,
              canStart: r['can_start'] == true,
            ),
      ],
    );
  }

  static SubmissionSummary? mapSummary(Map<String, dynamic> r) {
    final id = _str(r['submission_id']);
    if (id.isEmpty) return null;
    final template = r['template'] is Map ? r['template'] as Map : const {};
    final version =
        r['template_version'] is Map ? r['template_version'] as Map : const {};
    final progress = r['progress'] is Map ? r['progress'] as Map : const {};
    return SubmissionSummary(
      submissionId: id,
      kind: _str(r['kind']),
      number: r['number'] is String && (r['number'] as String).isNotEmpty
          ? r['number'] as String
          : null,
      title: _str(r['title']),
      status: _str(r['status']),
      recordKind: _str(r['record_kind']),
      recordId: _str(r['record_id']),
      templateName: _str(template['name']),
      versionNo: _int(version['version_no'], 1),
      schemaVersion: _int(version['schema_version'], 1),
      rowVersion: _int(r['row_version'], 1),
      progressDone: _int(progress['done']),
      progressTotal: _int(progress['total']),
      fromLead: r['from_lead'] == true,
      canUpdate: r['can_update'] == true,
      canContinueOnCustomer: r['can_continue_on_customer'] == true,
      createdBy: _name(r['created_by']),
      submittedBy: _name(r['submitted_by']),
      submittedAt: _date(r['submitted_at']),
      updatedAt: _date(r['updated_at']),
    );
  }

  static Map<String, FormFile> mapFiles(Object? raw) {
    if (raw is! Map) return const {};
    final out = <String, FormFile>{};
    for (final e in raw.entries) {
      final f = e.value;
      if (f is! Map) continue;
      final id = _str(f['attachment_id']).isEmpty
          ? '${e.key}'
          : _str(f['attachment_id']);
      out[id] = FormFile(
        attachmentId: id,
        fieldId: _str(f['field_id']),
        name: _str(f['name']),
        mimeType: _str(f['mime_type']),
        sizeBytes: _int(f['size_bytes']),
        isImage: f['is_image'] == true,
        url: _str(f['url']),
      );
    }
    return out;
  }

  static SubmissionDetail? mapDetail(Map<String, dynamic> r) {
    final s = mapSummary(r);
    if (s == null) return null;
    final rawAnswers = r['answers'] is Map
        ? Map<String, dynamic>.from(r['answers'] as Map)
        : <String, dynamic>{};
    final ticks = <String, ChecklistTick>{};
    if (s.isChecklist) {
      for (final e in rawAnswers.entries) {
        final t = e.value;
        if (t is Map) {
          ticks[e.key] = ChecklistTick(
            checked: t['checked'] == true,
            note: _str(t['note']),
            by: t['by'] is String ? t['by'] as String : null,
            at: t['at'] is String ? t['at'] as String : null,
          );
        }
      }
    }
    final record = r['record'] is Map ? r['record'] as Map : const {};
    final users = r['users'] is Map ? r['users'] as Map : const {};
    return SubmissionDetail(
      submissionId: s.submissionId,
      kind: s.kind,
      number: s.number,
      title: s.title,
      status: s.status,
      recordKind: s.recordKind,
      recordId: s.recordId,
      templateName: s.templateName,
      versionNo: s.versionNo,
      schemaVersion: s.schemaVersion,
      rowVersion: s.rowVersion,
      progressDone: s.progressDone,
      progressTotal: s.progressTotal,
      fromLead: s.fromLead,
      canUpdate: s.canUpdate,
      canContinueOnCustomer: s.canContinueOnCustomer,
      createdBy: s.createdBy,
      submittedBy: s.submittedBy,
      submittedAt: s.submittedAt,
      updatedAt: s.updatedAt,
      schema: mapSchema(r['schema']),
      answers: s.isChecklist ? const {} : rawAnswers,
      ticks: ticks,
      userNames: {for (final e in users.entries) '${e.key}': '${e.value}'},
      canReopen: r['can_reopen'] == true,
      canDelete: r['can_delete'] == true,
      recordLabel: _str(record['label']),
      recordReference: _str(record['reference']),
      files: s.isChecklist ? const {} : mapFiles(r['files']),
    );
  }
}
