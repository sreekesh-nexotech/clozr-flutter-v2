import '../entities/chat.dart';

/// Channels (team chat, `/team-chat/`). Every method throws `AppError` on
/// failure (the app-wide convention). REST is the source of truth; the socket
/// (`ChannelsSocket`) only nudges the controllers to apply or refetch.
abstract class ChannelsRepository {
  // ── people / badge ──
  Future<List<ChatUser>> directory({String? query});
  Future<UnreadSummary> unreadSummary();

  // ── conversations ──
  Future<InboxPage> inbox({String? before});
  Future<ChatConversation> conversation(String id);
  Future<ChatConversation> createChannel(
      {required String title,
      String description = '',
      required List<String> memberIds});
  Future<ChatConversation> openDirect(String userId);
  Future<ChatConversation> updateConversation(String id,
      {String? title, String? description, int? Function()? retentionDays});
  Future<ChatConversation> addMembers(String id, List<String> userIds);
  Future<ChatConversation> setMemberRole(
      String id, String userId, MemberRole role);
  Future<void> removeMember(String id, String userId);
  Future<void> leave(String id);

  /// [until]: a time, `null` (unmute), or [forever].
  Future<DateTime?> mute(String id, {DateTime? until, bool forever = false});
  Future<int> markRead(String id, int seq);
  Future<List<RecordChip>> linkedRecords(String id);

  // ── messages ──
  Future<MessagePage> messages(String conversationId,
      {int? beforeSeq, int? afterSeq, int limit = 50});
  Future<ChatMessage> send(String conversationId, SendMessageInput input);
  Future<ChatMessage> edit(String messageId,
      {required String body, List<String>? mentionedUserIds});
  Future<ChatMessage> delete(String messageId);
  Future<List<ChatReaction>> react(String messageId, String emoji);
  Future<List<ChatReaction>> unreact(String messageId, String emoji);

  // ── files ──
  Future<ChatAttachment> upload(String conversationId, String filePath,
      {String? fileName,
      bool voice = false,
      int? durationMs,
      void Function(double progress)? onProgress});
  Future<ChatAttachment> attachmentUrl(String attachmentId);

  // ── record links ──
  Future<LinkTypes> linkTypes(String conversationId);
  Future<List<RecordChip>> linkSearch(String conversationId,
      {required String recordType, String query = ''});
}
