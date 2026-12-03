import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_text_styles.dart';
import '../../../core/network/app_error.dart';
import '../../../core/utils/upload_rules.dart';
import '../../../core/widgets/app_bottom_sheet.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/primary_button.dart';
import '../application/doc_scan_providers.dart';
import '../domain/doc_scan.dart';

/// Scan a document to fill a lead (rulebook §5.8) — the mobile twin of the
/// webapp's `ScanDocumentDialog`.
///
/// The person picks the document type, takes a photo or uploads a file, ticks
/// consent, and the server reads it. Government ID numbers are never read and
/// the image is never stored.
///
/// Resolves to the finished scan once it has at least one value; null when the
/// sheet is closed without one. [leadId] is required for an update.
Future<ScanOutcome?> showScanDocumentSheet(
  BuildContext context, {
  required bool forUpdate,
  String? leadId,
}) {
  return showClozrSheet<ScanOutcome>(
    context: context,
    builder: (_) => _ScanDocumentSheet(forUpdate: forUpdate, leadId: leadId),
  );
}

class _ScanDocumentSheet extends ConsumerStatefulWidget {
  const _ScanDocumentSheet({required this.forUpdate, this.leadId});

  final bool forUpdate;
  final String? leadId;

  @override
  ConsumerState<_ScanDocumentSheet> createState() => _ScanDocumentSheetState();
}

class _ScanDocumentSheetState extends ConsumerState<_ScanDocumentSheet> {
  final _password = TextEditingController();
  final _scroll = ScrollController();

  String? _templateKey;
  ScanFile? _front;
  ScanFile? _back;
  bool _consent = false;

  /// A problem with the picked file (too large, wrong type, camera refused).
  String _fileError = '';

  /// Null while idle; otherwise where the running scan stands.
  ScanPhase? _phase;

  /// Why the last scan did not produce values.
  String _scanError = '';

  /// A read that finished with nothing usable — kept for its warnings.
  ScanResult? _empty;

  /// Set when the sheet goes away, so a read still in flight stops quietly.
  bool _closed = false;

  bool get _busy => _phase != null;

  @override
  void dispose() {
    _closed = true;
    _password.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Brings the message under the form into view. On a tall sheet (several
  /// document types, a PDF password box) it would otherwise appear below the
  /// fold, and the read would look like it had silently done nothing.
  void _revealMessage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  void _clearOutcome() {
    _scanError = '';
    _empty = null;
  }

  void _setFile({required bool back, ScanFile? file}) {
    setState(() {
      _fileError = '';
      _clearOutcome();
      if (back) {
        _back = file;
      } else {
        _front = file;
      }
    });
  }

  Future<void> _takePhoto({required bool back}) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      // Capped so a 12 MP camera frame does not become a slow multi-megabyte
      // upload; the server reads at up to 4.5 MP anyway.
      final shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 2600,
        maxHeight: 2600,
        imageQuality: 90,
      );
      if (shot == null || !mounted) return; // cancelled
      final size = await File(shot.path).length();
      if (!mounted) return;
      // The camera's own file name is a long random id; show something a
      // person can read, keeping the real extension.
      final dot = shot.name.lastIndexOf('.');
      final ext = dot < 0 ? 'jpg' : shot.name.substring(dot + 1).toLowerCase();
      final name = back ? 'Back side photo.$ext' : 'Document photo.$ext';
      _accept(
          back: back, file: ScanFile(path: shot.path, name: name, size: size));
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _fileError = e.code == 'camera_access_denied'
          ? 'Camera access is off. Allow it in Settings, or upload a file instead.'
          : 'Could not open the camera. Upload a file instead.');
    }
  }

  Future<void> _uploadFile({required bool back}) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: kScanExtensions,
        withData: false, // path only — a large file should not sit in memory
      );
    } on PlatformException {
      if (mounted) {
        setState(() => _fileError = 'Could not open the file picker.');
      }
      return;
    }
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final f = picked.files.first;
    if (f.path == null) {
      setState(() => _fileError = 'This file could not be opened.');
      return;
    }
    _accept(
        back: back, file: ScanFile(path: f.path!, name: f.name, size: f.size));
  }

  void _accept({required bool back, required ScanFile file}) {
    final problem = scanFileProblem(file.name, file.size);
    if (problem.isNotEmpty) {
      setState(() => _fileError = problem);
      return;
    }
    _setFile(back: back, file: file);
  }

  Future<void> _read(DocTemplate template) async {
    final front = _front;
    if (front == null || !_consent || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final back = template.needsBack ? _back : null;
    final isPdf = front.isPdf || (back?.isPdf ?? false);
    setState(() {
      _fileError = '';
      _clearOutcome();
      _phase = ScanPhase.uploading;
    });
    try {
      final result = await runDocumentScan(
        ref.read(docScanRemoteProvider),
        templateKey: template.key,
        front: front,
        back: back,
        password: isPdf ? _password.text : '',
        forUpdate: widget.forUpdate,
        leadId: widget.leadId,
        onPhase: (p) {
          if (mounted) setState(() => _phase = p);
        },
        isCancelled: () => _closed,
      );
      if (!mounted) return;
      if (result.fields.isNotEmpty) {
        Navigator.of(context)
            .pop(ScanOutcome(result: result, consent: _consent));
        return;
      }
      // Nothing usable: stay here with the server's warnings.
      setState(() {
        _phase = null;
        _empty = result;
      });
      _revealMessage();
    } on ScanCancelled {
      // The sheet is gone; nothing to show.
    } on ScanFailure catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = null;
        _scanError = e.message;
      });
      _revealMessage();
    }
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(enabledDocTemplatesProvider);
    final templates = templatesAsync.valueOrNull ?? const <DocTemplate>[];
    final template =
        templates.where((t) => t.key == _templateKey).firstOrNull ??
            templates.firstOrNull;
    final canRead = template != null && _front != null && _consent && !_busy;

    return PopScope(
      // A read in flight is not abandoned by a stray swipe or back press.
      canPop: !_busy,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(
              title: widget.forUpdate
                  ? 'Update from a document'
                  : 'Fill from a document',
              onClose: _busy ? () {} : null,
            ),
            Flexible(
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.fromLTRB(18.w, 4.h, 18.w, 8.h),
                child: templatesAsync.isLoading
                    ? _note('Loading document types…')
                    : templatesAsync.hasError
                        ? _loadError(templatesAsync.error!)
                        : templates.isEmpty
                            ? _noTypes()
                            : _form(templates, template!),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
              child: Row(
                children: [
                  Expanded(
                    child: PrimaryButton(
                      label: 'Cancel',
                      ghost: true,
                      onTap: _busy ? null : () => Navigator.of(context).pop(),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    flex: 2,
                    child: PrimaryButton(
                      label: switch (_phase) {
                        ScanPhase.uploading => 'Uploading…',
                        ScanPhase.reading => 'Reading…',
                        null => 'Read document',
                      },
                      icon: _busy ? null : PhosphorIconsBold.scan,
                      onTap: canRead ? () => _read(template) : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _note(String text, {Color? color}) => Padding(
        padding: EdgeInsets.symmetric(vertical: 18.h),
        child: Text(text,
            style: AppText.body(color: color ?? AppColors.textMuted)),
      );

  Widget _loadError(Object error) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _note(
              error is AppError && error.message.isNotEmpty
                  ? error.message
                  : 'Could not load document types.',
              color: AppColors.error),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => ref.invalidate(enabledDocTemplatesProvider),
            child: Text('Try again',
                style: AppText.bodyStrong(color: AppColors.navy)),
          ),
          SizedBox(height: 12.h),
        ],
      );

  Widget _noTypes() => Padding(
        padding: EdgeInsets.symmetric(vertical: 14.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(PhosphorIconsRegular.info,
                size: 18.sp, color: AppColors.textLabelAlt),
            SizedBox(width: 10.w),
            Expanded(
              child: Text(
                  'No document types are turned on yet. An admin can turn them '
                  'on in the web app, under Settings › CRM › Document scanning.',
                  style: AppText.body(color: AppColors.textSecondary)),
            ),
          ],
        ),
      );

  Widget _form(List<DocTemplate> templates, DocTemplate template) {
    final needsBack = template.needsBack;
    final isPdf =
        (_front?.isPdf ?? false) || (needsBack && (_back?.isPdf ?? false));
    final empty = _empty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Document type'),
        SizedBox(height: 8.h),
        Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: [
            for (final t in templates)
              ChoiceChip(
                label: Text(t.name),
                selected: t.key == template.key,
                onSelected: _busy
                    ? null
                    : (_) => setState(() {
                          _templateKey = t.key;
                          _clearOutcome();
                        }),
              ),
          ],
        ),
        if (template.description.isNotEmpty) ...[
          SizedBox(height: 8.h),
          Text(template.description, style: AppText.caption()),
        ],
        SizedBox(height: 16.h),
        _filePick(
          label: needsBack ? 'Front side' : 'Document',
          file: _front,
          back: false,
        ),
        if (needsBack) ...[
          SizedBox(height: 14.h),
          _filePick(
            label: 'Back side (optional — has the address and QR code)',
            file: _back,
            back: true,
          ),
        ],
        if (_fileError.isNotEmpty) ...[
          SizedBox(height: 8.h),
          Text(_fileError, style: AppText.caption(color: AppColors.error)),
        ],
        if (isPdf) ...[
          SizedBox(height: 16.h),
          AppTextField(
            label: 'PDF password (if it has one)',
            controller: _password,
            readOnly: _busy,
            keyboardType: TextInputType.visiblePassword,
          ),
          SizedBox(height: 4.h),
          Text('Used once to open the file. It is not saved.',
              style: AppText.caption()),
        ],
        SizedBox(height: 16.h),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _busy ? null : () => setState(() => _consent = !_consent),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24.w,
                height: 24.w,
                child: Checkbox(
                  value: _consent,
                  activeColor: AppColors.navy,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                  onChanged: _busy
                      ? null
                      : (v) => setState(() => _consent = v ?? false),
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Text(
                    'The person has agreed to their details being taken from '
                    'this document by an AI service.',
                    style: AppText.body(color: AppColors.textSecondary)),
              ),
            ],
          ),
        ),
        SizedBox(height: 10.h),
        Text(
            'The document is read by an AI service (Google Gemini). ID numbers '
            '(Aadhaar, PAN, licence, passport, voter ID) are never saved, and '
            'the image is not stored.',
            style: AppText.caption()),
        if (_scanError.isNotEmpty) ...[
          SizedBox(height: 12.h),
          _alert([
            Text(_scanError,
                style: AppText.captionStrong(color: AppColors.errorDeep)),
          ]),
        ],
        if (empty != null) ...[
          SizedBox(height: 12.h),
          _alert([
            Text('Nothing could be read from this document.',
                style: AppText.captionStrong(color: AppColors.errorDeep)),
            for (final w in empty.warnings) ...[
              SizedBox(height: 4.h),
              Text(w, style: AppText.caption(color: AppColors.textSecondary)),
            ],
          ]),
        ],
        SizedBox(height: 6.h),
      ],
    );
  }

  Widget _label(String text) =>
      Text(text, style: AppText.captionStrong(color: AppColors.textSecondary));

  Widget _alert(List<Widget> children) => Container(
        width: double.infinity,
        padding: EdgeInsets.all(12.r),
        decoration: BoxDecoration(
            color: AppColors.tintRed,
            borderRadius: BorderRadius.circular(10.r)),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: children),
      );

  /// One page of the document: the two ways to add it, or the picked file.
  Widget _filePick({
    required String label,
    required ScanFile? file,
    required bool back,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        SizedBox(height: 8.h),
        if (file == null)
          Row(
            children: [
              Expanded(
                child: _pickButton(
                  icon: PhosphorIconsRegular.camera,
                  label: 'Take photo',
                  onTap: () => _takePhoto(back: back),
                ),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: _pickButton(
                  icon: PhosphorIconsRegular.uploadSimple,
                  label: 'Upload file',
                  onTap: () => _uploadFile(back: back),
                ),
              ),
            ],
          )
        else
          Container(
            padding: EdgeInsets.fromLTRB(12.w, 10.h, 6.w, 10.h),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(12.r),
              border: Border.all(color: AppColors.borderCard),
            ),
            child: Row(
              children: [
                Icon(
                    file.isPdf
                        ? PhosphorIconsRegular.filePdf
                        : PhosphorIconsRegular.image,
                    size: 20.sp,
                    color: AppColors.navy),
                SizedBox(width: 10.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(file.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.bodyStrong()),
                      SizedBox(height: 1.h),
                      Text(formatUploadBytes(file.size),
                          style: AppText.caption()),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      _busy ? null : () => _setFile(back: back, file: null),
                  icon: Icon(PhosphorIconsRegular.x,
                      size: 18.sp, color: AppColors.textLabelAlt),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pickButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _busy ? null : onTap,
      child: Container(
        height: 46.h,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: AppColors.borderInput),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18.sp, color: AppColors.navy),
            SizedBox(width: 8.w),
            Text(label, style: AppText.bodyStrong(color: AppColors.navy)),
          ],
        ),
      ),
    );
  }
}
