import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../../core/widgets/error_state.dart';
import '../../application/channels_rules.dart';
import '../../domain/entities/chat.dart';

/// Small building blocks shared by the Channels screens (webapp
/// `teamChat/presentation/components/*`).

/// Avatar colours picked from the name, so a person keeps one colour on
/// every screen (the webapp's navy / teal / amber / purple / red set).
const _avatarColors = [
  AppColors.navy,
  Color(0xFF2E7D5B),
  Color(0xFF3B6E8F),
  Color(0xFFB7791F),
  Color(0xFF6B4FBB),
  Color(0xFFC0392B),
];

Color avatarColorFor(String key) {
  var h = 0;
  for (final c in key.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _avatarColors[h % _avatarColors.length];
}

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.user, this.size = 30});
  final ChatUser? user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = user?.name ?? '?';
    return Opacity(
      opacity: (user?.isActive ?? true) ? 1 : 0.5,
      child: InitialsAvatar(
        initials: initialsOf(name),
        size: size,
        background: avatarColorFor(user?.userId ?? name),
        fontSize: size * 0.36,
      ),
    );
  }
}

/// The `#` tile of a channel, or the other person's avatar for a DM.
class ConversationAvatar extends StatelessWidget {
  const ConversationAvatar(
      {super.key, required this.conversation, this.size = 38});
  final ChatConversation conversation;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (conversation.isDirect) {
      return PersonAvatar(user: conversation.directPeer, size: size);
    }
    return Container(
      width: size.w,
      height: size.w,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.bgSubtle,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: AppColors.borderCardSoft),
      ),
      child: Icon(PhosphorIconsBold.hash,
          size: (size * 0.48).sp, color: AppColors.textSecondary),
    );
  }
}

class UnreadPill extends StatelessWidget {
  const UnreadPill({super.key, required this.count, this.muted = false});
  final int count;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minWidth: 20.w),
      height: 20.w,
      padding: EdgeInsets.symmetric(horizontal: 6.w),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: muted ? AppColors.textPlaceholder : AppColors.navy,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Text(unreadBadge(count),
          style: AppText.custom(
              size: 10.5, weight: FontWeight.w700, color: AppColors.white)),
    );
  }
}

/// "Today" / "Yesterday" / "3 Dec" between two lines.
class DayDivider extends StatelessWidget {
  const DayDivider({super.key, required this.day});
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 12.h),
      child: Row(
        children: [
          const Expanded(child: Divider(color: AppColors.borderCardSoft)),
          Container(
            margin: EdgeInsets.symmetric(horizontal: 8.w),
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 4.h),
            decoration: BoxDecoration(
              color: AppColors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.borderCardSoft),
            ),
            child: Text(dayLabel(day),
                style: AppText.custom(
                    size: 11.5,
                    weight: FontWeight.w600,
                    color: AppColors.textSecondary)),
          ),
          const Expanded(child: Divider(color: AppColors.borderCardSoft)),
        ],
      ),
    );
  }
}

IconData recordIcon(String recordType) => switch (recordType) {
      'lead' => PhosphorIconsRegular.user,
      'customer' => PhosphorIconsRegular.addressBook,
      'task' || 'project_task' => PhosphorIconsRegular.checkSquare,
      'followup' => PhosphorIconsRegular.phoneCall,
      'quotation' => PhosphorIconsRegular.fileText,
      'project' => PhosphorIconsRegular.kanban,
      'issue' => PhosphorIconsRegular.lifebuoy,
      _ => PhosphorIconsRegular.link,
    };

void openRecord(BuildContext context, RecordChip chip) {
  final route = recordRoute(chip);
  if (route != null) context.push(route);
}

/// A record shared in a message, or listed in Details ("Ramesh Pillai ·
/// Kalyan Silks / Lead · Won ›").
class LinkedRecordCard extends StatelessWidget {
  const LinkedRecordCard({super.key, required this.chip, this.dense = false});
  final RecordChip chip;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final visible = chip.state == ChipState.visible;
    final opens = recordRoute(chip) != null;
    final subtitle = visible ? chipSubtitle(chip) : chip.typeLabel;
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(10.r),
      child: InkWell(
        borderRadius: BorderRadius.circular(10.r),
        onTap: opens ? () => openRecord(context, chip) : null,
        child: Container(
          padding: EdgeInsets.symmetric(
              horizontal: 12.w, vertical: dense ? 8.h : 10.h),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: AppColors.borderCardSoft),
          ),
          child: Row(
            children: [
              Icon(
                  visible
                      ? recordIcon(chip.recordType)
                      : PhosphorIconsRegular.lock,
                  size: 18.sp,
                  color: AppColors.textSecondary),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(chipTitle(chip),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.custom(
                            size: 13,
                            weight: FontWeight.w700,
                            color: visible
                                ? AppColors.textPrimary
                                : AppColors.textMuted)),
                    if (subtitle.isNotEmpty) ...[
                      SizedBox(height: 2.h),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.caption()),
                    ],
                  ],
                ),
              ),
              if (opens)
                Icon(PhosphorIconsRegular.caretRight,
                    size: 16.sp, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// The inline `#[N]` chip inside a message's text.
class InlineRecordChip extends StatelessWidget {
  const InlineRecordChip({super.key, required this.chip});
  final RecordChip chip;

  @override
  Widget build(BuildContext context) {
    final visible = chip.state == ChipState.visible;
    return GestureDetector(
      onTap: recordRoute(chip) != null ? () => openRecord(context, chip) : null,
      child: Container(
        margin: EdgeInsets.symmetric(horizontal: 1.w),
        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.h),
        decoration: BoxDecoration(
          color: AppColors.tintBlue,
          borderRadius: BorderRadius.circular(6.r),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
                visible ? recordIcon(chip.recordType) : PhosphorIconsRegular.lock,
                size: 12.sp,
                color: AppColors.blueBright),
            SizedBox(width: 3.w),
            Flexible(
              child: Text(
                  visible && chip.typeLabel.isNotEmpty
                      ? '${chip.typeLabel}: ${chipTitle(chip)}'
                      : chipTitle(chip),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.custom(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: AppColors.blueBright)),
            ),
          ],
        ),
      ),
    );
  }
}

class ReactionPills extends StatelessWidget {
  const ReactionPills(
      {super.key, required this.reactions, required this.onTap});
  final List<ChatReaction> reactions;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6.w,
      runSpacing: 6.h,
      children: [
        for (final r in reactions)
          GestureDetector(
            onTap: () => onTap(r.emoji),
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: r.me ? AppColors.tintBlue : AppColors.bgSubtle,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                    color: r.me ? AppColors.blueBright : AppColors.borderCardSoft),
              ),
              child: Text('${r.emoji} ${r.count}',
                  style: AppText.custom(
                      size: 12,
                      weight: FontWeight.w600,
                      color: r.me ? AppColors.blueBright : AppColors.textSecondary)),
            ),
          ),
      ],
    );
  }
}

/// "Anjana is typing…" under the messages.
String typingLine(List<String> names) {
  if (names.isEmpty) return '';
  final first = names.map((n) => n.split(' ').first).toList();
  if (first.length == 1) return '${first.single} is typing…';
  if (first.length == 2) return '${first[0]} and ${first[1]} are typing…';
  return 'Several people are typing…';
}

/// The Channels screens' white top bar: back, a leading avatar, title +
/// subtitle and trailing actions.
class ChannelsHeader extends StatelessWidget {
  const ChannelsHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing = const [],
    this.titleTrailing,
    this.onTitleTap,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? titleTrailing;
  final List<Widget> trailing;
  final VoidCallback? onTitleTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          12.w, MediaQuery.paddingOf(context).top + 8.h, 10.w, 10.h),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border:
            Border(bottom: BorderSide(color: AppColors.borderCardSoft, width: 1)),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: 'Back',
            onPressed: () =>
                context.canPop() ? context.pop() : context.go(Routes.dashboard),
            icon: Icon(PhosphorIconsBold.caretLeft,
                size: 20.sp, color: AppColors.textPrimary),
          ),
          if (leading != null) ...[leading!, SizedBox(width: 10.w)],
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTitleTap,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.custom(
                                size: 16, weight: FontWeight.w700)),
                      ),
                      if (titleTrailing != null) ...[
                        SizedBox(width: 6.w),
                        titleTrailing!
                      ],
                    ],
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption()),
                ],
              ),
            ),
          ),
          ...trailing,
        ],
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18.w, 16.h, 8.w, 4.h),
      child: Row(
        children: [
          Expanded(
            child: Text(text.toUpperCase(),
                style: AppText.custom(
                    size: 11,
                    weight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppColors.textMuted)),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// [ErrorState] for any thrown object (an `AppError` gets its tailored copy).
Widget channelsError(Object? error, {VoidCallback? onRetry}) => error is AppError
    ? ErrorState.forError(error, onRetry: onRetry)
    : ErrorState(
        body: "Couldn't load this. Check your connection and try again.",
        onRetry: onRetry);
