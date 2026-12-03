/// Document scan (rulebook §5.8) — fill or update a lead from a scanned
/// document. Wire contract: backend `docs/working/document-scan.md`; the
/// webapp twin is `features/documentScan`.
library;

/// The prefix a custom-field target carries (`custom_fields.<field_name>`) —
/// the same key the lead form uses for that field.
const kScanCustomPrefix = 'custom_fields.';

/// One document type the org has turned on (PAN card, an electricity bill, …).
class DocTemplate {
  const DocTemplate({
    required this.key,
    required this.name,
    this.description = '',
    this.needsBack = false,
  });

  final String key;
  final String name;
  final String description;

  /// The template reads a back side too (`pages: ["front", "back"]`).
  final bool needsBack;

  static DocTemplate? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final key = '${raw['key'] ?? ''}'.trim();
    final name = '${raw['name'] ?? ''}'.trim();
    if (key.isEmpty) return null;
    final pages = raw['pages'];
    return DocTemplate(
      key: key,
      name: name.isEmpty ? key : name,
      description: '${raw['description'] ?? ''}'.trim(),
      needsBack: pages is List && pages.contains('back'),
    );
  }
}

/// One value read from the document, already routed to a lead field.
class ScannedField {
  const ScannedField({
    required this.target,
    required this.label,
    required this.value,
    this.lowConfidence = false,
  });

  /// Lead field it fills: a core name or `custom_fields.<name>`.
  final String target;

  /// The lead field's label (falls back to the document's own label).
  final String label;
  final String value;

  /// The reader was unsure of this value — flag it for the person to check.
  final bool lowConfidence;

  bool get isCustom => target.startsWith(kScanCustomPrefix);
  String get customKey => target.substring(kScanCustomPrefix.length);
}

enum ScanStatus { queued, running, done, failed }

/// `GET /doc-scan/scans/{id}/`.
class ScanResult {
  const ScanResult({
    required this.status,
    this.templateKey = '',
    this.templateName = '',
    this.fields = const [],
    this.unmapped = const [],
    this.notFound = const [],
    this.warnings = const [],
    this.error = '',
  });

  final ScanStatus status;
  final String templateKey;
  final String templateName;
  final List<ScannedField> fields;

  /// Read but not set up to import (labels only).
  final List<String> unmapped;

  /// Mapped but not found on the document (labels).
  final List<String> notFound;
  final List<String> warnings;
  final String error;

  static List<String> _strings(Object? raw) => [
        if (raw is List)
          for (final v in raw)
            if ('$v'.trim().isNotEmpty) '$v',
      ];

  /// Null when the body is not a scan (unknown status included) — the caller
  /// reports that as a failed read rather than guessing.
  static ScanResult? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final status = switch ('${raw['status']}') {
      'queued' => ScanStatus.queued,
      'running' => ScanStatus.running,
      'done' => ScanStatus.done,
      'failed' => ScanStatus.failed,
      _ => null,
    };
    if (status == null) return null;
    final template = raw['template'];
    final fields = <ScannedField>[];
    if (raw['fields'] is List) {
      for (final f in raw['fields'] as List) {
        if (f is! Map) continue;
        final target = '${f['target'] ?? ''}'.trim();
        final value = f['value'] == null ? '' : '${f['value']}';
        if (target.isEmpty || value.trim().isEmpty) continue;
        final targetLabel = '${f['target_label'] ?? ''}'.trim();
        final label = '${f['label'] ?? ''}'.trim();
        fields.add(ScannedField(
          target: target,
          label: targetLabel.isNotEmpty
              ? targetLabel
              : (label.isNotEmpty ? label : target),
          value: value,
          lowConfidence: f['low_confidence'] == true,
        ));
      }
    }
    return ScanResult(
      status: status,
      templateKey: template is Map ? '${template['key'] ?? ''}' : '',
      templateName: template is Map ? '${template['name'] ?? ''}' : '',
      fields: fields,
      unmapped: _strings(raw['unmapped']),
      notFound: _strings(raw['not_found']),
      warnings: _strings(raw['warnings']),
      error: '${raw['error'] ?? ''}'.trim(),
    );
  }
}

/// What a finished scan hands to the lead form / compare screen.
class ScanOutcome {
  const ScanOutcome({required this.result, required this.consent});
  final ScanResult result;

  /// The consent box was ticked in the scan sheet (§5.1.5 / §5.8.9).
  final bool consent;
}

/// A picked page of the document, ready to upload.
class ScanFile {
  const ScanFile({required this.path, required this.name, required this.size});
  final String path;
  final String name;
  final int size;

  bool get isPdf => name.toLowerCase().endsWith('.pdf');
}

/// What the scan upload accepts (backend: JPEG, PNG, WebP or PDF, max 10 MB).
const kScanExtensions = ['jpg', 'jpeg', 'png', 'webp', 'pdf'];
const kScanMaxBytes = 10 * 1024 * 1024;

/// Why a picked file cannot be scanned ('' = it can).
String scanFileProblem(String name, int size) {
  final dot = name.lastIndexOf('.');
  final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  if (!kScanExtensions.contains(ext)) {
    return 'Choose a JPG, PNG or WebP photo, or a PDF.';
  }
  if (size == 0) return 'This file is empty.';
  if (size > kScanMaxBytes) return 'The file is larger than 10 MB.';
  return '';
}
