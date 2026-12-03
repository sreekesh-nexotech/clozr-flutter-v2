import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/router/routes.dart';
import '../../notifications/domain/entities/app_notification.dart';
import 'providers/channels_providers.dart';

/// Channels pushes (backend `team_chat.tasks.send_chat_push`): data
/// `{notification_id: "tchat-<conversation_id>", type: "team_chat",
/// conversation_id, message_id}`, title = sender (DM) or "<sender> in
/// <channel>", body = the text. Chat makes no inbox rows, so the push is the
/// whole story — it is never looked up in `/notifications/`.

const teamChatPushType = 'team_chat';

/// The `targetKind` a Channels banner row carries.
const teamChatTargetKind = 'team_chat';

bool isTeamChatPush(Map<String, dynamic> data) =>
    data['type'] == teamChatPushType &&
    (data['conversation_id']?.toString() ?? '').isNotEmpty;

String channelRouteFor(String conversationId) =>
    '${Routes.channelChat}?id=${Uri.encodeQueryComponent(conversationId)}';

/// The in-app banner row for a chat push. Synthetic id (never marked read in
/// the inbox), one per message so two messages both show.
AppNotification teamChatBannerFromPush(
    Map<String, dynamic> data, {String? title, String? body}) {
  final cid = data['conversation_id'].toString();
  final mid = data['message_id']?.toString() ?? '';
  return AppNotification(
    id: '${AppNotification.syntheticIdPrefix}tchat-$cid-$mid',
    category: 'system',
    urgent: false,
    day: 'today',
    type: 'TeamChatMessage',
    title: (title ?? '').isEmpty ? 'New message' : title!,
    body: body ?? '',
    time: 'now',
    unread: true,
    targetKind: teamChatTargetKind,
    targetId: cid,
  );
}

/// Whether a foreground chat push should show: not for the conversation
/// already on screen (the server is told through the socket's `viewing`, but
/// a push can race the ping).
bool shouldBannerTeamChatPush(ProviderContainer container, String conversationId) =>
    container.read(channelsViewingProvider) != conversationId;

/// After a chat push: bring the list and badge up to date even when the
/// socket is down (FCM can arrive first).
void refreshChannelsAfterPush(ProviderContainer container) {
  try {
    container.read(channelsUnreadProvider.notifier).refresh();
    container.read(channelsInboxProvider.notifier).load(silent: true);
  } on Object {
    // Signed out / feature off: nothing to refresh.
  }
}
