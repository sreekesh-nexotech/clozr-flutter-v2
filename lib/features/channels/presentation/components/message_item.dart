import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../application/channels_rules.dart';
import '../../domain/entities/chat.dart';
import 'attachment_view.dart';
import 'channels_widgets.dart';

/// One message row, Slack-style: avatar + name + time on the first message of
/// a run, then just the text. Long-press opens the actions sheet.
class MessageItem extends StatelessWidget {
  const MessageItem({
    super.key,
    required this.message,
    required this.myId,
    required this.names,
    this.continued = false,
    this.onLongPress,
    this.onReaction,
    this.onRetry,
    this.onDiscard,
    this.onReplyTap,
  });

  final ChatMessage message;
  final String myId;

  /// userId → name, for mentions and system lines.
  final Map<String, String> names;
  final bool continued;
  final VoidCallback? onLongPress;
  final ValueChanged<String>? onReaction;
  final VoidCallback? onRetry;
  final VoidCallback? onDiscard;
  final VoidCallback? onReplyTap;

  @override
  Widget build(BuildContext context) {
    final m = message;
    if (m.isSystem) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 6.h, horizontal: 24.w),
        child: Text(describeSystemEvent(m, myId: myId, names: names),
            textAlign: TextAlign.center,
            style: AppText.caption(color: AppColors.textMuted)),
      );
    }

    final bodyChildren = <Widget>[
      if (m.replyTo != null) _ReplyQuote(reply: m.replyTo!, onTap: onReplyTap),
      if (m.isDeleted)
        Text(
            m.deletedByAdmin
                ? 'Removed by a group admin'
                : 'This message was deleted',
            style: AppText.body(color: AppColors.textMuted)
                .copyWith(fontStyle: FontStyle.italic))
      else ...[
        if (m.body.isNotEmpty)
          _Body(message: m, myId: myId, names: names),
        for (final a in m.attachments)
          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: AttachmentView(attachment: a),
          ),
        ..._cards(m),
      ],
      if (m.reactions.isNotEmpty && !m.isDeleted)
        Padding(
          padding: EdgeInsets.only(top: 6.h),
          child: ReactionPills(
              reactions: m.reactions, onTap: (e) => onReaction?.call(e)),
        ),
      if (m.pending)
        Padding(
          padding: EdgeInsets.only(top: 3.h),
          child: Text('Sending…', style: AppText.micro()),
        ),
      if (m.failed) _failedRow(),
    ];

    return InkWell(
      onLongPress: m.isDeleted || m.pending ? null : onLongPress,
      child: Opacity(
        opacity: m.pending ? 0.6 : 1,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              16.w, continued ? 2.h : 10.h, 16.w, 2.h),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 36.w,
                child: continued
                    ? null
                    : PersonAvatar(user: m.sender, size: 34),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!continued) _nameRow(m),
                    ...bodyChildren,
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _nameRow(ChatMessage m) => Padding(
        padding: EdgeInsets.only(bottom: 2.h),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(m.sender?.name ?? 'Someone',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.custom(size: 14, weight: FontWeight.w700)),
            ),
            SizedBox(width: 6.w),
            if (m.createdAt != null)
              Text(timeLabel(m.createdAt!), style: AppText.micro()),
            if (m.editedAt != null && !m.isDeleted) ...[
              SizedBox(width: 4.w),
              Text('(edited)', style: AppText.micro()),
            ],
          ],
        ),
      );

  /// Links not placed inline with `#[N]` show as cards under the text.
  List<Widget> _cards(ChatMessage m) {
    final inline = {
      for (final match in RegExp(r'#\[(\d+)\]').allMatches(m.body))
        int.parse(match.group(1)!)
    };
    return [
      for (var i = 0; i < m.links.length; i++)
        if (!inline.contains(i))
          Padding(
            padding: EdgeInsets.only(top: 6.h),
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 300.w),
              child: LinkedRecordCard(chip: m.links[i]),
            ),
          ),
    ];
  }

  Widget _failedRow() => Padding(
        padding: EdgeInsets.only(top: 4.h),
        child: Row(
          children: [
            Icon(PhosphorIconsFill.warningCircle,
                size: 14.sp, color: AppColors.error),
            SizedBox(width: 4.w),
            Text('Not sent.',
                style: AppText.custom(
                    size: 12, weight: FontWeight.w600, color: AppColors.error)),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.symmetric(horizontal: 6.w)),
              child: Text('Retry',
                  style: AppText.custom(
                      size: 12,
                      weight: FontWeight.w700,
                      color: AppColors.blueBright)),
            ),
            TextButton(
              onPressed: onDiscard,
              style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.symmetric(horizontal: 6.w)),
              child: Text('Discard',
                  style: AppText.custom(
                      size: 12,
                      weight: FontWeight.w600,
                      color: AppColors.textMuted)),
            ),
          ],
        ),
      );
}

class _Body extends StatelessWidget {
  const _Body({required this.message, required this.myId, required this.names});
  final ChatMessage message;
  final String myId;
  final Map<String, String> names;

  @override
  Widget build(BuildContext context) {
    final m = message;
    final mentionNames = {
      for (final id in m.mentionedUserIds)
        if (names[id] case final n?) id: n,
    };
    final segments =
        parseBody(m.body, mentionNames: mentionNames, linkCount: m.links.length);
    final base = AppText.custom(
        size: 14.5, weight: FontWeight.w400, color: AppColors.textBody, height: 1.4);
    return Text.rich(
      TextSpan(style: base, children: [
        for (final s in segments)
          switch (s) {
            TextSegment(:final text) => TextSpan(text: text),
            MentionSegment(:final text, :final userId) => TextSpan(
                text: text,
                style: base.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.blueBright,
                  backgroundColor:
                      userId == myId ? const Color(0xFFFFF3C4) : AppColors.tintBlue,
                )),
            ChipSegment(:final index) => WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: InlineRecordChip(chip: m.links[index])),
          }
      ]),
    );
  }
}

class _ReplyQuote extends StatelessWidget {
  const _ReplyQuote({required this.reply, this.onTap});
  final ReplyPreview reply;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: EdgeInsets.only(bottom: 4.h, top: 2.h),
        padding: EdgeInsets.fromLTRB(8.w, 3.h, 8.w, 3.h),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: AppColors.borderMedium, width: 3)),
        ),
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: '${reply.sender?.name ?? 'Someone'}  ',
                style: AppText.custom(
                    size: 12, weight: FontWeight.w700, color: AppColors.textSecondary)),
            TextSpan(
                text: reply.deleted
                    ? 'Message deleted'
                    : reply.body.replaceAll(RegExp(r'#\[\d+\]'), '🔗'),
                style: AppText.caption()),
          ]),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
