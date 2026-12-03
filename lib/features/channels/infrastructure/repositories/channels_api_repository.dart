import '../../domain/entities/chat.dart';
import '../../domain/repositories/channels_repository.dart';
import '../data_sources/remote/channels_remote_ds.dart';

/// [ChannelsRepository] over the REST API. Nothing is cached on the device:
/// chat history is the server's (retention purges it there), and the
/// controllers keep what is on screen in memory.
class ChannelsApiRepository implements ChannelsRepository {
  const ChannelsApiRepository(this._remote);

  final ChannelsRemoteDataSource _remote;

  @override
  Future<List<ChatUser>> directory({String? query}) =>
      _remote.directory(query: query);
  @override
  Future<UnreadSummary> unreadSummary() => _remote.unreadSummary();

  @override
  Future<InboxPage> inbox({String? before}) => _remote.inbox(before: before);
  @override
  Future<ChatConversation> conversation(String id) => _remote.conversation(id);
  @override
  Future<ChatConversation> createChannel(
          {required String title,
          String description = '',
          required List<String> memberIds}) =>
      _remote.createChannel(
          title: title, description: description, memberIds: memberIds);
  @override
  Future<ChatConversation> openDirect(String userId) =>
      _remote.openDirect(userId);
  @override
  Future<ChatConversation> updateConversation(String id,
          {String? title,
          String? description,
          int? Function()? retentionDays}) =>
      _remote.updateConversation(id,
          title: title, description: description, retentionDays: retentionDays);
  @override
  Future<ChatConversation> addMembers(String id, List<String> userIds) =>
      _remote.addMembers(id, userIds);
  @override
  Future<ChatConversation> setMemberRole(
          String id, String userId, MemberRole role) =>
      _remote.setMemberRole(id, userId, role);
  @override
  Future<void> removeMember(String id, String userId) =>
      _remote.removeMember(id, userId);
  @override
  Future<void> leave(String id) => _remote.leave(id);
  @override
  Future<DateTime?> mute(String id, {DateTime? until, bool forever = false}) =>
      _remote.mute(id, until: until, forever: forever);
  @override
  Future<int> markRead(String id, int seq) => _remote.markRead(id, seq);
  @override
  Future<List<RecordChip>> linkedRecords(String id) =>
      _remote.linkedRecords(id);

  @override
  Future<MessagePage> messages(String conversationId,
          {int? beforeSeq, int? afterSeq, int limit = 50}) =>
      _remote.messages(conversationId,
          beforeSeq: beforeSeq, afterSeq: afterSeq, limit: limit);
  @override
  Future<ChatMessage> send(String conversationId, SendMessageInput input) =>
      _remote.send(conversationId, input);
  @override
  Future<ChatMessage> edit(String messageId,
          {required String body, List<String>? mentionedUserIds}) =>
      _remote.edit(messageId, body: body, mentionedUserIds: mentionedUserIds);
  @override
  Future<ChatMessage> delete(String messageId) => _remote.delete(messageId);
  @override
  Future<List<ChatReaction>> react(String messageId, String emoji) =>
      _remote.react(messageId, emoji);
  @override
  Future<List<ChatReaction>> unreact(String messageId, String emoji) =>
      _remote.unreact(messageId, emoji);

  @override
  Future<ChatAttachment> upload(String conversationId, String filePath,
          {String? fileName,
          bool voice = false,
          int? durationMs,
          void Function(double progress)? onProgress}) =>
      _remote.upload(conversationId, filePath,
          fileName: fileName,
          voice: voice,
          durationMs: durationMs,
          onProgress: onProgress);
  @override
  Future<ChatAttachment> attachmentUrl(String attachmentId) =>
      _remote.attachmentUrl(attachmentId);

  @override
  Future<LinkTypes> linkTypes(String conversationId) =>
      _remote.linkTypes(conversationId);
  @override
  Future<List<RecordChip>> linkSearch(String conversationId,
          {required String recordType, String query = ''}) =>
      _remote.linkSearch(conversationId,
          recordType: recordType, query: query);
}
