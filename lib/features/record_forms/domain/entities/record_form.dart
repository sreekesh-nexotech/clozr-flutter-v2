import 'package:equatable/equatable.dart';

/// Forms & Checklists (rulebook §9.19): admin-designed forms and checklists
/// filled on a lead, customer, project, CRM task or project task. Templates
/// are designed on the web by the System Admin; the app only fills them.
///
/// Record kinds as the API names them: `lead`, `customer`, `project`, `task`
/// (a CRM task — never a follow-up) and `project_task`.
typedef RecordRef = ({String kind, String id});

/// The field-type catalogue version this app can render. A version published
/// by a newer catalogue shows an "Open on web" tile instead of a blank input.
/// Version 2 adds the form File field (rulebook §9.19.2, v1.29).
const int kSupportedFormSchemaVersion = 2;

/// The 12 custom-field types (§4) plus instruction text and file upload.
const List<String> kFormFieldTypes = [
  'text',
  'textarea',
  'number',
  'decimal',
  'date',
  'datetime',
  'boolean',
  'dropdown',
  'multi_select',
  'email',
  'phone',
  'url',
  'instruction',
  'file',
];

/// The file kinds a File field may accept → their extensions. Mirrors the
/// server (`record_forms/constants.py` FILE_CATEGORIES).
const Map<String, List<String>> kFileCategoryExtensions = {
  'image': ['png', 'jpg', 'jpeg', 'gif', 'webp'],
  'pdf': ['pdf'],
  'document': ['docx', 'txt', 'md'],
  'spreadsheet': ['xlsx', 'xls', 'csv'],
  'presentation': ['pptx'],
};

const Map<String, String> kFileCategoryLabels = {
  'image': 'Image',
  'pdf': 'PDF',
  'document': 'Document',
  'spreadsheet': 'Spreadsheet',
  'presentation': 'Presentation',
};

const List<String> kDefaultFileAccept = ['image', 'pdf'];
const int kMaxFilesPerField = 10;

/// One row of a design: a form field (`type` set) or a checklist item
/// (`note` set). An unknown type stays as-is so the UI can fall back.
class FormItem extends Equatable {
  const FormItem({
    required this.fieldId,
    required this.label,
    this.helpText = '',
    this.type,
    this.required = false,
    this.choices = const [],
    this.decimalPlaces,
    this.note,
    this.accept = kDefaultFileAccept,
    this.maxFiles = 1,
  });

  final String fieldId;
  final String label;
  final String helpText;

  /// Forms only. Null on a checklist item.
  final String? type;
  final bool required;
  final List<String> choices;
  final int? decimalPlaces;

  /// Checklists only: `none` | `optional` | `required`.
  final String? note;

  /// File fields only: the kinds accepted (`image`, `pdf`, …) and how many.
  final List<String> accept;
  final int maxFiles;

  bool get isChecklistItem => note != null;
  bool get isInstruction => type == 'instruction';
  bool get isFile => type == 'file' && !isChecklistItem;
  bool get isKnownType => type != null && kFormFieldTypes.contains(type);

  @override
  List<Object?> get props =>
      [fieldId, label, type, required, choices, note, accept, maxFiles];
}

/// A file uploaded into a form's File field. [url] is a signed link that
/// expires (about an hour) — reload the form for a fresh one.
class FormFile extends Equatable {
  const FormFile({
    required this.attachmentId,
    required this.fieldId,
    required this.name,
    this.mimeType = '',
    this.sizeBytes = 0,
    this.isImage = false,
    this.url = '',
  });

  final String attachmentId;
  final String fieldId;
  final String name;
  final String mimeType;
  final int sizeBytes;
  final bool isImage;
  final String url;

  @override
  List<Object?> get props => [attachmentId, fieldId, name, url];
}

class FormSection extends Equatable {
  const FormSection(
      {required this.sectionId, this.title = '', this.items = const []});

  final String sectionId;
  final String title;
  final List<FormItem> items;

  @override
  List<Object?> get props => [sectionId, title, items];
}

class FormSchemaDef extends Equatable {
  const FormSchemaDef({this.sections = const []});

  final List<FormSection> sections;

  Iterable<FormItem> get items => sections.expand((s) => s.items);

  @override
  List<Object?> get props => [sections];
}

/// An active template the record offers (`available/`).
class AvailableTemplate extends Equatable {
  const AvailableTemplate({
    required this.templateId,
    required this.kind,
    required this.name,
    this.description = '',
    this.allowMultiple = true,
    this.alreadyStartedId,
    this.canStart = false,
  });

  final String templateId;

  /// `form` | `checklist`.
  final String kind;
  final String name;
  final String description;
  final bool allowMultiple;

  /// A one-per-record template already started here → that submission's id.
  final String? alreadyStartedId;
  final bool canStart;

  @override
  List<Object?> get props => [templateId, alreadyStartedId, canStart];
}

class AvailableTemplates extends Equatable {
  const AvailableTemplates({this.canStart = false, this.templates = const []});

  final bool canStart;
  final List<AvailableTemplate> templates;

  @override
  List<Object?> get props => [canStart, templates];
}

/// One checklist item's tick — who and when are stamped by the server.
class ChecklistTick extends Equatable {
  const ChecklistTick(
      {required this.checked, this.note = '', this.by, this.at});

  final bool checked;
  final String note;
  final String? by;
  final String? at;

  @override
  List<Object?> get props => [checked, note, by, at];
}

/// A list row of a record's forms / checklists.
class SubmissionSummary extends Equatable {
  const SubmissionSummary({
    required this.submissionId,
    required this.kind,
    required this.title,
    required this.status,
    required this.recordKind,
    required this.recordId,
    required this.templateName,
    required this.versionNo,
    required this.schemaVersion,
    required this.rowVersion,
    this.number,
    this.progressDone = 0,
    this.progressTotal = 0,
    this.fromLead = false,
    this.canUpdate = false,
    this.canContinueOnCustomer = false,
    this.createdBy = '',
    this.submittedBy = '',
    this.submittedAt,
    this.updatedAt,
  });

  final String submissionId;
  final String kind;
  final String? number;
  final String title;

  /// `draft` | `submitted` | `completed` | `reopened`.
  final String status;
  final String recordKind;
  final String recordId;
  final String templateName;
  final int versionNo;
  final int schemaVersion;
  final int rowVersion;
  final int progressDone;
  final int progressTotal;

  /// A converted lead's form shown read-only on its customer (§9.19.8).
  final bool fromLead;
  final bool canUpdate;
  final bool canContinueOnCustomer;
  final String createdBy;
  final String submittedBy;
  final DateTime? submittedAt;
  final DateTime? updatedAt;

  bool get isChecklist => kind == 'checklist';
  bool get isEditableStatus => status == 'draft' || status == 'reopened';

  @override
  List<Object?> get props =>
      [submissionId, status, rowVersion, canUpdate, fromLead];
}

/// The full form / checklist, with the version it was started on.
class SubmissionDetail extends SubmissionSummary {
  const SubmissionDetail({
    required super.submissionId,
    required super.kind,
    required super.title,
    required super.status,
    required super.recordKind,
    required super.recordId,
    required super.templateName,
    required super.versionNo,
    required super.schemaVersion,
    required super.rowVersion,
    super.number,
    super.progressDone,
    super.progressTotal,
    super.fromLead,
    super.canUpdate,
    super.canContinueOnCustomer,
    super.createdBy,
    super.submittedBy,
    super.submittedAt,
    super.updatedAt,
    required this.schema,
    this.answers = const {},
    this.ticks = const {},
    this.userNames = const {},
    this.canReopen = false,
    this.canDelete = false,
    this.recordLabel = '',
    this.recordReference = '',
    this.files = const {},
  });

  /// The pinned version's design — never the template's current one.
  final FormSchemaDef schema;

  /// Form answers `{fieldId: value}`.
  final Map<String, dynamic> answers;

  /// Checklist ticks `{fieldId: tick}`.
  final Map<String, ChecklistTick> ticks;

  /// user id → name of everyone who ticked an item.
  final Map<String, String> userNames;
  final bool canReopen;
  final bool canDelete;
  final String recordLabel;
  final String recordReference;

  /// Uploaded form files by attachment id; a File field's answer is the
  /// ordered list of those ids.
  final Map<String, FormFile> files;

  /// [fieldId]'s files in answer order (an id with no file is skipped).
  List<FormFile> filesFor(String fieldId) {
    final ids = answers[fieldId];
    if (ids is! List) return const [];
    return [
      for (final id in ids)
        if (files['$id'] case final f?) f
    ];
  }

  @override
  List<Object?> get props => [...super.props, answers, ticks, files];
}
