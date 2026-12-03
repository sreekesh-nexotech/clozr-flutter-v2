import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:just_audio/just_audio.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../application/channels_rules.dart';
import '../../application/providers/channels_providers.dart';
import '../../domain/entities/chat.dart';

/// A file in a message: an image thumbnail, a voice note player, or a file
/// tile. Signed URLs live 5 minutes, so an expired one is re-signed through
/// `attachments/{id}/url/` before use.
class AttachmentView extends ConsumerStatefulWidget {
  const AttachmentView({super.key, required this.attachment});
  final ChatAttachment attachment;

  @override
  ConsumerState<AttachmentView> createState() => _AttachmentViewState();
}

class _AttachmentViewState extends ConsumerState<AttachmentView> {
  late ChatAttachment _a = widget.attachment;

  @override
  void didUpdateWidget(covariant AttachmentView old) {
    super.didUpdateWidget(old);
    if (old.attachment != widget.attachment) _a = widget.attachment;
  }

  Future<String?> _freshUrl() async {
    if (!_a.urlExpired()) return _a.url;
    try {
      final signed =
          await ref.read(channelsRepositoryProvider).attachmentUrl(_a.attachmentId);
      if (mounted) setState(() => _a = signed);
      return signed.url;
    } on Object {
      return null;
    }
  }

  Future<void> _openExternally() async {
    final url = await _freshUrl();
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    if (a.status == AttachmentStatus.processing) {
      return _tile(
        icon: PhosphorIconsRegular.hourglassMedium,
        title: a.isAudio ? 'Voice note' : a.name,
        subtitle: 'Processing…',
      );
    }
    if (a.status == AttachmentStatus.failed) {
      return _tile(
        icon: PhosphorIconsRegular.warningCircle,
        title: a.name.isEmpty ? 'File' : a.name,
        subtitle: "Couldn't process this file",
      );
    }
    if (a.isAudio) {
      return VoiceNotePlayer(
          resolveUrl: _freshUrl,
          duration: a.durationMs == null
              ? null
              : Duration(milliseconds: a.durationMs!));
    }
    if (a.isImage && a.url != null) {
      return GestureDetector(
        onTap: () => _showImage(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10.r),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 240.w, maxHeight: 220.h),
            child: Image.network(
              a.url!,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) {
                // Most likely an expired signature: re-sign once.
                if (a.urlExpired()) unawaited(_freshUrl());
                return _tile(
                    icon: PhosphorIconsRegular.image,
                    title: a.name,
                    subtitle: fileSize(a.sizeBytes));
              },
              loadingBuilder: (c, child, progress) => progress == null
                  ? child
                  : Container(
                      width: 200.w,
                      height: 140.h,
                      color: AppColors.bgSubtle,
                    ),
            ),
          ),
        ),
      );
    }
    return _tile(
      icon: PhosphorIconsRegular.fileText,
      title: a.name.isEmpty ? 'File' : a.name,
      subtitle: fileSize(a.sizeBytes),
      onTap: _openExternally,
    );
  }

  void _showImage(BuildContext context) {
    showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                child: Image.network(_a.url ?? '', fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(ctx).top + 8,
              right: 8,
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Open',
                    onPressed: _openExternally,
                    icon: const Icon(PhosphorIconsRegular.arrowSquareOut,
                        color: Colors.white),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(ctx).pop(),
                    icon: const Icon(PhosphorIconsRegular.x,
                        color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
      {required IconData icon,
      required String title,
      String? subtitle,
      VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10.r),
      child: Container(
        constraints: BoxConstraints(maxWidth: 280.w),
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(color: AppColors.borderCardSoft),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 20.sp, color: AppColors.textSecondary),
            SizedBox(width: 8.w),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.custom(size: 13, weight: FontWeight.w600)),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(subtitle, style: AppText.micro()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Play / pause with progress for a voice note or audio file.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({super.key, required this.resolveUrl, this.duration});
  final Future<String?> Function() resolveUrl;
  final Duration? duration;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  AudioPlayer? _player;
  bool _loading = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final existing = _player;
    if (existing != null) {
      if (existing.playing) {
        await existing.pause();
      } else {
        if (existing.processingState == ProcessingState.completed) {
          await existing.seek(Duration.zero);
        }
        unawaited(existing.play());
      }
      return;
    }
    setState(() => _loading = true);
    final url = await widget.resolveUrl();
    if (!mounted) return;
    if (url == null) {
      setState(() => _loading = false);
      return;
    }
    final p = AudioPlayer();
    try {
      await p.setUrl(url);
    } on Object {
      await p.dispose();
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!mounted) {
      await p.dispose();
      return;
    }
    setState(() {
      _player = p;
      _loading = false;
    });
    unawaited(p.play());
  }

  @override
  Widget build(BuildContext context) {
    final p = _player;
    return Container(
      constraints: BoxConstraints(maxWidth: 260.w),
      padding: EdgeInsets.fromLTRB(4.w, 4.h, 12.w, 4.h),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.borderCardSoft),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StreamBuilder<PlayerState>(
            stream: p?.playerStateStream,
            builder: (context, snap) {
              final playing = snap.data?.playing ?? false;
              final done =
                  snap.data?.processingState == ProcessingState.completed;
              return IconButton(
                tooltip: playing && !done ? 'Pause' : 'Play',
                visualDensity: VisualDensity.compact,
                onPressed: _loading ? null : _toggle,
                icon: _loading
                    ? SizedBox(
                        width: 18.w,
                        height: 18.w,
                        child: const CircularProgressIndicator(strokeWidth: 2))
                    : Icon(
                        playing && !done
                            ? PhosphorIconsFill.pause
                            : PhosphorIconsFill.play,
                        size: 20.sp,
                        color: AppColors.navy),
              );
            },
          ),
          SizedBox(
            width: 120.w,
            child: StreamBuilder<Duration>(
              stream: p?.positionStream,
              builder: (context, snap) {
                final total = p?.duration ?? widget.duration ?? Duration.zero;
                final pos = snap.data ?? Duration.zero;
                final v = total.inMilliseconds == 0
                    ? 0.0
                    : (pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
                return LinearProgressIndicator(
                  value: v,
                  minHeight: 3,
                  backgroundColor: AppColors.borderCardSoft,
                  color: AppColors.navy,
                );
              },
            ),
          ),
          SizedBox(width: 8.w),
          StreamBuilder<Duration>(
            stream: p?.positionStream,
            builder: (context, snap) {
              final total = p?.duration ?? widget.duration;
              final pos = snap.data;
              final shown = (p != null && pos != null && pos > Duration.zero)
                  ? pos
                  : total;
              return Text(shown == null ? '0:00' : durationLabel(shown),
                  style: AppText.micro(color: AppColors.textSecondary));
            },
          ),
        ],
      ),
    );
  }
}
