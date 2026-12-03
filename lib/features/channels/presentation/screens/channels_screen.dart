import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../application/channels_rules.dart';
import '../../application/providers/channels_providers.dart';
import '../../domain/entities/chat.dart';
import '../components/channels_widgets.dart';
import '../sheets/new_chat_sheets.dart';

/// Channels — the list (webapp's left column): "Find a channel or person",
/// CHANNELS and DIRECT MESSAGES with a "+" each, unread pills.
class ChannelsScreen extends ConsumerStatefulWidget {
  const ChannelsScreen({super.key});

  @override
  ConsumerState<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends ConsumerState<ChannelsScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 120) {
        ref.read(channelsInboxProvider.notifier).loadMore();
      }
    });
    // Coming back to the list: bring it up to date (the socket may have been
    // idle while the app was in the background).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(channelsInboxProvider.notifier).load(silent: true);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _open(ChatConversation c) =>
      context.push('${Routes.channelChat}?id=${c.conversationId}');

  Future<void> _newChannel() async {
    final c = await showNewChannelSheet(context);
    if (c != null && mounted) {
      ref.read(channelsInboxProvider.notifier).upsert(c);
      _open(c);
    }
  }

  Future<void> _newDirect() async {
    final c = await showNewDirectSheet(context);
    if (c != null && mounted) {
      ref.read(channelsInboxProvider.notifier).upsert(c);
      _open(c);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = ref.watch(channelsEnabledProvider);
    final state = ref.watch(channelsInboxProvider);
    final myId = ref.watch(channelsMyIdProvider);
    final split = splitInbox(state.rows, query: _query);

    return Container(
      color: AppColors.bgScreen,
      child: Column(
        children: [
          ChannelsHeader(
            title: 'Channels',
            subtitle: 'Team chat',
            trailing: [
              IconButton(
                tooltip: 'New message',
                onPressed: enabled ? _newDirect : null,
                icon: Icon(PhosphorIconsRegular.notePencil,
                    size: 21.sp, color: AppColors.textSecondary),
              ),
            ],
          ),
          if (!enabled)
            const Expanded(
              child: EmptyState(
                icon: PhosphorIconsRegular.lockSimple,
                title: 'Channels are not available',
                body: "Your organization's plan doesn't include team chat.",
              ),
            )
          else
            Expanded(
              child: RefreshIndicator(
                onRefresh: () =>
                    ref.read(channelsInboxProvider.notifier).load(silent: true),
                child: state.loading && state.rows.isEmpty
                    ? const ListSkeleton(itemBuilder: ListSkeleton.row)
                    : state.error != null && state.rows.isEmpty
                        ? ListView(children: [
                            channelsError(state.error,
                                onRetry: () => ref
                                    .read(channelsInboxProvider.notifier)
                                    .load()),
                          ])
                        : ListView(
                            controller: _scroll,
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.only(bottom: 32.h),
                            children: [
                              _searchBox(),
                              SectionLabel('Channels',
                                  action: _plus('New channel', _newChannel)),
                              for (final c in split.channels)
                                _ChannelRow(
                                    conversation: c,
                                    myId: myId,
                                    onTap: () => _open(c)),
                              if (split.channels.isEmpty)
                                _hint(_query.isEmpty
                                    ? 'No channels yet. Create one with +.'
                                    : 'No channels match.'),
                              SectionLabel('Direct messages',
                                  action: _plus('New direct message', _newDirect)),
                              for (final c in split.directs)
                                _ChannelRow(
                                    conversation: c,
                                    myId: myId,
                                    onTap: () => _open(c)),
                              if (split.directs.isEmpty)
                                _hint(_query.isEmpty
                                    ? 'Start a conversation with a colleague.'
                                    : 'No people match.'),
                              if (state.loadingMore)
                                Padding(
                                  padding: EdgeInsets.all(16.w),
                                  child: const Center(
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2)),
                                ),
                            ],
                          ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _plus(String tooltip, VoidCallback onTap) => IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        onPressed: onTap,
        icon: Icon(PhosphorIconsRegular.plus,
            size: 17.sp, color: AppColors.textMuted),
      );

  Widget _hint(String text) => Padding(
        padding: EdgeInsets.fromLTRB(18.w, 4.h, 18.w, 8.h),
        child: Text(text, style: AppText.caption()),
      );

  Widget _searchBox() => Padding(
        padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 2.h),
        child: TextField(
          controller: _search,
          onChanged: (v) => setState(() => _query = v),
          textInputAction: TextInputAction.search,
          style: AppText.body(),
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Find a channel or person',
            hintStyle: AppText.body(color: AppColors.textPlaceholder),
            prefixIcon: Icon(PhosphorIconsRegular.magnifyingGlass,
                size: 18.sp, color: AppColors.textMuted),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    onPressed: () => setState(() {
                      _search.clear();
                      _query = '';
                    }),
                    icon: Icon(PhosphorIconsRegular.x,
                        size: 16.sp, color: AppColors.textMuted),
                  ),
            filled: true,
            fillColor: AppColors.white,
            contentPadding:
                EdgeInsets.symmetric(horizontal: 12.w, vertical: 11.h),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.r),
              borderSide: const BorderSide(color: AppColors.borderCardSoft),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10.r),
              borderSide: const BorderSide(color: AppColors.borderCardSoft),
            ),
          ),
        ),
      );
}

class _ChannelRow extends StatelessWidget {
  const _ChannelRow(
      {required this.conversation, required this.myId, required this.onTap});
  final ChatConversation conversation;
  final String myId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final unread = c.unreadCount > 0;
    final muted = c.isMuted();
    final preview = previewText(c, myId: myId);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 9.h),
        child: Row(
          children: [
            ConversationAvatar(conversation: c, size: 36),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(c.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.custom(
                                size: 14.5,
                                weight:
                                    unread ? FontWeight.w800 : FontWeight.w600,
                                color: unread
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary)),
                      ),
                      if (muted) ...[
                        SizedBox(width: 4.w),
                        Icon(PhosphorIconsRegular.bellSlash,
                            size: 13.sp, color: AppColors.textMuted),
                      ],
                      if (c.isDirect && !(c.directPeer?.isActive ?? true)) ...[
                        SizedBox(width: 4.w),
                        Text('(deactivated)', style: AppText.caption()),
                      ],
                    ],
                  ),
                  if (preview.isNotEmpty)
                    Text(preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.caption(
                            color: unread
                                ? AppColors.textBody
                                : AppColors.textMuted)),
                ],
              ),
            ),
            SizedBox(width: 8.w),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (c.lastMessageAt != null)
                  Text(
                      sameDay(c.lastMessageAt!, DateTime.now())
                          ? timeLabel(c.lastMessageAt!)
                          : dayLabel(c.lastMessageAt!),
                      style: AppText.micro()),
                if (unread) ...[
                  SizedBox(height: 4.h),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (c.unreadMentions > 0)
                        Padding(
                          padding: EdgeInsets.only(right: 4.w),
                          child: Icon(PhosphorIconsBold.at,
                              size: 13.sp, color: AppColors.error),
                        ),
                      UnreadPill(count: c.unreadCount, muted: muted),
                    ],
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
