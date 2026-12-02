import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/network/network_providers.dart';
import '../../../../core/utils/relative_time.dart';
import '../../../../core/widgets/app_card.dart';
import '../../../../core/widgets/status_pill.dart';
import '../../../crm/domain/entities/crm_catalog.dart';
import '../../../crm/presentation/components/option_picker_sheet.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/providers/record_forms_providers.dart';
import '../../application/record_forms_rules.dart';
import '../../domain/entities/record_form.dart';
import '../sheets/submission_sheet.dart';

/// A record's Forms and Checklists (rulebook §9.19) on its detail screen: the
/// lists, "+ New form" / "+ Start checklist" from the templates the record
/// offers, and the sheet that fills one.
///
/// Who may do what comes from the server (`can_start` / `can_update` per row);
/// [canFill] only ANDs in a freeze the screen already knows (a converted lead).
/// A kind with nothing filled and nothing offered is left out, and the whole
/// card disappears when the server refuses the lists (plan feature off, no
/// access, or — for a project's customer — a customer outside the viewer's
/// scope, which answers 404).
class RecordFormsCard extends ConsumerWidget {
  const RecordFormsCard({
    super.key,
    required this.record,
    this.canFill = true,
    this.kinds = const ['form', 'checklist'],
    this.readOnly = false,
    this.title = 'Forms & checklists',
  });

  final RecordRef record;
  final bool canFill;
  final List<String> kinds;

  /// Another record's forms shown read-only — a project's view of its
  /// customer's (§9.19.9). Nothing can be started from here.
  final bool readOnly;
  final String title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (record.id.isEmpty) return const SizedBox.shrink();
    final sections = <Widget>[];
    var loading = false;
    for (final kind in kinds) {
      final list = ref.watch(recordSubmissionsProvider((record, kind)));
      final offered = readOnly
          ? null
          : ref.watch(availableRecordFormsProvider((record, kind)));
      if (list.hasError && hidesFeature(list.error!)) continue;
      if (list.isLoading) {
        loading = true;
        continue;
      }
      final rows = list.valueOrNull ?? const <SubmissionSummary>[];
      final templates =
          offered?.valueOrNull?.templates ?? const <AvailableTemplate>[];
      if (rows.isEmpty && templates.isEmpty && !list.hasError) continue;
      sections.add(_KindSection(
        kind: kind,
        record: record,
        rows: rows,
        templates: templates,
        canStart:
            !readOnly && canFill && (offered?.valueOrNull?.canStart ?? false),
        error: list.hasError ? list.error : null,
      ));
    }
    if (sections.isEmpty && !loading) return const SizedBox.shrink();
    // Owns the gap above it (like NotesThread's top margin), so a hidden card
    // leaves no space behind and stacked cards stay 14 apart.
    return Padding(
      padding: EdgeInsets.only(top: 14.h),
      child: ClozrCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: AppText.cardTitle()),
            if (loading && sections.isEmpty)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 12.h),
                child: const Center(
                    child: CircularProgressIndicator(strokeWidth: 2)),
              ),
            ...sections,
          ],
        ),
      ),
    );
  }
}

class _KindSection extends ConsumerStatefulWidget {
  const _KindSection({
    required this.kind,
    required this.record,
    required this.rows,
    required this.templates,
    required this.canStart,
    this.error,
  });

  final String kind;
  final RecordRef record;
  final List<SubmissionSummary> rows;
  final List<AvailableTemplate> templates;
  final bool canStart;
  final Object? error;

  @override
  ConsumerState<_KindSection> createState() => _KindSectionState();
}

class _KindSectionState extends ConsumerState<_KindSection> {
  bool _starting = false;

  bool get _isChecklist => widget.kind == 'checklist';

  /// A converted lead's row on a customer is read through the customer.
  String? _via(SubmissionSummary row) =>
      row.fromLead && widget.record.kind == 'customer'
          ? widget.record.id
          : null;

  Future<void> _start() async {
    final offered = [
      for (final t in widget.templates)
        if (t.canStart || t.alreadyStartedId != null) t
    ];
    if (offered.isEmpty) return;
    final picked = await showOptionPicker(
      context: context,
      title: _isChecklist ? 'Start a checklist' : 'New form',
      options: [
        for (final t in offered)
          CatalogOption(
              id: t.templateId,
              name: t.alreadyStartedId != null
                  ? '${t.name} (already started)'
                  : t.name)
      ],
      selected: const {},
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final template = offered.firstWhere((t) => t.templateId == picked.first);
    final existing = template.alreadyStartedId;
    if (existing != null) {
      await showSubmissionSheet(context, submissionId: existing);
      return;
    }
    setState(() => _starting = true);
    try {
      final detail = await ref
          .read(recordFormsRepositoryProvider)
          .start(template.templateId, widget.record);
      invalidateRecordForms(ref);
      if (mounted)
        await showSubmissionSheet(context, submissionId: detail.submissionId);
    } on AppError catch (e) {
      ref.read(apiServiceProvider).handled(e);
      ref
          .read(toastProvider.notifier)
          .showError(recordFormErrorMessage(e, noun: widget.kind));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final offeredCount = widget.templates.where((t) => t.canStart).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(height: 12.h),
        Row(children: [
          Text(_isChecklist ? 'Checklists' : 'Forms',
              style: AppText.bodyStrong()),
          SizedBox(width: 6.w),
          StatusPill(
              label: '${widget.rows.length}', color: AppColors.textSecondary),
          const Spacer(),
          if (widget.canStart && offeredCount > 0)
            TextButton.icon(
              onPressed: _starting ? null : _start,
              icon: Icon(PhosphorIconsRegular.plus, size: 16.sp),
              label: Text(_isChecklist ? 'Start checklist' : 'New form'),
            ),
        ]),
        if (widget.error != null)
          Text(
              widget.error is AppError
                  ? (widget.error as AppError).message
                  : 'Could not load these.',
              style: AppText.caption(color: AppColors.error))
        else if (widget.rows.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 6.h),
            child: Text('No ${_isChecklist ? 'checklists' : 'forms'} yet.',
                style: AppText.caption()),
          ),
        for (final row in widget.rows)
          _Row(
              row: row,
              onTap: () => showSubmissionSheet(context,
                  submissionId: row.submissionId, viaCustomerId: _via(row))),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.row, required this.onTap});
  final SubmissionSummary row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final when = row.submittedAt ?? row.updatedAt;
    final meta = [
      row.number ?? 'Draft',
      if (row.isChecklist) '${row.progressDone}/${row.progressTotal}',
      if (when != null) fmtDay(when.toLocal()),
      if (row.createdBy.isNotEmpty) row.createdBy,
    ].join(' · ');
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 10.h),
        decoration: const BoxDecoration(
            border: Border(top: BorderSide(color: AppColors.borderCardSoft))),
        child: Row(children: [
          Icon(
              row.isChecklist
                  ? PhosphorIconsRegular.listChecks
                  : PhosphorIconsRegular.clipboardText,
              size: 18.sp,
              color: AppColors.textSecondary),
          SizedBox(width: 10.w),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(row.templateName.isEmpty ? row.title : row.templateName,
                  style: AppText.bodyStrong()),
              SizedBox(height: 2.h),
              Text(meta, style: AppText.caption()),
            ]),
          ),
          if (row.fromLead) ...[
            StatusPill(label: 'From lead', color: AppColors.navyMid),
            SizedBox(width: 4.w),
          ],
          if (row.canContinueOnCustomer) ...[
            StatusPill(label: 'Not submitted', color: AppColors.warningDeep),
            SizedBox(width: 4.w),
          ],
          StatusPill(
              label: statusLabel(row.status),
              color: row.isEditableStatus
                  ? AppColors.warningDeep
                  : AppColors.success),
        ]),
      ),
    );
  }
}
