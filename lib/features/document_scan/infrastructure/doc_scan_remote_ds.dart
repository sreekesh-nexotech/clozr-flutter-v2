import 'package:dio/dio.dart';

import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_service.dart';
import '../../../core/network/app_error.dart';
import '../domain/doc_scan.dart';

/// Document scan endpoints (rulebook §5.8) — `/api/v1/doc-scan/`.
///
/// Every call is quiet: the scan sheet shows its own failures in place, so the
/// shell's catch-all toast has nothing to add.
class DocScanRemoteDataSource {
  DocScanRemoteDataSource(this._api);
  final ApiService _api;

  /// A 10 MB photo on a slow connection outlasts the default 30 s window
  /// (the webapp allows the same two minutes).
  static const _uploadTimeout = Duration(seconds: 120);

  /// `GET templates/?enabled=true` — the document types this org has turned
  /// on, for the scan sheet's type picker.
  Future<List<DocTemplate>> fetchEnabledTemplates() async {
    final body = await _api.get(ApiEndpoints.docScanTemplates,
        query: {'enabled': 'true'}, quiet: true);
    final rows = body is Map ? body['results'] : body;
    return [
      if (rows is List)
        for (final r in rows)
          if (DocTemplate.fromJson(r) case final t?) t,
    ];
  }

  /// `POST scans/` (multipart) — uploads the page(s) and queues the read.
  /// Returns the scan id to poll.
  Future<String> startScan({
    required String templateKey,
    required ScanFile front,
    ScanFile? back,
    String password = '',
    required bool forUpdate,
    String? leadId,
  }) async {
    final form = FormData.fromMap({
      'template_key': templateKey,
      'purpose': forUpdate ? 'update' : 'create',
      'front': await MultipartFile.fromFile(front.path, filename: front.name),
      if (back != null)
        'back': await MultipartFile.fromFile(back.path, filename: back.name),
      if (password.isNotEmpty) 'password': password,
      if (forUpdate && leadId != null && leadId.isNotEmpty) 'lead_id': leadId,
    });
    final body = await _api.postForm(ApiEndpoints.docScans, form,
        timeout: _uploadTimeout, quiet: true);
    final id = body is Map ? body['scan_id'] : null;
    if (id is! String || id.isEmpty) {
      throw const AppError(
          type: AppErrorType.unknown,
          message: 'Unexpected response while starting the scan.');
    }
    return id;
  }

  /// `GET scans/{id}/` — the read so far; poll until done or failed.
  Future<ScanResult> fetchScan(String scanId) async {
    final body = await _api.get(ApiEndpoints.docScan(scanId), quiet: true);
    final result = ScanResult.fromJson(body);
    if (result == null) {
      throw const AppError(
          type: AppErrorType.unknown,
          message: 'Unexpected response while reading the scan.');
    }
    return result;
  }
}
