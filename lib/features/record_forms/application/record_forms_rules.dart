import '../../../core/network/app_error.dart';
import '../../../core/utils/upload_rules.dart';
import '../domain/entities/record_form.dart';

/// Pure rules of the form filler (rulebook §9.19.11: form fields accept what a
/// custom field of the same type accepts). Widget state holds raw input values
/// — strings, a bool for yes/no, a string list for multiple choice — and these
/// turn them into the wire values the API stores.

const int kLongTextMax = 5000;
const int kTextMax = 255;

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _url = RegExp(r'^https?://\S+$');
final _phone = RegExp(r'^[0-9+()\-.\s]{6,}$');
final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _dateTime = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}');

/// Blank: null, an empty / whitespace string or an empty list.
bool isBlankValue(Object? v) =>
    v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);

/// The items that take an answer (instruction text does not).
Iterable<FormItem> answerableItems(FormSchemaDef schema) =>
    schema.items.where((i) => !i.isChecklistItem && !i.isInstruction);

/// Whether this app can fill every field of [detail] (a newer catalogue or an
/// unknown type → "Open on web" for those fields).
bool hasUnsupportedFields(SubmissionDetail detail) =>
    detail.schemaVersion > kSupportedFormSchemaVersion ||
    detail.schema.items.any((i) => !i.isChecklistItem && !i.isKnownType);

/// Required fields this app cannot fill — submitting is blocked only by these.
List<FormItem> unfillableRequired(SubmissionDetail detail) => [
      for (final i in answerableItems(detail.schema))
        if (i.required && !i.isKnownType) i
    ];

/// Raw input values from stored answers (numbers become strings for editing).
/// File fields are left out: their answer is a list of uploaded files, written
/// only by the files endpoints, so it never enters the typed values (nor the
/// on-device draft).
Map<String, dynamic> initialValues(
        FormSchemaDef schema, Map<String, dynamic> answers) =>
    {
      for (final i in answerableItems(schema))
        if (!i.isFile && answers[i.fieldId] != null)
          i.fieldId: answers[i.fieldId] is num
              ? '${answers[i.fieldId]}'
              : answers[i.fieldId],
    };

/// `(value, error)` for one raw input. A blank value is `null` (clears it).
(Object?, String?) toWireValue(FormItem item, Object? raw) {
  if (isBlankValue(raw)) return (null, null);
  final text = raw is String ? raw.trim() : '$raw';
  switch (item.type) {
    case 'boolean':
      return (raw == true || raw == 'true', null);
    case 'number':
      final n = num.tryParse(text);
      return n == null ? (null, 'Must be a numeric value.') : (n, null);
    case 'decimal':
      return num.tryParse(text) == null
          ? (null, 'Must be a numeric value.')
          : (text, null);
    case 'date':
      return _date.hasMatch(text)
          ? (text, null)
          : (null, 'Must be a date (YYYY-MM-DD).');
    case 'datetime':
      return _dateTime.hasMatch(text)
          ? (text, null)
          : (null, 'Must be a date and time.');
    case 'dropdown':
      return item.choices.contains(text)
          ? (text, null)
          : (null, 'Pick one of the options.');
    case 'multi_select':
      final list = raw is List ? [for (final v in raw) '$v'] : [text];
      return list.every(item.choices.contains)
          ? (list, null)
          : (null, 'Pick from the options.');
    case 'email':
      return _email.hasMatch(text)
          ? (text, null)
          : (null, 'Must be a valid email address.');
    case 'url':
      return _url.hasMatch(text)
          ? (text, null)
          : (null, 'Must be a valid URL (http:// or https://).');
    case 'phone':
      return _phone.hasMatch(text)
          ? (text, null)
          : (null, 'Enter a valid phone number.');
    case 'text':
      return text.length > kTextMax
          ? (null, 'Must be at most $kTextMax characters.')
          : (text, null);
    case 'textarea':
      return text.length > kLongTextMax
          ? (null, 'Must be at most $kLongTextMax characters.')
          : (text, null);
  }
  return (text, null);
}

bool _same(Object? a, Object? b) {
  if (isBlankValue(a) && isBlankValue(b)) return true;
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ('${a[i]}' != '${b[i]}') return false;
    }
    return true;
  }
  if (a is num || b is num) return num.tryParse('$a') == num.tryParse('$b');
  return '$a' == '$b';
}

/// The answers to PATCH: only the changed keys (`null` clears one) — the
/// server merges. [requireAll] also checks required fields (submit); a
/// required File field counts its uploaded files from [fileCounts]. File
/// fields are never part of the payload (the server refuses them there).
({Map<String, dynamic> payload, Map<String, String> errors}) answerPayload(
  FormSchemaDef schema,
  Map<String, dynamic> values,
  Map<String, dynamic> original, {
  bool requireAll = false,
  Map<String, int> fileCounts = const {},
}) {
  final payload = <String, dynamic>{};
  final errors = <String, String>{};
  for (final item in answerableItems(schema)) {
    if (!item.isKnownType) continue;
    if (item.isFile) {
      if (requireAll && item.required && (fileCounts[item.fieldId] ?? 0) == 0) {
        errors[item.fieldId] = 'This field is required.';
      }
      continue;
    }
    final raw = values[item.fieldId];
    if (requireAll && item.required && isBlankValue(raw)) {
      errors[item.fieldId] = 'This field is required.';
      continue;
    }
    final (wire, error) = toWireValue(item, raw);
    if (error != null) {
      errors[item.fieldId] = error;
      continue;
    }
    if (!_same(wire, original[item.fieldId])) payload[item.fieldId] = wire;
  }
  return (payload: payload, errors: errors);
}

/// Per-field messages of a refused write, keyed by field id. The server nests
/// them under `answers` (`answers.roof`); a tick's arrive at the top level.
/// A refused upload's `file` / `field_id` messages belong to [fileFieldId].
Map<String, String> answerFieldErrors(AppError e, {String? fileFieldId}) {
  final out = <String, String>{};
  for (final entry
      in (e.fieldErrors ?? const <String, List<String>>{}).entries) {
    if (entry.value.isEmpty) continue;
    var key =
        entry.key.startsWith('answers.') ? entry.key.substring(8) : entry.key;
    if (fileFieldId != null && (key == 'file' || key == 'field_id')) {
      key = fileFieldId;
    }
    out[key] = entry.value.first;
  }
  return out;
}

/// The sentence to show for a refused write, by the server's machine code.
String recordFormErrorMessage(AppError e, {String noun = 'form'}) {
  switch (e.code) {
    case 'STALE_VERSION':
      return 'Someone else changed this since you opened it. Reload to see their changes, then try again.';
    case 'LEAD_CONVERTED':
      return 'This lead has been converted, so its forms are read-only. Continue on the customer instead.';
    case 'SUBMISSION_LOCKED':
      return 'This $noun is locked. Reopen it to make changes.';
    case 'CHECKLIST_ALREADY_STARTED':
      return 'This is already started on this record.';
    case 'TEMPLATE_NOT_FOR_RECORD':
      return 'This template is not used on this kind of record.';
    case 'TEMPLATE_NOT_ACTIVE':
      return 'This template is no longer offered.';
    case 'CONTINUE_NOT_ALLOWED':
      return 'This draft cannot be continued on the customer.';
    case 'TOO_MANY_FILES':
      return 'This field already has its maximum number of files.';
    case 'STORAGE_UNAVAILABLE':
      return 'Could not store the file right now. Please try again.';
  }
  return e.bareMessage;
}

/// A list that 403s (plan feature off, no module) or 404s (a record the user
/// may not read — e.g. a project's customer outside their scope) is hidden,
/// not reported: it is a boundary, not a breakage.
bool hidesFeature(Object error) =>
    error is AppError &&
    (error.type == AppErrorType.forbidden ||
        error.type == AppErrorType.notFound);

String statusLabel(String status) => switch (status) {
      'draft' => 'Draft',
      'submitted' => 'Submitted',
      'completed' => 'Completed',
      'reopened' => 'Reopened',
      _ => status,
    };

// ── File fields (rulebook §9.19.2, v1.29) ─────────────────────────────────────

/// The extensions a File field accepting [accept] takes: its kinds'
/// extensions that the platform accepts at all ([kUploadExtensions]).
List<String> allowedExtensionsFor(List<String> accept) => [
      for (final kind in accept)
        for (final ext in kFileCategoryExtensions[kind] ?? const <String>[])
          if (kUploadExtensions.contains(ext)) ext
    ];

/// "Image, PDF" — the accepted kinds as the designer ticked them.
String acceptLabel(List<String> accept) =>
    [for (final k in accept) kFileCategoryLabels[k] ?? k].join(', ');

/// Why [fileName] ([size] bytes) cannot go into [item], which already holds
/// [currentCount] files ('' = it can). Checked on the device before any
/// upload; the server checks again (including the file's real contents).
String fileFieldProblem(FormItem item, String fileName, int size,
    {int currentCount = 0}) {
  if (currentCount >= item.maxFiles) {
    return 'This field takes at most ${item.maxFiles} '
        '${item.maxFiles == 1 ? 'file' : 'files'}.';
  }
  final ext = splitFileName(fileName).ext;
  if (!allowedExtensionsFor(item.accept).contains(ext)) {
    return 'Accepted here: ${acceptLabel(item.accept)}.';
  }
  return fileProblem(fileName, size);
}
