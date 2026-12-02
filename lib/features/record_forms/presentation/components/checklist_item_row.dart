import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/utils/relative_time.dart';
import '../../domain/entities/record_form.dart';

/// One checklist item (rulebook §9.19.2): the tick, its note, and who ticked
/// it when (stamped by the server). An item whose note is required asks for it
/// before the tick is sent. A null [onTick] renders it read-only.
class ChecklistItemRow extends StatefulWidget {
  const ChecklistItemRow({
    super.key,
    required this.item,
    this.tick,
    this.tickedBy = '',
    this.onTick,
    this.error,
  });

  final FormItem item;
  final ChecklistTick? tick;

  /// The name of whoever ticked it ('' when unknown).
  final String tickedBy;
  final void Function(bool checked, String note)? onTick;
  final String? error;

  @override
  State<ChecklistItemRow> createState() => _ChecklistItemRowState();
}

class _ChecklistItemRowState extends State<ChecklistItemRow> {
  late final TextEditingController _note =
      TextEditingController(text: widget.tick?.note ?? '');
  bool _askNote = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String get _mode => widget.item.note ?? 'none';

  void _toggle(bool next) {
    if (next && _mode == 'required' && _note.text.trim().isEmpty) {
      setState(() => _askNote = true);
      return;
    }
    widget.onTick?.call(next, _mode == 'none' ? '' : _note.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final checked = widget.tick?.checked ?? false;
    final editable = widget.onTick != null;
    final at = DateTime.tryParse(widget.tick?.at ?? '');
    final showNote = editable &&
        _mode != 'none' &&
        (_askNote || _mode == 'optional' || _note.text.isNotEmpty);
    return Container(
      padding: EdgeInsets.symmetric(vertical: 10.h),
      decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.borderCardSoft))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (editable)
                SizedBox(
                  width: 28.w,
                  height: 24.h,
                  child: Checkbox(
                    value: checked,
                    onChanged: (v) => _toggle(v ?? false),
                    activeColor: AppColors.navy,
                  ),
                )
              else
                Padding(
                  padding: EdgeInsets.only(top: 2.h, right: 6.w),
                  child: Icon(
                    checked
                        ? PhosphorIconsFill.checkCircle
                        : PhosphorIconsRegular.circle,
                    size: 18.sp,
                    color:
                        checked ? AppColors.success : AppColors.textPlaceholder,
                  ),
                ),
              SizedBox(width: 6.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(TextSpan(
                        text: widget.item.label,
                        style: AppText.body(),
                        children: [
                          if (_mode == 'required')
                            TextSpan(
                                text: '  · note required',
                                style: AppText.caption()),
                        ])),
                    if (widget.item.helpText.isNotEmpty)
                      Text(widget.item.helpText, style: AppText.caption()),
                    if (checked && (at != null || widget.tickedBy.isNotEmpty))
                      Text(
                        [
                          'Ticked',
                          if (widget.tickedBy.isNotEmpty)
                            'by ${widget.tickedBy}',
                          if (at != null) '· ${fmtDay(at.toLocal())}',
                        ].join(' '),
                        style: AppText.caption(),
                      ),
                    if (!editable && (widget.tick?.note ?? '').isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: 3.h),
                        child:
                            Text(widget.tick!.note, style: AppText.bodyMuted()),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (showNote)
            Padding(
              padding: EdgeInsets.only(left: 34.w, top: 6.h),
              child: TextField(
                controller: _note,
                minLines: 1,
                maxLines: 3,
                maxLength: 2000,
                decoration: InputDecoration(
                  isDense: true,
                  counterText: '',
                  hintText: _mode == 'required'
                      ? 'Add the note this item needs, then tick it'
                      : 'Note (optional)',
                  hintStyle: AppText.caption(),
                ),
                onChanged: (_) => setState(() {}),
                onEditingComplete: () {
                  if (checked &&
                      _note.text.trim() != (widget.tick?.note ?? '')) {
                    widget.onTick?.call(true, _note.text.trim());
                  }
                  FocusManager.instance.primaryFocus?.unfocus();
                },
              ),
            ),
          if ((widget.error ?? '').isNotEmpty)
            Padding(
              padding: EdgeInsets.only(left: 34.w, top: 4.h),
              child: Text(widget.error!,
                  style: AppText.caption(color: AppColors.error)),
            ),
        ],
      ),
    );
  }
}
