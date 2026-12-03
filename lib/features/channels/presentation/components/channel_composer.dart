import 'dart:async';
import 'dart:io';

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:path_provider/path_provider.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:record/record.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/channels_rules.dart';
import '../../application/providers/channels_providers.dart';
import '../../domain/entities/chat.dart';
import 'channels_widgets.dart';

/// A file picked into the composer: uploading, ready, or failed.
class _Upload {
  _Upload(this.name);
  final String name;
  double progress = 0;
  ChatAttachment? attachment;
  bool failed = false;
  bool get ready => attachment != null;
}

/// The message box (webapp `Composer`): text with `@` mentions and `#`
/// record links typed inline, files, a voice note, emoji. Enter on the
/// keyboard's send action sends; a new line is the return key.
class ChannelComposer extends ConsumerStatefulWidget {
  const ChannelComposer({
    super.key,
    required this.conversation,
    this.replyTo,
    this.editing,
    this.onCancelReply,
    this.onDoneEditing,
  });

  final ChatConversation conversation;
  final ChatMessage? replyTo;
  final ChatMessage? editing;
  final VoidCallback? onCancelReply;
  final VoidCallback? onDoneEditing;

  @override
  ConsumerState<ChannelComposer> createState() => _ChannelComposerState();
}

class _ChannelComposerState extends ConsumerState<ChannelComposer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _mentions = <MentionEntry>[];
  final _links = <LinkEntry>[];
  final _chips = <String, RecordChip>{}; // recordType:id → chip (optimistic)
  final _uploads = <_Upload>[];
  ActiveTrigger? _trigger;
  bool _sending = false;
  bool _hasText = false;

  // voice
  final _recorder = AudioRecorder();
  DateTime? _recordingSince;
  Timer? _recordTick;

  String get _cid => widget.conversation.conversationId;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onTextChanged);
  }

  @override
  void didUpdateWidget(covariant ChannelComposer old) {
    super.didUpdateWidget(old);
    final e = widget.editing;
    if (e != null && old.editing?.messageId != e.messageId) {
      final d = fromWire(e, names: _names);
      _mentions
        ..clear()
        ..addAll(d.mentions);
      _links
        ..clear()
        ..addAll(d.links);
      _text.value = TextEditingValue(
          text: d.draft,
          selection: TextSelection.collapsed(offset: d.draft.length));
      _focus.requestFocus();
    } else if (e == null && old.editing != null) {
      _reset();
    }
    if (widget.replyTo != null && old.replyTo != widget.replyTo) {
      _focus.requestFocus();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    _recordTick?.cancel();
    _recorder.dispose();
    super.dispose();
  }

  Map<String, String> get _names => {
        for (final m in widget.conversation.members) m.user.userId: m.user.name
      };

  void _onTextChanged() {
    final sel = _text.selection;
    final t = sel.isValid && sel.isCollapsed
        ? activeTriggerAt(_text.text, sel.baseOffset)
        : null;
    if (t?.runtimeType != _trigger?.runtimeType ||
        (t is MentionTrigger &&
            (_trigger as MentionTrigger?)?.query != t.query) ||
        (t is LinkTrigger &&
            ((_trigger as LinkTrigger?)?.query != t.query ||
                (_trigger as LinkTrigger?)?.token != t.token))) {
      setState(() => _trigger = t);
    }
    final has = _text.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
    if (has) ref.read(conversationControllerProvider(_cid).notifier).typing();
  }

  void _insertAtTrigger(String token) {
    final t = _trigger;
    if (t == null) return;
    final r = replaceRange(_text.text, t.start, _text.selection.baseOffset, token);
    _text.value = TextEditingValue(
        text: r.text, selection: TextSelection.collapsed(offset: r.caret));
    setState(() => _trigger = null);
  }

  void _pickMention(ChatUser u) {
    _mentions.removeWhere((m) => m.userId == u.userId);
    _mentions.add(MentionEntry(userId: u.userId, label: u.name));
    _insertAtTrigger('@${u.name}');
  }

  void _pickLinkType(LinkType t) {
    final trig = _trigger;
    if (trig == null) return;
    final r = replaceRange(
        _text.text, trig.start, _text.selection.baseOffset, '#${t.token}:');
    // No trailing space: the user keeps typing the record's name.
    final text = r.text.substring(0, r.caret - 1) + r.text.substring(r.caret);
    _text.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: r.caret - 1));
  }

  void _pickRecord(RecordChip c) {
    if (_links.length >= maxLinksPerMessage &&
        !_links.any((l) => l.recordId == c.recordId)) {
      _toast('A message can link up to $maxLinksPerMessage records.');
      return;
    }
    final entry = LinkEntry(
        recordType: c.recordType,
        recordId: c.recordId,
        token: c.token,
        title: c.title.isEmpty ? c.typeLabel : c.title);
    _links.removeWhere((l) => l.recordId == c.recordId && l.recordType == c.recordType);
    _links.add(entry);
    _chips['${c.recordType}:${c.recordId}'] = c;
    _insertAtTrigger(entry.label);
  }

  /// The "@" / "#" toolbar buttons start a trigger at the caret.
  void _startTrigger(String ch) {
    final sel = _text.selection;
    final at = sel.isValid ? sel.baseOffset : _text.text.length;
    final before = _text.text.substring(0, at);
    final needsSpace = before.isNotEmpty && !before.endsWith(' ') && !before.endsWith('\n');
    final insert = '${needsSpace ? ' ' : ''}$ch';
    final text = before + insert + _text.text.substring(at);
    _text.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: at + insert.length));
    _focus.requestFocus();
  }

  void _toast(String msg) => ref.read(toastProvider.notifier).showError(msg);

  // ── files ──
  Future<void> _pickFiles({bool images = false}) async {
    if (_uploads.length >= maxFilesPerMessage) {
      _toast('A message can carry up to $maxFilesPerMessage files.');
      return;
    }
    final FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
          type: images ? FileType.image : FileType.any,
          allowMultiple: true,
          withData: false);
    } on Object {
      _toast("Couldn't open the file picker.");
      return;
    }
    if (result == null) return;
    for (final f in result.files.take(maxFilesPerMessage - _uploads.length)) {
      final path = f.path;
      if (path == null) continue;
      if (f.size > maxFileBytes) {
        _toast('${f.name} is over 25 MB.');
        continue;
      }
      final ext = f.name.split('.').last.toLowerCase();
      if (const ['html', 'htm', 'svg', 'exe', 'apk', 'js', 'bat', 'sh'].contains(ext)) {
        _toast('${f.name}: this file type cannot be shared.');
        continue;
      }
      unawaited(_upload(path, f.name));
    }
  }

  Future<ChatAttachment?> _upload(String path, String name,
      {bool voice = false, int? durationMs}) async {
    final u = _Upload(name);
    if (!voice) setState(() => _uploads.add(u));
    try {
      final a = await ref.read(channelsRepositoryProvider).upload(_cid, path,
          fileName: name,
          voice: voice,
          durationMs: durationMs, onProgress: (p) {
        if (mounted && !voice) setState(() => u.progress = p);
      });
      if (mounted) setState(() => u.attachment = a);
      return a;
    } on Object catch (e) {
      if (mounted) setState(() => u.failed = true);
      _toast(_uploadError(e, name));
      return null;
    }
  }

  String _uploadError(Object e, String name) {
    final code = e is AppError ? e.code : null;
    return switch (code) {
      'FILE_TOO_LARGE' => '$name is over 25 MB.',
      'FILE_TYPE_NOT_ALLOWED' => '$name: this file type cannot be shared.',
      'VOICE_TOO_LONG' => 'Voice notes can be up to 5 minutes.',
      _ => "Couldn't upload $name.",
    };
  }

  // ── voice ──
  Future<void> _toggleRecording() async {
    if (_recordingSince != null) return _stopRecording(send: true);
    if (!await _recorder.hasPermission()) {
      _toast('Allow microphone access to record a voice note.');
      return;
    }
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/voice-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
        const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
        path: path);
    setState(() => _recordingSince = DateTime.now());
    _recordTick = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (!mounted) return;
      final since = _recordingSince;
      if (since != null &&
          DateTime.now().difference(since) >= maxVoiceDuration) {
        _stopRecording(send: true);
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _stopRecording({required bool send}) async {
    final since = _recordingSince;
    _recordTick?.cancel();
    setState(() => _recordingSince = null);
    final path = await _recorder.stop();
    if (!send || path == null || since == null) {
      if (path != null) unawaited(File(path).delete().catchError((_) => File(path)));
      return;
    }
    final ms = DateTime.now().difference(since).inMilliseconds;
    if (ms < 800) return; // a tap, not a recording
    final a = await _upload(path, 'voice-note.m4a', voice: true, durationMs: ms);
    if (a == null) return;
    final sent = await ref.read(conversationControllerProvider(_cid).notifier).send(
        SendMessageInput(
            clientId: newClientId(),
            attachmentIds: [a.attachmentId],
            replyTo: widget.replyTo?.messageId),
        attachments: [a],
        replyTo: widget.replyTo);
    if (sent) widget.onCancelReply?.call();
  }

  // ── emoji ──
  void _openEmoji() {
    _focus.unfocus();
    showClozrSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(top: 8.h),
          child: EmojiPicker(
            textEditingController: _text,
            config: Config(
              height: 320.h,
              emojiViewConfig: EmojiViewConfig(emojiSizeMax: 26.sp),
            ),
          ),
        ),
      ),
    );
  }

  // ── send ──
  bool get _canSend {
    if (_sending) return false;
    if (_uploads.any((u) => !u.ready && !u.failed)) return false;
    return _text.text.trim().isNotEmpty || _uploads.any((u) => u.ready);
  }

  Future<void> _send() async {
    if (!_canSend) return;
    final editing = widget.editing;
    final wire = toWire(_text.text, _mentions, _links,
        fixedLinkOrder: editing != null);
    if (wire.body.length > maxBodyLength) {
      _toast('Messages are limited to $maxBodyLength characters.');
      return;
    }
    final ctrl = ref.read(conversationControllerProvider(_cid).notifier);
    if (editing != null) {
      setState(() => _sending = true);
      try {
        await ctrl.edit(editing,
            body: wire.body, mentionedUserIds: wire.mentionedUserIds);
        widget.onDoneEditing?.call();
      } on Object {
        _toast("Couldn't save the edit.");
      } finally {
        if (mounted) setState(() => _sending = false);
      }
      return;
    }
    final ready = [
      for (final u in _uploads)
        if (u.attachment != null) u.attachment!
    ];
    final input = SendMessageInput(
      clientId: newClientId(),
      body: wire.body,
      replyTo: widget.replyTo?.messageId,
      attachmentIds: [for (final a in ready) a.attachmentId],
      links: [
        for (final l in wire.links)
          (recordType: l.recordType, recordId: l.recordId)
      ],
      mentionedUserIds: wire.mentionedUserIds,
    );
    final chips = [
      for (final l in wire.links)
        _chips['${l.recordType}:${l.recordId}'] ??
            RecordChip(
                recordType: l.recordType,
                recordId: l.recordId,
                token: l.token,
                title: l.title)
    ];
    final reply = widget.replyTo;
    _reset();
    widget.onCancelReply?.call();
    // The optimistic copy is on screen at once; a failure shows "Not sent"
    // with Retry on the message itself.
    await ctrl.send(input, attachments: ready, chips: chips, replyTo: reply);
  }

  void _reset() {
    _text.clear();
    _mentions.clear();
    _links.clear();
    _chips.clear();
    setState(() {
      _uploads.clear();
      _trigger = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.conversation;
    if (isReadOnly(c)) {
      return _shell(Padding(
        padding: EdgeInsets.all(14.w),
        child: Text(
            '${c.directPeer?.name ?? 'This person'} has been deactivated. '
            'This conversation is read-only.',
            textAlign: TextAlign.center,
            style: AppText.caption()),
      ));
    }
    final recording = _recordingSince != null;
    return _shell(Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_trigger != null) _suggestions(),
        if (widget.editing != null)
          _banner(PhosphorIconsRegular.pencilSimple, 'Editing message',
              widget.onDoneEditing)
        else if (widget.replyTo != null)
          _banner(
              PhosphorIconsRegular.arrowBendUpLeft,
              'Replying to ${widget.replyTo!.sender?.name ?? 'message'}',
              widget.onCancelReply),
        if (_uploads.isNotEmpty) _uploadStrip(),
        Padding(
          padding: EdgeInsets.fromLTRB(12.w, 8.h, 12.w, 0),
          child: recording
              ? _recordingBar()
              : TextField(
                  controller: _text,
                  focusNode: _focus,
                  minLines: 1,
                  maxLines: 6,
                  textCapitalization: TextCapitalization.sentences,
                  keyboardType: TextInputType.multiline,
                  style: AppText.body(color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: c.isGroup
                        ? 'Message #${c.title}'
                        : 'Message ${c.displayName}',
                    hintStyle: AppText.body(color: AppColors.textPlaceholder),
                  ),
                ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(4.w, 0, 8.w, 6.h),
          child: Row(
            children: [
              if (widget.editing == null) ...[
                _tool(PhosphorIconsRegular.paperclip, 'Attach a file',
                    recording ? null : () => _pickFiles()),
                _tool(PhosphorIconsRegular.image, 'Photo',
                    recording ? null : () => _pickFiles(images: true)),
              ],
              _tool(PhosphorIconsRegular.at, 'Mention someone',
                  recording ? null : () => _startTrigger('@')),
              if (widget.editing == null)
                _tool(PhosphorIconsRegular.link, 'Link a record',
                    recording ? null : () => _startTrigger('#')),
              _tool(PhosphorIconsRegular.smiley, 'Emoji',
                  recording ? null : _openEmoji),
              const Spacer(),
              if (widget.editing == null && !_hasText && _uploads.isEmpty)
                _tool(
                    recording
                        ? PhosphorIconsFill.paperPlaneRight
                        : PhosphorIconsRegular.microphone,
                    recording ? 'Send voice note' : 'Record a voice note',
                    _toggleRecording,
                    color: recording ? AppColors.navy : null)
              else
                ListenableBuilder(
                  listenable: _text,
                  builder: (_, __) => FilledButton.icon(
                    onPressed: _canSend ? _send : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.navy,
                      disabledBackgroundColor: AppColors.borderMedium,
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.symmetric(horizontal: 14.w),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9.r)),
                    ),
                    icon: Icon(
                        widget.editing != null
                            ? PhosphorIconsBold.check
                            : PhosphorIconsFill.paperPlaneRight,
                        size: 15.sp),
                    label: Text(widget.editing != null ? 'Save' : 'Send',
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w700,
                            color: AppColors.white)),
                  ),
                ),
            ],
          ),
        ),
      ],
    ));
  }

  Widget _shell(Widget child) => Container(
        margin: EdgeInsets.fromLTRB(
            10.w, 4.h, 10.w, MediaQuery.paddingOf(context).bottom + 8.h),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: AppColors.borderCardSoft),
          boxShadow: const [
            BoxShadow(
                color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 2))
          ],
        ),
        child: child,
      );

  Widget _tool(IconData icon, String tooltip, VoidCallback? onTap,
          {Color? color}) =>
      IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
        icon: Icon(icon, size: 20.sp, color: color ?? AppColors.textSecondary),
      );

  Widget _banner(IconData icon, String text, VoidCallback? onClose) => Container(
        padding: EdgeInsets.fromLTRB(12.w, 6.h, 4.w, 6.h),
        decoration: const BoxDecoration(
          color: AppColors.bgSubtle,
          borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 15.sp, color: AppColors.textSecondary),
            SizedBox(width: 6.w),
            Expanded(
                child: Text(text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption(color: AppColors.textSecondary))),
            IconButton(
              tooltip: 'Cancel',
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: Icon(PhosphorIconsRegular.x,
                  size: 15.sp, color: AppColors.textMuted),
            ),
          ],
        ),
      );

  Widget _uploadStrip() => SizedBox(
        height: 46.h,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.fromLTRB(10.w, 8.h, 10.w, 0),
          children: [
            for (final u in _uploads)
              Container(
                margin: EdgeInsets.only(right: 6.w),
                padding: EdgeInsets.only(left: 8.w),
                decoration: BoxDecoration(
                  color: u.failed ? AppColors.tintRed : AppColors.bgSubtle,
                  borderRadius: BorderRadius.circular(8.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!u.ready && !u.failed)
                      SizedBox(
                        width: 14.w,
                        height: 14.w,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            value: u.progress > 0 ? u.progress : null),
                      )
                    else
                      Icon(
                          u.failed
                              ? PhosphorIconsRegular.warningCircle
                              : PhosphorIconsRegular.fileText,
                          size: 15.sp,
                          color:
                              u.failed ? AppColors.error : AppColors.textSecondary),
                    SizedBox(width: 6.w),
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 120.w),
                      child: Text(u.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.micro(color: AppColors.textSecondary)),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _uploads.remove(u)),
                      icon: Icon(PhosphorIconsRegular.x,
                          size: 13.sp, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );

  Widget _recordingBar() {
    final since = _recordingSince!;
    final elapsed = DateTime.now().difference(since);
    return Row(
      children: [
        Icon(PhosphorIconsFill.circle, size: 10.sp, color: AppColors.error),
        SizedBox(width: 8.w),
        Text('Recording ${durationLabel(elapsed)}',
            style: AppText.body(color: AppColors.textPrimary)),
        const Spacer(),
        TextButton(
          onPressed: () => _stopRecording(send: false),
          child: Text('Cancel',
              style: AppText.custom(
                  size: 13, weight: FontWeight.w600, color: AppColors.textMuted)),
        ),
      ],
    );
  }

  /// The picker above the box while an `@…` or `#…` is being typed.
  Widget _suggestions() {
    final t = _trigger!;
    final myId = ref.watch(channelsMyIdProvider);
    final Widget list;
    if (t is MentionTrigger) {
      final q = t.query.toLowerCase();
      final people = [
        for (final m in widget.conversation.members)
          if (m.user.userId != myId &&
              m.user.isActive &&
              m.user.name.toLowerCase().contains(q))
            m.user
      ];
      list = people.isEmpty
          ? _empty('No member matches')
          : Column(children: [
              for (final u in people.take(6))
                _suggestion(
                    leading: PersonAvatar(user: u, size: 26),
                    title: u.name,
                    subtitle: u.designation,
                    onTap: () => _pickMention(u)),
            ]);
    } else {
      final lt = t as LinkTrigger;
      final types = ref.watch(linkTypesProvider(_cid));
      list = types.when(
        loading: () => _empty('Loading…'),
        error: (_, __) => _empty("Couldn't load record types"),
        data: (types) {
          if (!types.linkingAvailable) {
            return _empty('Record links are not available in channels this large.');
          }
          if (lt.token == null) {
            final q = lt.query.toLowerCase();
            final rows = [
              for (final ty in types.results)
                if (ty.token.contains(q) || ty.label.toLowerCase().contains(q)) ty
            ];
            if (rows.isEmpty) return _empty('No record type matches');
            return Column(children: [
              for (final ty in rows)
                _suggestion(
                    leading: Icon(recordIcon(ty.recordType),
                        size: 18.sp, color: AppColors.textSecondary),
                    title: ty.label,
                    subtitle: '#${ty.token}',
                    onTap: () => _pickLinkType(ty)),
            ]);
          }
          final type = types.results.where((x) => x.token == lt.token).firstOrNull;
          if (type == null) return _empty('Unknown record type #${lt.token}');
          return _RecordResults(
            conversationId: _cid,
            type: type,
            query: lt.query,
            onPick: _pickRecord,
          );
        },
      );
    }
    return Container(
      constraints: BoxConstraints(maxHeight: 240.h),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.borderCardSoft)),
      ),
      child: SingleChildScrollView(child: list),
    );
  }

  Widget _empty(String text) => Padding(
        padding: EdgeInsets.all(12.w),
        child: Text(text, style: AppText.caption()),
      );
}

Widget _suggestion(
        {required Widget leading,
        required String title,
        String? subtitle,
        required VoidCallback onTap}) =>
    InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
        child: Row(
          children: [
            leading,
            SizedBox(width: 10.w),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: title,
                      style: AppText.custom(size: 13.5, weight: FontWeight.w600)),
                  if (subtitle != null && subtitle.isNotEmpty)
                    TextSpan(text: '  $subtitle', style: AppText.caption()),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );

/// Record search results for `#token:query`, debounced 250 ms.
class _RecordResults extends ConsumerStatefulWidget {
  const _RecordResults({
    required this.conversationId,
    required this.type,
    required this.query,
    required this.onPick,
  });
  final String conversationId;
  final LinkType type;
  final String query;
  final ValueChanged<RecordChip> onPick;

  @override
  ConsumerState<_RecordResults> createState() => _RecordResultsState();
}

class _RecordResultsState extends ConsumerState<_RecordResults> {
  late String _query = widget.query;
  Timer? _debounce;

  @override
  void didUpdateWidget(covariant _RecordResults old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 250), () {
        if (mounted) setState(() => _query = widget.query);
      });
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(linkSearchProvider(
        (widget.conversationId, widget.type.recordType, _query.trim())));
    Widget msg(String t) => Padding(
        padding: EdgeInsets.all(12.w), child: Text(t, style: AppText.caption()));
    return results.when(
      loading: () => msg('Searching ${widget.type.label.toLowerCase()}s…'),
      error: (_, __) => msg("Couldn't search records"),
      data: (rows) => rows.isEmpty
          ? msg('Nothing that everyone here can see matches.')
          : Column(children: [
              for (final c in rows)
                _suggestion(
                    leading: Icon(recordIcon(c.recordType),
                        size: 18.sp, color: AppColors.textSecondary),
                    title: chipTitle(c),
                    subtitle: chipSubtitle(c),
                    onTap: () => widget.onPick(c)),
            ]),
    );
  }
}
