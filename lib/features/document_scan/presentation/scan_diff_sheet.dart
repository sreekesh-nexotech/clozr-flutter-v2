import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/primary_button.dart';
import '../application/scan_prefill.dart';
import '../domain/doc_scan.dart';

/// Confirm an update from a scan (rulebook §5.8.7) — the mobile twin of the
/// webapp's `ScanDiffModal`.
///
/// Each changed field shows the lead's current value beside the scanned one,
/// and only the ticked rows are saved. Rows start ticked when the lead has no
/// value yet, or when the scan differs and was read clearly; hard-to-read
/// values start unticked and are flagged.
///
/// [row] is the lead's raw record as the screen holds it. [onConfirm] saves
/// the one PATCH body and answers null on success or the reason it failed,
/// which is shown here so the person's ticks are not lost.
Future<void> showScanDiffSheet(
  BuildContext context, {
  required ScanOutcome outcome,
  required Map<String, dynamic> row,
  required Future<String?> Function(Map<String, dynamic> patch) onConfirm,
}) {
  return showClozrSheet<void>(
    context: context,
    builder: (_) =>
        _ScanDiffSheet(outcome: outcome, row: row, onConfirm: onConfirm),
  );
}

class _ScanDiffSheet extends StatefulWidget {
  const _ScanDiffSheet(
      {required this.outcome, required this.row, required this.onConfirm});

  final ScanOutcome outcome;
  final Map<String, dynamic> row;
  final Future<String?> Function(Map<String, dynamic> patch) onConfirm;

  @override
  State<_ScanDiffSheet> createState() => _ScanDiffSheetState();
}

class _ScanDiffSheetState extends State<_ScanDiffSheet> {
  // Worked out once, on the record the sheet opened with: a refetch behind it
  // must not reshuffle the rows or undo the person's choices.
  late final List<ScanDiffRow> _rows =
      toDiffRows(widget.outcome.result.fields, widget.row);
  late final Set<String> _ticked = {
    for (final r in _rows)
      if (r.defaultChecked) r.target,
  };

  bool _saving = false;
  String _error = '';
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_saving || _ticked.isEmpty) return;
    final patch = toUpdatePatch(
      _rows,
      _ticked,
      widget.row,
      templateKey: widget.outcome.result.templateKey,
      consent: widget.outcome.consent,
    );
    setState(() {
      _saving = true;
      _error = '';
    });
    final problem = await widget.onConfirm(patch);
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _error = problem;
    });
    // The refusal sits under the rows; with a long list it would be below
    // the fold, and the save would look like it had silently done nothing.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.outcome.result;
    final n = _ticked.length;
    final allTicked = _rows.isNotEmpty && n == _rows.length;

    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: result.templateName.isEmpty
                  ? 'Update from document'
                  : 'Update from ${result.templateName}',
              onClose: _saving ? () {} : null,
            ),
            Flexible(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(18.w, 4.h, 18.w, 8.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final w in result.warnings)
                      Padding(
                        padding: EdgeInsets.only(bottom: 8.h),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(PhosphorIconsRegular.warning,
                                size: 16.sp, color: AppColors.warningDeep),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: Text(w,
                                  style: AppText.caption(
                                      color: AppColors.warningDeep)),
                            ),
                          ],
                        ),
                      ),
                    if (_rows.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 10.h),
                        child: Text(
                            'The document matches this lead. There is nothing to update.',
                            style:
                                AppText.body(color: AppColors.textSecondary)),
                      )
                    else ...[
                      Text(
                          'Tick the values to copy onto the lead. Nothing changes until you update.',
                          style: AppText.body(color: AppColors.textMuted)),
                      SizedBox(height: 6.h),
                      _selectAll(allTicked),
                      for (final r in _rows) _rowCard(r),
                    ],
                    if (result.unmapped.isNotEmpty) ...[
                      SizedBox(height: 10.h),
                      Text(
                          'Also read but not set up to import: ${result.unmapped.join(', ')}.',
                          style: AppText.caption()),
                    ],
                    if (_error.isNotEmpty) ...[
                      SizedBox(height: 12.h),
                      Container(
                        width: double.infinity,
                        padding: EdgeInsets.all(12.r),
                        decoration: BoxDecoration(
                            color: AppColors.tintRed,
                            borderRadius: BorderRadius.circular(10.r)),
                        child: Text(_error,
                            style: AppText.captionStrong(
                                color: AppColors.errorDeep)),
                      ),
                    ],
                    SizedBox(height: 6.h),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
              child: Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: _rows.isEmpty ? 'Close' : 'Cancel',
                      ghost: true,
                      onTap: _saving ? null : () => Navigator.of(context).pop(),
                    ),
                  ),
                  if (_rows.isNotEmpty) ...[
                    SizedBox(width: 10.w),
                    Expanded(
                      flex: 2,
                      child: PrimaryButton(
                        label: _saving
                            ? 'Saving…'
                            : n == 0
                                ? 'Update'
                                : 'Update $n field${n == 1 ? '' : 's'}',
                        onTap: _saving || n == 0 ? null : _confirm,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _box(bool value, ValueChanged<bool> onChanged, String semantics) =>
      SizedBox(
        width: 24.w,
        height: 24.w,
        child: Checkbox(
          value: value,
          semanticLabel: semantics,
          activeColor: AppColors.navy,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.compact,
          onChanged: _saving ? null : (v) => onChanged(v ?? false),
        ),
      );

  Widget _selectAll(bool allTicked) {
    void set(bool on) => setState(() {
          _ticked.clear();
          if (on) _ticked.addAll(_rows.map((r) => r.target));
        });
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _saving ? null : () => set(!allTicked),
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8.h),
        child: Row(
          children: [
            _box(allTicked, set, 'Select all'),
            SizedBox(width: 10.w),
            Text('Select all',
                style: AppText.captionStrong(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }

  Widget _rowCard(ScanDiffRow r) {
    final on = _ticked.contains(r.target);
    void set(bool v) => setState(() {
          if (v) {
            _ticked.add(r.target);
          } else {
            _ticked.remove(r.target);
          }
        });
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _saving ? null : () => set(!on),
      child: Container(
        margin: EdgeInsets.only(bottom: 8.h),
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
          color: on ? AppColors.blueSubtle : AppColors.white,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(
              color: on ? const Color(0xFFA6D1FF) : AppColors.borderCard),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _box(on, set, 'Update ${r.label}'),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.label, style: AppText.bodyStrong()),
                  SizedBox(height: 6.h),
                  _valueLine(
                      'Now',
                      !r.known
                          ? 'Not shown on this lead'
                          : (r.current.isEmpty ? 'Empty' : r.current),
                      muted: !r.known || r.current.isEmpty),
                  SizedBox(height: 3.h),
                  _valueLine('From document', r.scanned, strong: true),
                  if (r.lowConfidence) ...[
                    SizedBox(height: 4.h),
                    Text('Hard to read. Check it.',
                        style: AppText.caption(color: AppColors.warningDeep)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _valueLine(String caption, String value,
      {bool muted = false, bool strong = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 104.w,
          child: Text(caption, style: AppText.caption()),
        ),
        Expanded(
          child: Text(value,
              style: strong
                  ? AppText.captionStrong(color: AppColors.textPrimary)
                  : AppText.caption(
                      color: muted
                          ? AppColors.textPlaceholder
                          : AppColors.textSecondary)),
        ),
      ],
    );
  }
}
