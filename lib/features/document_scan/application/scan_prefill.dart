import '../domain/doc_scan.dart';

/// The add-lead form keeps the person's name in one "Lead Name" input (split
/// into first / last on save).
const kScanNameField = 'lead_name';

const _nameTargets = {'first_name', 'last_name', 'lead_name'};

/// Lead contact-number fields. A scan hands these back as bare national
/// digits; the app stores them with the dial code.
const _phoneTargets = {'mobile_no', 'phone', 'whatsapp_no'};

/// A scan routed into the add-lead form (rulebook §5.8.6).
class AddFormPrefill {
  const AddFormPrefill({
    required this.values,
    required this.extraStandard,
    required this.extraCustom,
    required this.lowConfidence,
  });

  /// Values for inputs the form shows, keyed by form field name
  /// (`custom_fields.x` for a custom field).
  final Map<String, String> values;

  /// Scanned values for lead fields the form does not show — still sent on
  /// save. [extraCustom] is keyed by the bare custom field name.
  final Map<String, String> extraStandard;
  final Map<String, String> extraCustom;

  /// Form field names (and extra targets) whose value was hard to read.
  final Set<String> lowConfidence;
}

/// Routes a scan's fields into the add-lead form. When the form has the single
/// Lead Name input, first / last name fold into it; anything the form does not
/// show rides along as extras.
AddFormPrefill toAddFormPrefill(
    List<ScannedField> fields, Set<String> formFieldNames) {
  final values = <String, String>{};
  final extraStandard = <String, String>{};
  final extraCustom = <String, String>{};
  final low = <String>{};

  final foldName = formFieldNames.contains(kScanNameField);
  if (foldName) {
    ScannedField? of(String target) =>
        fields.where((f) => f.target == target).firstOrNull;
    final first = of('first_name');
    final last = of('last_name');
    final whole = of('lead_name');
    final parts = [
      for (final f in [first, last])
        if (f != null && f.value.trim().isNotEmpty) f.value.trim(),
    ];
    final name = parts.isNotEmpty ? parts.join(' ') : whole?.value.trim();
    if (name != null && name.isNotEmpty) {
      values[kScanNameField] = name;
      if ([first, last, whole].any((f) => f?.lowConfidence ?? false)) {
        low.add(kScanNameField);
      }
    }
  }

  for (final f in fields) {
    if (foldName && _nameTargets.contains(f.target)) continue;
    if (formFieldNames.contains(f.target)) {
      values[f.target] = f.value;
    } else if (f.isCustom) {
      extraCustom[f.customKey] = f.value;
    } else {
      extraStandard[f.target] = _wireValue(f.target, f.value);
    }
    if (f.lowConfidence) low.add(f.target);
  }
  return AddFormPrefill(
    values: values,
    extraStandard: extraStandard,
    extraCustom: extraCustom,
    lowConfidence: low,
  );
}

/// One line of the "Read from …" summary on the add-lead form.
class ScanSummaryItem {
  const ScanSummaryItem({
    required this.label,
    required this.value,
    required this.low,
    required this.shown,
  });
  final String label;
  final String value;

  /// Hard to read — check it.
  final bool low;

  /// False when the form has no input for it (saved with the lead anyway).
  final bool shown;
}

/// The summary lines for a scan applied to the add-lead form: what went into
/// an input ([applied], the form field names actually filled), then what the
/// form has no input for. [labelFor] gives a form field's own label.
List<ScanSummaryItem> scanSummaryItems(
  List<ScannedField> fields,
  AddFormPrefill prefill,
  Set<String> applied,
  String Function(String formField) labelFor,
) {
  String scanLabel(String target) =>
      fields.where((f) => f.target == target).firstOrNull?.label ?? target;
  return [
    for (final e in prefill.values.entries)
      if (applied.contains(e.key))
        ScanSummaryItem(
          label: labelFor(e.key),
          value: e.value,
          low: prefill.lowConfidence.contains(e.key),
          shown: true,
        ),
    for (final e in prefill.extraStandard.entries)
      ScanSummaryItem(
        label: scanLabel(e.key),
        value: e.value,
        low: prefill.lowConfidence.contains(e.key),
        shown: false,
      ),
    for (final e in prefill.extraCustom.entries)
      ScanSummaryItem(
        label: scanLabel('$kScanCustomPrefix${e.key}'),
        value: e.value,
        low: prefill.lowConfidence.contains('$kScanCustomPrefix${e.key}'),
        shown: false,
      ),
  ];
}

/// One current-vs-scanned row of the update confirmation (§5.8.7).
class ScanDiffRow {
  const ScanDiffRow({
    required this.target,
    required this.label,
    required this.current,
    required this.scanned,
    required this.lowConfidence,
    required this.defaultChecked,
    this.known = true,
  });
  final String target;
  final String label;
  final String current;
  final String scanned;
  final bool lowConfidence;

  /// False when the record this screen holds does not carry the field at all
  /// (the org's lead layout hides it), so its current value cannot be shown —
  /// which is not the same as the lead having none.
  final bool known;

  /// Pre-ticked: the lead has no value yet, or the scan differs and was read
  /// clearly. A hard-to-read value never starts ticked over a field whose
  /// current value cannot be seen.
  final bool defaultChecked;
}

String _asText(Object? value) {
  if (value == null) return '';
  if (value is Map) {
    return '${value['name'] ?? value['label'] ?? value['value'] ?? ''}';
  }
  return '$value';
}

String _norm(String s) =>
    s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

String _digits(String s) => s.replaceAll(RegExp(r'\D'), '');

/// Whether the lead already holds the scanned value. Phone numbers compare on
/// their last ten digits, so `+91 98470 00000` matches a scanned `9847000000`.
bool _sameValue(String target, String current, String scanned) {
  if (_phoneTargets.contains(target)) {
    final a = _digits(current);
    final b = _digits(scanned);
    if (a.length >= 10 && b.length >= 10) {
      return a.substring(a.length - 10) == b.substring(b.length - 10);
    }
  }
  return _norm(current) == _norm(scanned);
}

/// The value as the lead API stores it: a bare ten-digit Indian number gets
/// its dial code, like every phone the app writes; everything else is as read.
String _wireValue(String target, String scanned) {
  if (_phoneTargets.contains(target) &&
      RegExp(r'^\d{10}$').hasMatch(scanned.trim())) {
    return '+91${scanned.trim()}';
  }
  return scanned;
}

/// Current-vs-scanned rows for confirming an update. [row] is the lead's raw
/// record (its `custom_fields` map included). Values that already match are
/// left out — there is nothing to confirm.
///
/// The record only carries the fields the org's lead layout shows. A target
/// it does not carry comes back as not [ScanDiffRow.known]; first / last name
/// are the exception, read from the lead's name when the parts are hidden.
List<ScanDiffRow> toDiffRows(
    List<ScannedField> fields, Map<String, dynamic> row) {
  final custom = row['custom_fields'] is Map
      ? row['custom_fields'] as Map
      : const <dynamic, dynamic>{};
  final rows = <ScanDiffRow>[];
  for (final f in fields) {
    final (known, value) = _currentOf(f, row, custom);
    final current = _asText(value);
    if (known && _sameValue(f.target, current, f.value)) continue;
    rows.add(ScanDiffRow(
      target: f.target,
      label: f.label,
      current: current,
      scanned: f.value,
      lowConfidence: f.lowConfidence,
      known: known,
      defaultChecked:
          known ? current.trim().isEmpty || !f.lowConfidence : !f.lowConfidence,
    ));
  }
  return rows;
}

/// The lead's current value for a scanned field, and whether the record
/// carries it at all.
(bool known, Object? value) _currentOf(
    ScannedField f, Map<String, dynamic> row, Map<dynamic, dynamic> custom) {
  if (f.isCustom) {
    return custom.containsKey(f.customKey)
        ? (true, custom[f.customKey])
        : (false, null);
  }
  if (row.containsKey(f.target)) return (true, row[f.target]);
  // The name is stored in parts but shown as one "Lead Name": split it the
  // way the app does everywhere else (first word, then the rest).
  if ((f.target == 'first_name' || f.target == 'last_name') &&
      row['lead_name'] is String) {
    final name = (row['lead_name'] as String).trim();
    final space = name.indexOf(' ');
    final first = space > 0 ? name.substring(0, space) : name;
    final last = space > 0 ? name.substring(space + 1).trim() : '';
    return (true, f.target == 'first_name' ? first : last);
  }
  return (false, null);
}

/// One PATCH body from the ticked rows: core fields top-level, custom ones
/// under `custom_fields` on top of the lead's stored custom values (so nothing
/// the scan did not touch is dropped), plus the scan marker keys.
Map<String, dynamic> toUpdatePatch(
  List<ScanDiffRow> rows,
  Set<String> ticked,
  Map<String, dynamic> row, {
  required String templateKey,
  required bool consent,
}) {
  final body = <String, dynamic>{};
  final custom = <String, dynamic>{};
  for (final r in rows) {
    if (!ticked.contains(r.target)) continue;
    if (r.target.startsWith(kScanCustomPrefix)) {
      custom[r.target.substring(kScanCustomPrefix.length)] = r.scanned;
    } else {
      body[r.target] = _wireValue(r.target, r.scanned);
    }
  }
  if (custom.isNotEmpty) {
    body['custom_fields'] = {
      if (row['custom_fields'] is Map)
        ...Map<String, dynamic>.from(row['custom_fields'] as Map),
      ...custom,
    };
  }
  if (body.isEmpty) return body;
  return {...body, ...scanMarkerKeys(templateKey, consent)};
}

/// The optional keys that let the server log the scan on the lead's activity
/// and stamp consent (§5.8.9). Ignored by the server when the key is unknown.
Map<String, dynamic> scanMarkerKeys(String templateKey, bool consent) => {
      if (templateKey.isNotEmpty) 'scan_source': templateKey,
      if (templateKey.isNotEmpty && consent) 'scan_consent': true,
    };

/// The server's generic "some values were hard to read" sentence — dropped
/// where the screen lists the hard-to-read values itself.
bool isGenericLowConfidenceWarning(String warning) =>
    warning.startsWith('Some values were hard to read');
