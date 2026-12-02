import 'package:equatable/equatable.dart';

/// One column of an org-configured layout, as any module's
/// `GET /<module>/schema/?view_type=…` reports it.
///
/// The Org View Settings engine serves the same shape for every module, so the
/// same parser drives Leads and Quotes (and whatever comes next).
///
/// [name] is the payload key the column reads from — a built-in field
/// (`lead_value`) or a custom field (`custom_fields.budget`). [label] is the
/// org's own header for it: an admin's `label_override` already applied
/// server-side, so it is what the user should see.
class ViewColumn extends Equatable {
  const ViewColumn({
    required this.name,
    required this.label,
    required this.order,
    this.type = '',
    this.isCustom = false,
    this.isFixed = false,
    this.inFields = false,
    this.relatedModel = '',
    this.choices = const [],
    this.isRequired = false,
    this.customType = '',
  });

  final String name;
  final String label;

  /// Server-assigned sort position. Gaps are expected; only the relative order
  /// is meaningful.
  final int order;

  /// Field type (`text`, `number`, `date`, `boolean`, `dropdown`, …), used to
  /// format the value. Empty for columns the schema sends without `field_info`
  /// (system-managed ones like `lead_score` and `created_at`).
  final String type;

  /// True for `custom_fields.<slug>` columns — their value lives in the row's
  /// `custom_fields` object rather than a top-level key.
  final bool isCustom;

  /// A protected column the org cannot hide.
  final bool isFixed;

  /// Whether the column is a real serializer field (`in_fields`) rather than a
  /// display-only one.
  ///
  /// This is what separates a column you can *edit* from one you can only
  /// *read*: `lead_value` is visible and labelled "Value / Need", but arrives
  /// with `in_fields: false` and no `field_info` — the API accepts a write to
  /// it, returns `200`, and stores nothing.
  final bool inFields;

  /// For `foreignkey` / `manytomany` columns, the model the value points at
  /// (`LeadSource`, `LeadStatus`, `User`, `Territory`, …). Empty otherwise.
  final String relatedModel;

  /// The fixed value set for a **model choice** field, as `(value, label)` pairs
  /// — `first_response_unit` is `days | hours`, `payment_type` is `lumpsum |
  /// subscription | …`.
  ///
  /// Not the same thing as a foreign key: these are hard-coded on the model, not
  /// an org catalog with its own endpoint. Without them a choice column has no
  /// options to offer and a form renders it as a free-text box — which is how
  /// `first_response_unit: "23"` reached the API and came back
  /// `"23" is not a valid choice`.
  final List<(String value, String label)> choices;

  /// Custom fields only: the definition's `is_required`.
  final bool isRequired;

  /// Custom fields only: the definition's own `field_type` (`text`,
  /// `textarea`, `dropdown`, `multi_select`, `number`, `decimal`, `date`,
  /// `datetime`, `boolean`, `email`, `phone`, `url`). [type] holds the form
  /// control it renders as.
  final String customType;

  /// Webapp: a custom text field is capped at 255 characters with an `n/255`
  /// counter.
  static const customTextMax = 255;

  /// Whether the value comes from a fixed model choice set.
  bool get hasChoices => choices.isNotEmpty;

  /// Maps one column, or null when it is hidden or unusable. `visible` is
  /// treated as opt-in: a column that does not say it is visible is not shown.
  static ViewColumn? fromJson(Object? row, {Map? fields}) {
    if (row is! Map) return null;
    if (row['visible'] != true) return null;

    final name = (row['name'] ?? '').toString().trim();
    if (name.isEmpty) return null;

    final info = row['field_info'];
    final isCustom = (info is Map && info['is_custom'] == true) ||
        name.startsWith('custom_fields.');
    final label = (row['label'] ?? '').toString().trim();
    final rawType = info is Map ? (info['type'] ?? '').toString() : '';

    return ViewColumn(
      name: name,
      // A column with no label is still renderable — fall back to its key
      // rather than dropping the field.
      label: label.isNotEmpty ? label : name,
      order: (row['order'] as num?)?.toInt() ?? 0,
      type: isCustom ? _customControl(rawType) : rawType,
      isCustom: isCustom,
      isRequired: isCustom && info is Map && info['is_required'] == true,
      customType: isCustom ? rawType : '',
      // Detail views send no `is_fixed` at all — only `is_protected`.
      isFixed: row['is_fixed'] == true || row['is_protected'] == true,
      // `field_info` is only present for serializer fields, so its presence is
      // the same signal as the flag; either one is enough.
      inFields: row['in_fields'] == true || info is Map,
      relatedModel: info is Map ? (info['related_model'] ?? '').toString() : '',
      // Looked for in `field_info` first, then in the schema's top-level
      // `fields` map — the documented example puts them there
      // (`fields.status.choices`), and the two are not guaranteed to be the
      // same object.
      choices: _choicesOf(info) ??
          _choicesOf(fields is Map ? fields[name] : null) ??
          const [],
    );
  }

  /// Webapp `customFieldKind`: the control a custom field renders as.
  /// Dropdown and multi-select are both a single-value picker there.
  ///
  /// A Date & Time field stays `datetime`. Folding it into `date` (as the
  /// webapp's kind map does) showed it date-only on every detail row, gave the
  /// Add/Edit forms a date-only picker whose value then failed the form's own
  /// "Must be a date and time" check, and — on an edit — overwrote the stored
  /// time with midnight.
  static String _customControl(String fieldType) => switch (fieldType) {
        'number' => 'number',
        'decimal' => 'decimal',
        'date' => 'date',
        'datetime' => 'datetime',
        'boolean' => 'boolean',
        'textarea' => 'text',
        '' => '',
        _ => 'string',
      };

  /// `[{value, label}]` → `(value, label)` pairs. The **value** is what the API
  /// stores and validates against, so it is never derived from the label.
  static List<(String, String)>? _choicesOf(Object? field) {
    final raw = field is Map ? field['choices'] : null;
    if (raw is! List || raw.isEmpty) return null;
    final out = <(String, String)>[];
    for (final c in raw) {
      if (c is Map) {
        final value = (c['value'] ?? '').toString();
        if (value.isEmpty) continue;
        final label = (c['label'] ?? '').toString();
        out.add((value, label.isNotEmpty ? label : value));
      } else if (c is String && c.isNotEmpty) {
        out.add((c, c));
      }
    }
    return out.isEmpty ? null : out;
  }

  /// Whether this column can be rendered as an input on a form.
  ///
  /// Custom fields are excluded: they live under `custom_fields.<slug>` and
  /// need their own write shape. Only the lead form builds it (see
  /// [ViewSchema.formColumns]).
  bool get isEditable => inFields && !isCustom && type.isNotEmpty;

  ViewColumn withLabel(String l) => l == label ? this : _copy(label: l);
  ViewColumn withOrder(int o) => o == order ? this : _copy(order: o);

  ViewColumn _copy({String? label, int? order}) => ViewColumn(
        name: name,
        label: label ?? this.label,
        order: order ?? this.order,
        type: type,
        isCustom: isCustom,
        isFixed: isFixed,
        inFields: inFields,
        relatedModel: relatedModel,
        choices: choices,
        isRequired: isRequired,
        customType: customType,
      );

  /// Whether the value is chosen from a catalog rather than typed.
  bool get isChoice => type == 'foreignkey' || type == 'manytomany';

  /// Whether the column holds several values.
  bool get isMulti => type == 'manytomany';

  /// The `custom_fields` key this column reads, for custom columns.
  String get customKey =>
      isCustom ? name.substring(name.indexOf('.') + 1) : name;

  @override
  List<Object?> get props => [
        name,
        label,
        order,
        type,
        isCustom,
        isFixed,
        inFields,
        relatedModel,
        choices,
        isRequired,
        customType
      ];
}

/// The org's Leads list layout: which columns to render, in which order, under
/// which labels.
///
/// An **empty** schema is the documented "no opinion" value — mock mode, a
/// fetch that failed, or an org with no config. Every caller must fall back to
/// the built-in layout when [isEmpty], so the screen renders exactly as it did
/// before this became configurable.
class ViewSchema extends Equatable {
  const ViewSchema({this.columns = const [], this.hasOrgConfig = false});

  static const ViewSchema empty = ViewSchema();

  /// Visible columns only, in the org's order.
  final List<ViewColumn> columns;

  /// Whether the org has customised its layout. False means the server served
  /// seeded defaults, which is still a usable layout.
  final bool hasOrgConfig;

  bool get isEmpty => columns.isEmpty;
  bool get isNotEmpty => columns.isNotEmpty;

  /// Whether [name] is a visible column. An empty schema answers **true** for
  /// everything: with no layout to honour, nothing should be hidden.
  bool shows(String name) => isEmpty || columns.any((c) => c.name == name);

  /// Whether any of [names] is visible — for card slots fed by more than one
  /// field (the sub-title reads `products`, else `lead_source`).
  bool showsAny(Iterable<String> names) => isEmpty || names.any(shows);

  /// Parses a `/schema/` response. Hidden columns are dropped here — a settings
  /// panel needs them to render toggles, a screen never does.
  static ViewSchema fromResponse(Object? body) {
    if (body is! Map<String, dynamic>) return ViewSchema.empty;
    final all = body['all_fields'];
    final rows = all is Map ? all['columns'] : null;
    if (rows is! List) return ViewSchema.empty;

    // Passed down so a column can pick up its model choices, which the
    // documented shape puts here rather than on the column itself.
    final fields = body['fields'] is Map ? body['fields'] as Map : null;

    final columns = <ViewColumn>[];
    for (final row in rows) {
      final column = ViewColumn.fromJson(row, fields: fields);
      if (column != null) columns.add(column);
    }
    columns.sort((a, b) => a.order.compareTo(b.order));

    return ViewSchema(
      columns: columns,
      hasOrgConfig: body['has_org_config'] == true,
    );
  }

  /// The columns a form can render as inputs, in the org's order.
  ///
  /// Narrower than [columns]: a layout mixes editable fields with display-only
  /// ones (`lead_value`, `lead_score`, `created_at`), and putting a box around
  /// a display-only field produces a form that accepts input the API discards.
  List<ViewColumn> get editableColumns => [
        for (final c in columns)
          if (c.isEditable) c
      ];

  /// [editableColumns] plus the org's custom fields, for a form that writes
  /// them as `custom_fields: {<slug>: value}`.
  List<ViewColumn> get formColumns => [
        for (final c in columns)
          if (c.isEditable || (c.isCustom && c.type.isNotEmpty)) c,
      ];

  ViewColumn? column(String name) {
    for (final c in columns) {
      if (c.name == name) return c;
    }
    return null;
  }

  /// The org's label for [name], or [fallback] when the column is absent.
  String labelOf(String name, String fallback) =>
      column(name)?.label ?? fallback;

  @override
  List<Object?> get props => [columns, hasOrgConfig];
}
