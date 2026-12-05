import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:image_picker/image_picker.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/utils/attachment_link.dart';
import '../../../../core/utils/upload_rules.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../application/record_forms_rules.dart';
import '../../domain/entities/record_form.dart';

/// A file picked on the device, ready to upload.
typedef PickedFormFile = ({String path, String name, int size});

/// Picks one file for [item]: a sheet offering Take photo / Choose photo (when
/// the field takes images) and Choose file (limited to the field's kinds).
/// `null` when cancelled. Throws only what the native pickers throw.
typedef FormFilePicker = Future<PickedFormFile?> Function(
    BuildContext context, FormItem item);

/// The upload in flight on a field: its file name and progress (0–1).
typedef FormFileUpload = ({String name, double progress});

/// A form's File field (rulebook §9.19.2, v1.29): the uploaded files —
/// images as thumbnails (tap to enlarge), others as rows (tap to open) — and,
/// while the form is editable, Add file and a remove ✕ per file.
///
/// Files never go through the answers PATCH: [onAdd] / [onRemove] hand the
/// work to the sheet, which uses the files endpoints.
class FormFileField extends StatelessWidget {
  const FormFileField({
    super.key,
    required this.item,
    required this.files,
    this.editable = false,
    this.error,
    this.uploading,
    this.onAdd,
    this.onRemove,
  });

  final FormItem item;
  final List<FormFile> files;
  final bool editable;
  final String? error;
  final FormFileUpload? uploading;
  final VoidCallback? onAdd;
  final ValueChanged<FormFile>? onRemove;

  bool get _full => files.length >= item.maxFiles;

  @override
  Widget build(BuildContext context) {
    final images = [for (final f in files) if (f.isImage) f];
    final others = [for (final f in files) if (!f.isImage) f];
    final hasError = (error ?? '').isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(TextSpan(
            text: item.label,
            style: AppText.bodyStrong(),
            children: [
              if (item.required && editable)
                TextSpan(
                    text: ' *',
                    style: AppText.bodyStrong(color: AppColors.error)),
            ])),
        SizedBox(height: 2.h),
        Text('${files.length} / ${item.maxFiles} · ${acceptLabel(item.accept)}',
            style: AppText.caption()),
        if (files.isEmpty && !editable)
          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: Text('No files', style: AppText.bodyMuted()),
          ),
        if (images.isNotEmpty) ...[
          SizedBox(height: 8.h),
          Wrap(spacing: 8.w, runSpacing: 8.h, children: [
            for (final f in images)
              _Thumb(
                file: f,
                onTap: () => _showImage(context, f),
                onRemove: editable && onRemove != null
                    ? () => _confirmRemove(context, f)
                    : null,
              ),
          ]),
        ],
        for (final f in others)
          _FileRow(
            file: f,
            onTap: () => _open(context, f),
            onRemove: editable && onRemove != null
                ? () => _confirmRemove(context, f)
                : null,
          ),
        if (uploading case final u?)
          Padding(
            padding: EdgeInsets.only(top: 8.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Uploading ${u.name}…', style: AppText.caption()),
                SizedBox(height: 4.h),
                LinearProgressIndicator(
                    value: u.progress <= 0 ? null : u.progress,
                    minHeight: 4.h),
              ],
            ),
          ),
        if (editable && !_full && uploading == null && onAdd != null)
          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: TextButton.icon(
              onPressed: onAdd,
              icon: Icon(PhosphorIconsRegular.paperclip, size: 18.sp),
              label: Text(files.isEmpty ? 'Add file' : 'Add another'),
            ),
          ),
        if (hasError)
          Padding(
            padding: EdgeInsets.only(top: 4.h),
            child:
                Text(error!, style: AppText.caption(color: AppColors.error)),
          )
        else if (item.helpText.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(top: 4.h, left: 2.w),
            child: Text(item.helpText, style: AppText.caption()),
          ),
      ],
    );
  }

  Future<void> _confirmRemove(BuildContext context, FormFile f) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Remove this file?'),
            content: Text(f.name),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: const Text('Cancel')),
              TextButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  child:
                      Text('Remove', style: TextStyle(color: AppColors.error))),
            ],
          ),
        ) ==
        true;
    if (ok) onRemove?.call(f);
  }

  Future<void> _open(BuildContext context, FormFile f) async {
    final problem = await openAttachment(f.url);
    if (problem != null && context.mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(problem)));
    }
  }

  Future<void> _showImage(BuildContext context, FormFile f) => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: Stack(children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.network(f.url,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => Text(
                          'Could not load the image. Reopen the form to refresh it.',
                          style: AppText.body(color: Colors.white))),
                ),
              ),
            ),
            SafeArea(
              child: Row(children: [
                IconButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(Icons.close, color: Colors.white)),
                Expanded(
                    child: Text(f.name,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(color: Colors.white))),
                IconButton(
                    tooltip: 'Open',
                    onPressed: () => _open(ctx, f),
                    icon: const Icon(Icons.open_in_new, color: Colors.white)),
              ]),
            ),
          ]),
        ),
      );
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.file, required this.onTap, this.onRemove});
  final FormFile file;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final side = 84.w;
    return SizedBox(
      width: side,
      height: side,
      child: Stack(children: [
        Positioned.fill(
          child: GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10.r),
              child: Image.network(
                file.url,
                key: ValueKey('form-file-thumb-${file.attachmentId}'),
                fit: BoxFit.cover,
                cacheWidth: 300,
                errorBuilder: (_, __, ___) => Container(
                  color: AppColors.bgChipGrey,
                  alignment: Alignment.center,
                  child: Icon(PhosphorIconsRegular.image,
                      color: AppColors.textMuted, size: 24.sp),
                ),
              ),
            ),
          ),
        ),
        if (onRemove != null)
          Positioned(
            top: 2,
            right: 2,
            child: _RemoveButton(name: file.name, onTap: onRemove!),
          ),
      ]),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({required this.file, required this.onTap, this.onRemove});
  final FormFile file;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(top: 8.h),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10.r),
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
            decoration: BoxDecoration(
              color: AppColors.bgChipGrey,
              borderRadius: BorderRadius.circular(10.r),
            ),
            child: Row(children: [
              Icon(attachmentIcon(splitFileName(file.name).ext),
                  size: 20.sp, color: AppColors.navy),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(file.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.bodyStrong()),
                    if (file.sizeBytes > 0)
                      Text(formatUploadBytes(file.sizeBytes),
                          style: AppText.caption()),
                  ],
                ),
              ),
              if (onRemove != null)
                _RemoveButton(name: file.name, onTap: onRemove!),
            ]),
          ),
        ),
      );
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.name, required this.onTap});
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Remove $name',
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.all(4.w),
            decoration: const BoxDecoration(
                color: Colors.black54, shape: BoxShape.circle),
            child: Icon(Icons.close, size: 14.sp, color: Colors.white),
          ),
        ),
      );
}

/// The default [FormFilePicker]: camera and gallery through the system
/// (`image_picker` — no CAMERA permission needed on Android) when the field
/// takes images, and the file picker limited to the field's extensions.
Future<PickedFormFile?> pickFormFile(BuildContext context, FormItem item) async {
  final takesImages = item.accept.contains('image');
  final choice = await showClozrSheet<String>(
    context: context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetHeader(title: 'Add to ${item.label}'),
        Padding(
          padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 24.h),
          child: Column(children: [
            if (takesImages) ...[
              _option(ctx, PhosphorIconsRegular.camera, 'Take photo', 'camera'),
              _option(ctx, PhosphorIconsRegular.image, 'Choose photo',
                  'gallery'),
            ],
            _option(ctx, PhosphorIconsRegular.paperclip, 'Choose file', 'file'),
          ]),
        ),
      ],
    ),
  );
  switch (choice) {
    case 'camera':
    case 'gallery':
      final x = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        // Keeps a phone photo well under the 10 MB cap.
        imageQuality: 85,
        maxWidth: 2560,
        maxHeight: 2560,
      );
      if (x == null) return null;
      return (path: x.path, name: x.name, size: await File(x.path).length());
    case 'file':
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: allowedExtensionsFor(item.accept),
        withData: false, // a path only — a large file must not sit in memory
      );
      final f = result?.files.singleOrNull;
      if (f == null || f.path == null) return null;
      return (path: f.path!, name: f.name, size: f.size);
  }
  return null;
}

Widget _option(BuildContext ctx, IconData icon, String label, String value) =>
    ListTile(
      leading: Icon(icon, color: AppColors.navy),
      title: Text(label, style: AppText.bodyStrong()),
      onTap: () => Navigator.of(ctx).pop(value),
    );
