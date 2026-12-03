import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/api_config.dart';
import '../../../core/network/app_error.dart';
import '../../../core/network/network_providers.dart';
import '../../accounting/application/providers/accounting_providers.dart';
import '../domain/doc_scan.dart';
import '../infrastructure/doc_scan_remote_ds.dart';

/// Plan feature `document_scan` (on every plan).
const kDocumentScanFeature = 'document_scan';

final docScanRemoteProvider = Provider<DocScanRemoteDataSource>(
    (ref) => DocScanRemoteDataSource(ref.watch(apiServiceProvider)));

/// Whether the scan entry points are shown at all.
///
/// Off in mock mode (there is no server to read the document). Otherwise the
/// plan decides; an unknown plan (the features fetch failed) does not hide it
/// — the same fail-open rule as the rest of the plan gating, with the backend
/// enforcing the plan on every request regardless.
final documentScanAvailableProvider = Provider<bool>((ref) {
  if (!ApiConfig.apiEnabled) return false;
  final features = ref.watch(planFeaturesProvider).valueOrNull;
  return features == null || features.contains(kDocumentScanFeature);
});

/// The document types the org has turned on. Refetched each time the scan
/// sheet opens, so a type an admin just enabled on the web shows up.
final enabledDocTemplatesProvider =
    FutureProvider.autoDispose<List<DocTemplate>>(
        (ref) => ref.watch(docScanRemoteProvider).fetchEnabledTemplates());

/// Where a running scan stands.
enum ScanPhase { uploading, reading }

/// Thrown by [runDocumentScan] with a message that is ready to show.
class ScanFailure implements Exception {
  const ScanFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Thrown into a scan that was cancelled (the sheet closed mid-read).
class ScanCancelled implements Exception {
  const ScanCancelled();
}

const kScanPollInterval = Duration(seconds: 1);
const kScanTimeout = Duration(seconds: 45);
const kScanUnreadable = 'The document could not be read. Try a clearer photo.';

/// Uploads a document, then polls until the server has read it (usually
/// 3–8 s). The image is never kept server-side (§5.8.5); the result expires
/// after 15 minutes.
///
/// Returns the finished read. Throws [ScanFailure] with the reason when the
/// upload is refused, the read fails or it takes too long, and
/// [ScanCancelled] once [isCancelled] says the caller has gone away.
Future<ScanResult> runDocumentScan(
  DocScanRemoteDataSource remote, {
  required String templateKey,
  required ScanFile front,
  ScanFile? back,
  String password = '',
  required bool forUpdate,
  String? leadId,
  void Function(ScanPhase phase)? onPhase,
  bool Function()? isCancelled,
  Duration pollInterval = kScanPollInterval,
  Duration timeout = kScanTimeout,
}) async {
  void checkCancelled() {
    if (isCancelled?.call() ?? false) throw const ScanCancelled();
  }

  onPhase?.call(ScanPhase.uploading);
  final String scanId;
  try {
    scanId = await remote.startScan(
      templateKey: templateKey,
      front: front,
      back: back,
      password: password,
      forUpdate: forUpdate,
      leadId: leadId,
    );
  } on AppError catch (e) {
    checkCancelled();
    throw ScanFailure(_reason(e, 'Could not start the scan.'));
  }
  checkCancelled();

  onPhase?.call(ScanPhase.reading);
  final deadline = DateTime.now().add(timeout);
  while (true) {
    await Future<void>.delayed(pollInterval);
    checkCancelled();
    final ScanResult result;
    try {
      result = await remote.fetchScan(scanId);
    } on AppError catch (e) {
      checkCancelled();
      throw ScanFailure(_reason(e, 'Could not read the scan.'));
    }
    checkCancelled();
    if (result.status == ScanStatus.done) return result;
    if (result.status == ScanStatus.failed) {
      throw ScanFailure(result.error.isEmpty ? kScanUnreadable : result.error);
    }
    if (DateTime.now().isAfter(deadline)) {
      throw const ScanFailure(
          'Reading the document is taking too long. Try again in a moment.');
    }
  }
}

/// The server's own words when it gave any (a refused file, a type that is
/// not turned on), without a `field:` prefix; [fallback] otherwise.
String _reason(AppError e, String fallback) {
  final text = e.bareMessage.trim();
  return text.isEmpty ? fallback : text;
}
