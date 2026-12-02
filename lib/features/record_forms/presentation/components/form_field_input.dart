import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../crm/domain/entities/crm_catalog.dart';
import '../../../crm/presentation/components/option_picker_sheet.dart';
import '../../../crm/presentation/sheets/add_sheet_kit.dart';
import '../../application/record_forms_rules.dart';
import '../../domain/entities/record_form.dart';

/// One field of a form (rulebook §9.19.2), built on the same inputs as the
/// "Generate document" dialog and the record forms: [AppTextField] for text,
/// the sheet date / time pickers, the option picker for (multiple) choice.
///
/// [value] is the raw input: a string, a bool for yes/no, a string list for
/// multiple choice. A null [onChanged] renders the stored answer read-only.
///
/// A type this app does not know (a template published by a newer field
/// catalogue) shows an "Open on web" tile instead of a blank input.
class FormFieldInput extends StatefulWidget {
  const FormFieldInput({
    super.key,
    required this.item,
    required this.value,
    this.onChanged,
    this.error,
  });

  final FormItem item;
  final Object? value;
  final ValueChanged<Object?>? onChanged;
  final String? error;

  @override
  State<FormFieldInput> createState() => _FormFieldInputState();
}

class _FormFieldInputState extends State<FormFieldInput> {
  TextEditingController? _ctrl;

  static const _textTypes = {
    'text',
    'textarea',
    'number',
    'decimal',
    'email',
    'phone',
    'url'
  };

  @override
  void initState() {
    super.initState();
    if (_textTypes.contains(widget.item.type)) {
      _ctrl = TextEditingController(
          text: widget.value == null ? '' : '${widget.value}');
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  bool get _readOnly => widget.onChanged == null;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    if (item.isInstruction) return _InstructionTile(text: item.label);
    if (!item.isKnownType) return _OpenOnWebTile(item: item);
    if (_readOnly) return _ReadOnlyAnswer(item: item, value: widget.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _input(item),
        if (item.helpText.isNotEmpty && (widget.error ?? '').isEmpty)
          Padding(
            padding: EdgeInsets.only(top: 4.h, left: 2.w),
            child: Text(item.helpText, style: AppText.caption()),
          ),
      ],
    );
  }

  Widget _input(FormItem item) {
    final error = (widget.error ?? '').isEmpty ? null : widget.error;
    switch (item.type) {
      case 'boolean':
        return _YesNo(
          label: item.label,
          required: item.required,
          value: widget.value == true,
          error: error,
          onChanged: (v) => widget.onChanged?.call(v),
        );
      case 'date':
      case 'datetime':
        final withTime = item.type == 'datetime';
        final current = DateTime.tryParse('${widget.value ?? ''}');
        return AppTextField(
          label: item.label,
          required: item.required,
          readOnly: true,
          value: current == null
              ? ''
              : withTime
                  ? '${sheetDateLabel(current)} · ${sheetTimeLabel(TimeOfDay.fromDateTime(current))}'
                  : sheetDateLabel(current),
          hint: withTime ? 'Pick a date and time' : 'Pick a date',
          suffixIcon: PhosphorIconsRegular.calendarBlank,
          errorText: error,
          onTap: () => _pickDate(withTime: withTime),
        );
      case 'dropdown':
      case 'multi_select':
        final multi = item.type == 'multi_select';
        final selected = multi
            ? {
                for (final v
                    in (widget.value is List ? widget.value as List : const []))
                  '$v'
              }
            : {if (!isBlankValue(widget.value)) '${widget.value}'};
        return AppTextField(
          label: item.label,
          required: item.required,
          readOnly: true,
          value: selected.join(', '),
          hint: multi
              ? 'Select all that apply'
              : 'Select ${item.label.toLowerCase()}',
          suffixIcon: PhosphorIconsRegular.caretDown,
          errorText: error,
          onTap: () => _pickChoice(multi: multi, selected: selected),
        );
      default:
        final numeric = item.type == 'number' || item.type == 'decimal';
        return AppTextField(
          label: item.label,
          required: item.required,
          controller: _ctrl,
          multiline: item.type == 'textarea',
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(
                  decimal: true, signed: true)
              : switch (item.type) {
                  'email' => TextInputType.emailAddress,
                  'phone' => TextInputType.phone,
                  'url' => TextInputType.url,
                  _ => null,
                },
          errorText: error,
          onChanged: (v) => widget.onChanged?.call(v),
        );
    }
  }

  Future<void> _pickDate({required bool withTime}) async {
    // A closing picker hands focus back to the last text box — let go first.
    FocusManager.instance.primaryFocus?.unfocus();
    final raw = '${widget.value ?? ''}';
    final current = DateTime.tryParse(raw);
    final day = await pickSheetDate(context, raw);
    if (day == null || !mounted) return;
    if (!withTime) {
      widget.onChanged?.call(sheetIsoDate(day));
      return;
    }
    final picked = await pickSheetTime(context,
        current == null ? '' : sheetTimeLabel(TimeOfDay.fromDateTime(current)));
    if (!mounted) return;
    final time = picked ??
        (current == null
            ? const TimeOfDay(hour: 0, minute: 0)
            : TimeOfDay.fromDateTime(current));
    widget.onChanged?.call('${sheetIsoDate(day)}T${sheetTimeLabel(time)}:00');
  }

  Future<void> _pickChoice(
      {required bool multi, required Set<String> selected}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showOptionPicker(
      context: context,
      title: widget.item.label,
      options: [
        for (final c in widget.item.choices) CatalogOption(id: c, name: c)
      ],
      selected: selected,
      multi: multi,
    );
    if (picked == null || !mounted) return;
    if (multi) {
      // Keep the template's order, not the tap order.
      widget.onChanged?.call([
        for (final c in widget.item.choices)
          if (picked.contains(c)) c
      ]);
    } else if (picked.isNotEmpty) {
      widget.onChanged?.call(picked.first);
    }
  }
}

class _YesNo extends StatelessWidget {
  const _YesNo({
    required this.label,
    required this.required,
    required this.value,
    required this.onChanged,
    this.error,
  });

  final String label;
  final bool required;
  final bool value;
  final String? error;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(TextSpan(
                    text: label,
                    style: AppText.bodyStrong(),
                    children: [
                      if (required)
                        TextSpan(
                            text: ' *',
                            style: AppText.bodyStrong(color: AppColors.error)),
                    ])),
              ),
              Switch.adaptive(value: value, onChanged: onChanged),
            ],
          ),
          if (error != null)
            Text(error!, style: AppText.caption(color: AppColors.error)),
        ],
      );
}

class _InstructionTile extends StatelessWidget {
  const _InstructionTile({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(10.w),
        decoration: BoxDecoration(
            color: AppColors.bgChipGrey,
            borderRadius: BorderRadius.circular(10.r)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(PhosphorIconsRegular.info,
                size: 16.sp, color: AppColors.textSecondary),
            SizedBox(width: 8.w),
            Expanded(child: Text(text, style: AppText.body())),
          ],
        ),
      );
}

/// A field this app cannot fill (newer field catalogue) — §B10 version tolerance.
class _OpenOnWebTile extends StatelessWidget {
  const _OpenOnWebTile({required this.item});
  final FormItem item;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(10.w),
        decoration: BoxDecoration(
          color: AppColors.tintAmber,
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(PhosphorIconsRegular.globe,
                size: 16.sp, color: AppColors.warningDeep),
            SizedBox(width: 8.w),
            Expanded(
              child: Text(
                '${item.label}${item.required ? ' *' : ''} — open this form on the web to fill this field. '
                'This version of the app cannot show it yet.',
                style: AppText.body(),
              ),
            ),
          ],
        ),
      );
}

class _ReadOnlyAnswer extends StatelessWidget {
  const _ReadOnlyAnswer({required this.item, required this.value});
  final FormItem item;
  final Object? value;

  String get _text {
    if (isBlankValue(value)) return '—';
    final v = value;
    switch (item.type) {
      case 'boolean':
        return v == true ? 'Yes' : 'No';
      case 'multi_select':
        return v is List ? v.join(', ') : '$v';
      case 'date':
        final d = DateTime.tryParse('$v');
        return d == null ? '$v' : sheetDateLabel(d);
      case 'datetime':
        final d = DateTime.tryParse('$v');
        return d == null
            ? '$v'
            : '${sheetDateLabel(d)} · ${sheetTimeLabel(TimeOfDay.fromDateTime(d))}';
    }
    return '$v';
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.label, style: AppText.caption()),
          SizedBox(height: 3.h),
          Text(_text, style: AppText.body()),
        ],
      );
}
