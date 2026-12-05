import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/providers/record_forms_providers.dart';
import '../../application/record_forms_rules.dart';
import '../../domain/entities/record_form.dart';
import '../components/checklist_item_row.dart';
import '../components/form_field_input.dart';
import '../components/form_file_field.dart';

/// Opens one form or checklist (rulebook §9.19.5 – §9.19.10).
///
/// [viaCustomerId]: a converted lead's form read through its customer
/// (§9.19.8) or a project's view of its customer's forms (§9.19.9).
Future<void> showSubmissionSheet(
  BuildContext context, {
  required String submissionId,
  String? viaCustomerId,
}) =>
    showClozrSheet<void>(
      context: context,
      builder: (_) => SubmissionSheet(
          submissionId: submissionId, viaCustomerId: viaCustomerId),
    );

class SubmissionSheet extends ConsumerStatefulWidget {
  const SubmissionSheet({
    super.key,
    required this.submissionId,
    this.viaCustomerId,
    this.pickFile = pickFormFile,
  });

  final String submissionId;
  final String? viaCustomerId;

  /// How a File field gets its file (camera / gallery / files). A seam for
  /// tests — the native pickers cannot run there.
  final FormFilePicker pickFile;

  @override
  ConsumerState<SubmissionSheet> createState() => _SubmissionSheetState();
}

class _SubmissionSheetState extends ConsumerState<SubmissionSheet> {
  SubmissionDetail? _detail;
  Object? _loadError;
  Map<String, dynamic> _values = {};
  Map<String, String> _errors = {};
  String? _failure;
  bool _stale = false;
  bool _busy = false;
  bool _restored = false;

  /// The upload in flight, and the File field it is going into.
  FormFileUpload? _uploading;
  String? _uploadingField;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loadError = null;
      _failure = null;
      _stale = false;
    });
    try {
      final d = await ref
          .read(recordFormsRepositoryProvider)
          .submission(widget.submissionId, viaCustomerId: widget.viaCustomerId);
      if (!mounted) return;
      _apply(d, restoreLocal: true);
    } on Object catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  /// [keepTyped]: after a file upload / removal, keep what was typed but not
  /// yet saved. The file write changes no other answer, so the next save
  /// still sends only the typed changes — against the new row version.
  void _apply(SubmissionDetail d,
      {bool restoreLocal = false, bool keepTyped = false}) {
    var values = initialValues(d.schema, d.answers);
    if (keepTyped) values = {...values, ..._values};
    var restored = keepTyped && _restored;
    if (restoreLocal && !d.isChecklist && _editable(d)) {
      final local =
          ref.read(recordFormsRepositoryProvider).localDraft(d.submissionId);
      if (local != null && local.isNotEmpty) {
        values = {...values, ...local};
        restored = true;
      }
    }
    setState(() {
      _detail = d;
      _values = values;
      _errors = {};
      _restored = restored;
    });
  }

  bool _editable(SubmissionDetail d) => d.canUpdate && d.isEditableStatus;

  String get _noun => _detail?.isChecklist ?? false ? 'checklist' : 'form';

  void _fail(Object e, {String? fileFieldId}) {
    if (!mounted) return;
    if (e is AppError) {
      ref.read(apiServiceProvider).handled(e);
      setState(() {
        _errors = answerFieldErrors(e, fileFieldId: fileFieldId);
        _failure = recordFormErrorMessage(e, noun: _noun);
        _stale = e.code == 'STALE_VERSION';
      });
    } else {
      setState(() => _failure = 'Something went wrong. Please try again.');
    }
  }

  Future<T?> _run<T>(Future<T> Function() call, {String? fileFieldId}) async {
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      return await call();
    } on Object catch (e) {
      _fail(e, fileFieldId: fileFieldId);
      if (fileFieldId != null && _showsStaleFiles(e)) await _refresh();
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onChanged(String fieldId, Object? value) {
    setState(() {
      _values = {..._values, fieldId: value};
      _errors = Map.of(_errors)..remove(fieldId);
    });
    ref
        .read(recordFormsRepositoryProvider)
        .saveLocalDraft(widget.submissionId, _values);
  }

  /// Sends the changed answers; returns the row version to submit against.
  Future<int?> _flush(SubmissionDetail d) async {
    final r = answerPayload(d.schema, _values, d.answers);
    if (r.errors.isNotEmpty) {
      setState(() => _errors = r.errors);
      return null;
    }
    if (r.payload.isEmpty) return d.rowVersion;
    final next = await _run(() => ref
        .read(recordFormsRepositoryProvider)
        .saveAnswers(d.submissionId, r.payload, d.rowVersion));
    if (next == null) return null;
    _apply(next);
    return next.rowVersion;
  }

  /// A refused file write that means the screen is out of date (locked or
  /// converted meanwhile, filled up from another device, file already gone).
  static bool _showsStaleFiles(Object e) =>
      e is AppError &&
      (e.type == AppErrorType.notFound ||
          const {'SUBMISSION_LOCKED', 'LEAD_CONVERTED', 'TOO_MANY_FILES'}
              .contains(e.code));

  /// Re-reads the form, keeping typed values and the failure message shown.
  Future<void> _refresh() async {
    try {
      final d = await ref
          .read(recordFormsRepositoryProvider)
          .submission(widget.submissionId, viaCustomerId: widget.viaCustomerId);
      if (!mounted) return;
      final failure = _failure;
      final errors = _errors;
      _apply(d, keepTyped: true);
      setState(() {
        _failure = failure;
        _errors = errors;
      });
    } on Object {
      // The failure banner already says what went wrong.
    }
  }

  Map<String, int> _fileCounts(SubmissionDetail d) => {
        for (final i in d.schema.items)
          if (i.isFile) i.fieldId: d.filesFor(i.fieldId).length
      };

  Future<void> _addFile(SubmissionDetail d, FormItem item) async {
    PickedFormFile? picked;
    try {
      picked = await widget.pickFile(context, item);
    } on Object catch (e) {
      // Native pickers throw (no camera, plugin missing after a hot restart);
      // silence would read as "the button does nothing".
      ref.read(toastProvider.notifier).showError('Could not pick a file: $e');
      return;
    }
    if (picked == null || !mounted) return;
    final file = picked;
    final problem = fileFieldProblem(item, file.name, file.size,
        currentCount: d.filesFor(item.fieldId).length);
    if (problem.isNotEmpty) {
      setState(() => _errors = {..._errors, item.fieldId: problem});
      return;
    }
    setState(() {
      _uploading = (name: file.name, progress: 0);
      _uploadingField = item.fieldId;
      _errors = Map.of(_errors)..remove(item.fieldId);
    });
    final next = await _run(
      () => ref.read(recordFormsRepositoryProvider).uploadFile(
            d.submissionId,
            fieldId: item.fieldId,
            path: file.path,
            name: file.name,
            onProgress: (p) {
              if (mounted) {
                setState(() => _uploading = (name: file.name, progress: p));
              }
            },
          ),
      fileFieldId: item.fieldId,
    );
    if (mounted) {
      setState(() {
        _uploading = null;
        _uploadingField = null;
      });
    }
    if (next == null) return;
    _apply(next, keepTyped: true);
    _changed();
  }

  Future<void> _removeFile(SubmissionDetail d, FormFile file) async {
    final next = await _run(
      () => ref
          .read(recordFormsRepositoryProvider)
          .removeFile(d.submissionId, file.attachmentId),
      fileFieldId: file.fieldId,
    );
    if (next == null) return;
    _apply(next, keepTyped: true);
    _changed();
    _toast('File removed');
  }

  Future<void> _save(SubmissionDetail d) async {
    if (await _flush(d) != null) _toast('Draft saved');
  }

  Future<void> _submit(SubmissionDetail d) async {
    if (!d.isChecklist) {
      final blocked = unfillableRequired(d);
      if (blocked.isNotEmpty) {
        setState(() => _failure =
            'Fill “${blocked.first.label}” on the web first — this version of the app cannot show it.');
        return;
      }
      final check = answerPayload(d.schema, _values, d.answers,
          requireAll: true, fileCounts: _fileCounts(d));
      if (check.errors.isNotEmpty) {
        setState(() => _errors = check.errors);
        return;
      }
    }
    final rowVersion = d.isChecklist ? null : await _flush(d);
    if (!d.isChecklist && rowVersion == null) return;
    final next = await _run(() => ref
        .read(recordFormsRepositoryProvider)
        .submit(d.submissionId, rowVersion: rowVersion));
    if (next == null) return;
    _apply(next);
    _changed();
    _toast(
        '${d.isChecklist ? 'Checklist completed' : 'Form submitted'}${next.number == null ? '' : ' · ${next.number}'}');
  }

  Future<void> _tick(
      SubmissionDetail d, String fieldId, bool checked, String note) async {
    final next = await _run(() => ref
        .read(recordFormsRepositoryProvider)
        .tick(d.submissionId, fieldId, checked: checked, note: note));
    if (next == null) return;
    _apply(next);
    _changed();
  }

  Future<void> _reopen(SubmissionDetail d) async {
    final next = await _run(
        () => ref.read(recordFormsRepositoryProvider).reopen(d.submissionId));
    if (next == null) return;
    _apply(next);
    _changed();
    _toast('Reopened — changes from now on are logged');
  }

  Future<void> _continue(SubmissionDetail d) async {
    final customerId = widget.viaCustomerId;
    if (customerId == null) return;
    final next = await _run(() => ref
        .read(recordFormsRepositoryProvider)
        .continueOnCustomer(d.submissionId, customerId));
    if (next == null || !mounted) return;
    _changed();
    _toast('Continued on the customer as a new draft');
    Navigator.of(context).pop();
    await showSubmissionSheet(context, submissionId: next.submissionId);
  }

  Future<void> _delete(SubmissionDetail d) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text('Delete this $_noun?'),
            content: Text(d.number == null
                ? 'This draft and its answers are removed.'
                : '${d.number} is a submitted record. Deleting it is logged.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child:
                      Text('Delete', style: TextStyle(color: AppColors.error))),
            ],
          ),
        ) ==
        true;
    if (!ok) return;
    final done = await _run(() async {
      await ref.read(recordFormsRepositoryProvider).delete(d.submissionId);
      return true;
    });
    if (done != true || !mounted) return;
    _changed();
    _toast('${_noun == 'checklist' ? 'Checklist' : 'Form'} deleted');
    Navigator.of(context).pop();
  }

  /// The on-demand PDF, handed to the phone's viewer (where it can be shared).
  Future<void> _pdf(SubmissionDetail d) async {
    final bytes = await _run(() => ref
        .read(recordFormsRepositoryProvider)
        .pdf(d.submissionId, viaCustomerId: widget.viaCustomerId));
    if (bytes == null) return;
    try {
      final dir = await getTemporaryDirectory();
      final name = (d.number ?? 'draft-${d.templateName}')
          .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final file = File('${dir.path}/$name.pdf');
      await file.writeAsBytes(bytes);
      final result = await OpenFile.open(file.path, type: 'application/pdf');
      if (result.type != ResultType.done) {
        _toast(result.message.isNotEmpty
            ? result.message
            : 'No app on this device can open this file.');
      }
    } on Object catch (e) {
      ref.read(toastProvider.notifier).showError('Could not open the PDF: $e');
    }
  }

  void _changed() => invalidateRecordForms(ref);
  void _toast(String m) => ref.read(toastProvider.notifier).show(m);

  @override
  Widget build(BuildContext context) {
    final d = _detail;
    if (d == null) {
      return Padding(
        padding: EdgeInsets.all(24.w),
        child: _loadError == null
            ? const Center(child: CircularProgressIndicator())
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                    _loadError is AppError
                        ? (_loadError as AppError).message
                        : 'Could not load this form.',
                    style: AppText.body()),
                SizedBox(height: 12.h),
                PrimaryButton(
                    label: 'Retry', onTap: _load, expand: false, height: 40),
              ]),
      );
    }
    final editable = _editable(d);
    // The sheet container already wraps this in a Flexible; a second one here
    // would not be a direct child of a Flex.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(20.w, 4.h, 20.w, 12.h),
            children: [
              _Header(detail: d),
              if (d.fromLead)
                _Banner(
                  icon: PhosphorIconsRegular.lockSimple,
                  text:
                      'Filled on the lead before it became a customer. Read-only here'
                      '${d.status == 'draft' ? ' — it was never submitted.' : '.'}',
                ),
              if (hasUnsupportedFields(d))
                const _Banner(
                  icon: PhosphorIconsRegular.globe,
                  text:
                      'Some fields need a newer version of the app. Open this form on the web to fill them.',
                ),
              if (_restored)
                const _Banner(
                    icon: PhosphorIconsRegular.clockCounterClockwise,
                    text: 'Restored answers you had not saved on this device.'),
              if (_failure != null)
                _Banner(
                    icon: PhosphorIconsRegular.warningCircle,
                    text: _failure!,
                    error: true,
                    actionLabel: _stale ? 'Reload' : null,
                    onAction: _stale ? _load : null),
              for (final section in d.schema.sections) ...[
                if (section.title.isNotEmpty)
                  Padding(
                    padding: EdgeInsets.only(top: 14.h, bottom: 6.h),
                    child: Text(section.title, style: AppText.sectionTitle()),
                  ),
                for (final item in section.items)
                  Padding(
                    padding: EdgeInsets.only(bottom: d.isChecklist ? 0 : 12.h),
                    child: d.isChecklist
                        ? ChecklistItemRow(
                            key: ValueKey(
                                '${d.submissionId}:${item.fieldId}:${d.ticks[item.fieldId]?.at}'),
                            item: item,
                            tick: d.ticks[item.fieldId],
                            tickedBy:
                                d.userNames[d.ticks[item.fieldId]?.by] ?? '',
                            onTick: editable && !_busy
                                ? (checked, note) =>
                                    _tick(d, item.fieldId, checked, note)
                                : null,
                            error: _errors[item.fieldId],
                          )
                        : item.isFile
                            ? FormFileField(
                                key: ValueKey(
                                    '${d.submissionId}:${item.fieldId}:file'),
                                item: item,
                                files: d.filesFor(item.fieldId),
                                editable: editable,
                                error: _errors[item.fieldId],
                                uploading: _uploadingField == item.fieldId
                                    ? _uploading
                                    : null,
                                onAdd: editable && !_busy
                                    ? () => _addFile(d, item)
                                    : null,
                                onRemove: editable && !_busy
                                    ? (f) => _removeFile(d, f)
                                    : null,
                              )
                            : FormFieldInput(
                            key: ValueKey(
                                '${d.submissionId}:${item.fieldId}:${d.status}'),
                            item: item,
                            value: _values[item.fieldId],
                            onChanged: editable
                                ? (v) => _onChanged(item.fieldId, v)
                                : null,
                            error: _errors[item.fieldId],
                          ),
                  ),
              ],
              if (d.isChecklist && editable)
                Padding(
                  padding: EdgeInsets.only(top: 10.h),
                  child: Text(
                      '“Mark complete” records that you completed it and when. It is not a check by someone else.',
                      style: AppText.caption()),
                ),
            ],
          ),
        ),
        _Actions(
          busy: _busy,
          detail: d,
          editable: editable,
          canContinue: d.canContinueOnCustomer && widget.viaCustomerId != null,
          onSave: () => _save(d),
          onSubmit: () => _submit(d),
          onReopen: () => _reopen(d),
          onContinue: () => _continue(d),
          onPdf: () => _pdf(d),
          onDelete: () => _delete(d),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.detail});
  final SubmissionDetail detail;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    final pct = d.progressTotal == 0 ? 0.0 : d.progressDone / d.progressTotal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(d.templateName.isEmpty ? d.title : d.templateName,
            style: AppText.cardTitle()),
        SizedBox(height: 6.h),
        Wrap(spacing: 6.w, runSpacing: 6.h, children: [
          StatusPill(
              label: statusLabel(d.status),
              color: d.isEditableStatus
                  ? AppColors.warningDeep
                  : AppColors.success),
          StatusPill(
              label: d.number ?? 'No number yet',
              color: AppColors.textSecondary),
          StatusPill(label: 'v${d.versionNo}', color: AppColors.textSecondary),
          if (d.fromLead)
            StatusPill(label: 'From lead', color: AppColors.navyMid),
        ]),
        SizedBox(height: 6.h),
        Text(
          [
            if (d.recordLabel.isNotEmpty)
              d.recordReference.isEmpty
                  ? d.recordLabel
                  : '${d.recordLabel} (${d.recordReference})',
            if (d.submittedAt != null && d.submittedBy.isNotEmpty)
              '${d.isChecklist ? 'Completed' : 'Submitted'} by ${d.submittedBy}',
          ].join(' · '),
          style: AppText.caption(),
        ),
        if (d.isChecklist) ...[
          SizedBox(height: 8.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(4.r),
            child: LinearProgressIndicator(
                value: pct,
                minHeight: 6.h,
                color: AppColors.success,
                backgroundColor: AppColors.borderCardSoft),
          ),
          SizedBox(height: 4.h),
          Text('${d.progressDone} of ${d.progressTotal} done',
              style: AppText.caption()),
        ],
        SizedBox(height: 6.h),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(
      {required this.icon,
      required this.text,
      this.error = false,
      this.actionLabel,
      this.onAction});

  final IconData icon;
  final String text;
  final bool error;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Container(
        margin: EdgeInsets.only(top: 8.h),
        padding: EdgeInsets.all(10.w),
        decoration: BoxDecoration(
          color: error ? AppColors.tintAmber : AppColors.bgChipGrey,
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon,
              size: 16.sp,
              color: error ? AppColors.errorDeep : AppColors.textSecondary),
          SizedBox(width: 8.w),
          Expanded(child: Text(text, style: AppText.body())),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ]),
      );
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.busy,
    required this.detail,
    required this.editable,
    required this.canContinue,
    required this.onSave,
    required this.onSubmit,
    required this.onReopen,
    required this.onContinue,
    required this.onPdf,
    required this.onDelete,
  });

  final bool busy;
  final SubmissionDetail detail;
  final bool editable;
  final bool canContinue;
  final VoidCallback onSave;
  final VoidCallback onSubmit;
  final VoidCallback onReopen;
  final VoidCallback onContinue;
  final VoidCallback onPdf;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final d = detail;
    VoidCallback? on(VoidCallback f) => busy ? null : f;
    return Container(
      padding: EdgeInsets.fromLTRB(20.w, 10.h, 20.w, 16.h),
      decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.borderCardSoft))),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (editable)
              PrimaryButton(
                  label: d.isChecklist ? 'Mark complete' : 'Submit',
                  onTap: on(onSubmit),
                  height: 46),
            if (canContinue)
              PrimaryButton(
                  label: 'Continue on customer',
                  onTap: on(onContinue),
                  height: 46),
            SizedBox(height: 8.h),
            Wrap(alignment: WrapAlignment.center, spacing: 4.w, children: [
              if (editable && !d.isChecklist)
                TextButton(
                    onPressed: on(onSave), child: const Text('Save draft')),
              if (d.canReopen)
                TextButton(
                    onPressed: on(onReopen), child: const Text('Reopen')),
              TextButton(
                  onPressed: on(onPdf), child: const Text('Download PDF')),
              if (d.canDelete)
                TextButton(
                    onPressed: on(onDelete),
                    child: Text('Delete',
                        style: TextStyle(color: AppColors.error))),
            ]),
          ]),
    );
  }
}
