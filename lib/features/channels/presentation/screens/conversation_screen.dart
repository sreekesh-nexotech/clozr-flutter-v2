import 'dart:async';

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
import '../../../shell/application/providers/shell_providers.dart';
import '../../application/channels_rules.dart';
import '../../application/providers/channels_providers.dart';
import '../../domain/entities/chat.dart';
import '../../infrastructure/realtime/channels_socket.dart';
import '../components/channel_composer.dart';
import '../components/channels_widgets.dart';
import '../components/message_item.dart';
import '../sheets/message_actions_sheet.dart';

/// One channel or DM (webapp's middle column): header with the info button,
/// the message list with day dividers and runs, "X is typing…", composer.
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen>
    with WidgetsBindingObserver {
  final _scroll = ScrollController();
  ChatMessage? _replyTo;
  ChatMessage? _editing;
  Timer? _typingTick;
  bool _atBottom = true;

  String get _id => widget.conversationId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _setViewing(true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _typingTick?.cancel();
    _scroll.dispose();
    // `ref` is gone in dispose, so the handles captured on open are used —
    // after this frame: changing a provider while the tree is being torn
    // down would rebuild its listeners mid-finalize.
    final socket = _socket, viewing = _viewing, id = _id;
    Future.microtask(() {
      if (viewing != null && viewing.mounted && viewing.state == id) {
        viewing.state = null;
        socket?.setViewing(null);
      }
    });
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // In the background the server should push this conversation again.
    _setViewing(state == AppLifecycleState.resumed);
  }

  ChannelsSocket? _socket;
  StateController<String?>? _viewing;

  void _setViewing(bool on) {
    if (!mounted) return;
    final socket = ref.read(channelsSocketProvider);
    final viewing = ref.read(channelsViewingProvider.notifier);
    _socket = socket;
    _viewing = viewing;
    if (on) {
      viewing.state = _id;
      socket?.setViewing(_id);
    } else if (viewing.state == _id) {
      viewing.state = null;
      socket?.setViewing(null);
    }
  }

  void _onScroll() {
    // The list is reversed: offset 0 is the newest message.
    final pos = _scroll.position;
    final atBottom = pos.pixels < 48;
    if (atBottom != _atBottom) setState(() => _atBottom = atBottom);
    if (atBottom) _markRead();
    if (pos.extentAfter < 300) {
      ref.read(conversationControllerProvider(_id).notifier).loadOlder();
    }
  }

  void _markRead() {
    if (!mounted || !_atBottom) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed &&
        WidgetsBinding.instance.lifecycleState != null) {
      return;
    }
    ref.read(conversationControllerProvider(_id).notifier).markReadIfNeeded();
  }

  void _jumpToBottom() {
    if (_scroll.hasClients) {
      _scroll.animateTo(0,
          duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  Future<void> _onLongPress(ChatMessage m, ChatConversation c) async {
    final myId = ref.read(channelsMyIdProvider);
    final ctrl = ref.read(conversationControllerProvider(_id).notifier);
    final res = await showMessageActionsSheet(context,
        message: m,
        canEdit: canEditMessage(m, myId),
        canDelete: canDeleteMessage(m, c, myId),
        canReply: !isReadOnly(c) && m.isConfirmed);
    if (res == null || !mounted) return;
    if (res.emoji != null) return ctrl.toggleReaction(m, res.emoji!);
    switch (res.action!) {
      case MessageAction.reply:
        setState(() {
          _editing = null;
          _replyTo = m;
        });
      case MessageAction.copy:
        await copyMessageText(m);
        if (mounted) ref.read(toastProvider.notifier).show('Copied');
      case MessageAction.edit:
        setState(() {
          _replyTo = null;
          _editing = m;
        });
      case MessageAction.delete:
        if (!await confirmDeleteMessage(context)) return;
        try {
          await ctrl.delete(m);
        } on Object {
          if (mounted) {
            ref.read(toastProvider.notifier).showError("Couldn't delete the message.");
          }
        }
    }
  }

  String _subtitle(ChatConversation c) {
    if (c.isDirect) {
      final p = c.directPeer;
      if (p != null && !p.isActive) return 'Deactivated';
      return (p?.designation ?? '').isNotEmpty ? p!.designation! : 'Direct message';
    }
    if (c.description.isNotEmpty) return c.description;
    return '${c.memberCount} members';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(conversationControllerProvider(_id));
    final myId = ref.watch(channelsMyIdProvider);
    final c = state.conversation;

    // New messages while at the bottom count as read; keep "typing" fresh.
    ref.listen(conversationControllerProvider(_id), (prev, next) {
      if (prev?.messages.length != next.messages.length) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _markRead());
      }
      final typing = next.typingNames(myId).isNotEmpty;
      if (typing && _typingTick == null) {
        _typingTick = Timer.periodic(const Duration(seconds: 1), (_) {
          if (!mounted) return;
          final still = ref
              .read(conversationControllerProvider(_id))
              .typingNames(myId)
              .isNotEmpty;
          setState(() {});
          if (!still) {
            _typingTick?.cancel();
            _typingTick = null;
          }
        });
      }
    });

    Widget body;
    if (state.removed) {
      body = const EmptyState(
        icon: PhosphorIconsRegular.signOut,
        title: "You're not in this conversation",
        body: 'You left it, were removed, or it no longer exists.',
      );
    } else if (state.loading && c == null) {
      body = const ListSkeleton(itemBuilder: ListSkeleton.row);
    } else if (c == null) {
      body = channelsError(state.error,
          onRetry: () =>
              ref.read(conversationControllerProvider(_id).notifier).load());
    } else {
      body = Column(
        children: [
          Expanded(child: _messages(state, c, myId)),
          _typingLine(state, myId),
          ChannelComposer(
            conversation: c,
            replyTo: _replyTo,
            editing: _editing,
            onCancelReply: () => setState(() => _replyTo = null),
            onDoneEditing: () => setState(() => _editing = null),
          ),
        ],
      );
    }

    return Container(
      color: AppColors.bgScreen,
      child: Column(
        children: [
          ChannelsHeader(
            title: c?.displayName ?? '',
            subtitle: c == null ? null : _subtitle(c),
            leading: c == null ? null : ConversationAvatar(conversation: c, size: 36),
            titleTrailing: c != null && c.isMuted()
                ? Icon(PhosphorIconsRegular.bellSlash,
                    size: 14.sp, color: AppColors.textMuted)
                : null,
            onTitleTap: c == null ? null : _openDetails,
            trailing: [
              if (c != null)
                IconButton(
                  tooltip: 'Details',
                  onPressed: _openDetails,
                  icon: Icon(PhosphorIconsRegular.info,
                      size: 21.sp, color: AppColors.textSecondary),
                ),
            ],
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  void _openDetails() => context.push('${Routes.channelDetails}?id=$_id');

  Widget _typingLine(ConversationState state, String myId) {
    final line = typingLine(state.typingNames(myId));
    return AnimatedSize(
      duration: const Duration(milliseconds: 150),
      child: line.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: EdgeInsets.fromLTRB(20.w, 2.h, 20.w, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(line,
                    style: AppText.micro(color: AppColors.textSecondary)
                        .copyWith(fontStyle: FontStyle.italic)),
              ),
            ),
    );
  }

  Widget _messages(ConversationState state, ChatConversation c, String myId) {
    final msgs = state.messages;
    if (msgs.isEmpty) {
      return Center(
        child: Text('No messages yet. Say hello 👋',
            style: AppText.body(color: AppColors.textMuted)),
      );
    }
    final names = state.names;
    final firstUnreadSeq = c.lastReadSeq + 1;
    return Stack(
      children: [
        ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: EdgeInsets.only(top: 8.h, bottom: 8.h),
          itemCount: msgs.length + 1,
          itemBuilder: (context, i) {
            if (i == msgs.length) {
              return state.hasMoreBefore
                  ? Padding(
                      padding: EdgeInsets.all(12.w),
                      child: const Center(
                          child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : SizedBox(height: 8.h);
            }
            final idx = msgs.length - 1 - i;
            final m = msgs[idx];
            final prev = idx > 0 ? msgs[idx - 1] : null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (startsDay(prev, m)) DayDivider(day: m.createdAt!),
                MessageItem(
                  key: ValueKey(m.messageId),
                  message: m,
                  myId: myId,
                  names: names,
                  continued: continuesRun(prev, m) && !startsDay(prev, m),
                  onLongPress: () => _onLongPress(m, c),
                  onReaction: (e) => ref
                      .read(conversationControllerProvider(_id).notifier)
                      .toggleReaction(m, e),
                  onRetry: () => ref
                      .read(conversationControllerProvider(_id).notifier)
                      .retry(m.clientId!),
                  onDiscard: () => ref
                      .read(conversationControllerProvider(_id).notifier)
                      .discard(m.clientId!),
                ),
              ],
            );
          },
        ),
        if (!_atBottom)
          Positioned(
            right: 14.w,
            bottom: 10.h,
            child: FloatingActionButton.small(
              heroTag: 'channels-jump',
              tooltip: 'Newest messages',
              backgroundColor: AppColors.white,
              onPressed: _jumpToBottom,
              child: Badge(
                isLabelVisible: c.lastSeq >= firstUnreadSeq &&
                    lastConfirmedSeq(msgs) > c.lastReadSeq,
                backgroundColor: AppColors.navy,
                smallSize: 8,
                child: Icon(PhosphorIconsBold.arrowDown,
                    size: 18.sp, color: AppColors.navy),
              ),
            ),
          ),
      ],
    );
  }
}
