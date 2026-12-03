import 'package:dio/dio.dart';

import '../../../../../core/network/api_endpoints.dart';
import '../../../../../core/network/api_service.dart';
import '../../../domain/entities/chat.dart';

/// Remote Channels (`/team-chat/`). HTTP + JSON → entity mapping only. The
/// mappers are static and lenient (a malformed row is skipped, a missing field
/// reads as its default) so they can be unit-tested on raw JSON and reused by
/// the socket, whose frames carry the same serializer shapes.
///
/// Writes go out as `background` so a chat message neither ticks the app-wide
/// refresh (every list on screen would refetch per message) nor raises the
/// shell's error toast — the conversation shows its own "Not sent" state.
class ChannelsRemoteDataSource {
  const ChannelsRemoteDataSource(this._api);

  final ApiService _api;

  // ── people / badge ──
  Future<List<ChatUser>> directory({String? query}) async {
    final body = await _api.get(ApiEndpoints.teamChatDirectory,
        query: {if (query != null && query.isNotEmpty) 'q': query});
    return _list(body, mapUser);
  }

  Future<UnreadSummary> unreadSummary() async =>
      mapUnreadSummary(await _api.get(ApiEndpoints.teamChatUnreadSummary,
          quiet: true));

  // ── conversations ──
  Future<InboxPage> inbox({String? before}) async {
    final body = await _api.get(ApiEndpoints.teamChatConversations,
        query: {if (before != null) 'before': before});
    return InboxPage(
      results: _list(body, mapConversation),
      next: body is Map && body['next'] is String ? body['next'] as String : null,
    );
  }

  Future<ChatConversation> conversation(String id) async =>
      _conversation(await _api.get(ApiEndpoints.teamChatConversation(id)));

  Future<ChatConversation> createChannel(
          {required String title,
          String description = '',
          required List<String> memberIds}) async =>
      _conversation(await _api.post(ApiEndpoints.teamChatConversations,
          body: {
            'title': title,
            'description': description,
            'member_ids': memberIds,
          },
          background: true));

  Future<ChatConversation> openDirect(String userId) async =>
      _conversation(await _api.post(ApiEndpoints.teamChatDirect,
          body: {'user_id': userId}, background: true));

  Future<ChatConversation> updateConversation(String id,
          {String? title,
          String? description,
          int? Function()? retentionDays}) async =>
      _conversation(await _api.patch(ApiEndpoints.teamChatConversation(id),
          body: {
            if (title != null) 'title': title,
            if (description != null) 'description': description,
            if (retentionDays != null) 'retention_days': retentionDays(),
          },
          background: true));

  Future<ChatConversation> addMembers(String id, List<String> userIds) async =>
      _conversation(await _api.post(
          ApiEndpoints.teamChatConversationAction(id, 'members'),
          body: {'user_ids': userIds},
          background: true));

  Future<ChatConversation> setMemberRole(
          String id, String userId, MemberRole role) async =>
      _conversation(await _api.patch(ApiEndpoints.teamChatMember(id, userId),
          body: {'role': role.name}, background: true));

  Future<void> removeMember(String id, String userId) =>
      _api.delete(ApiEndpoints.teamChatMember(id, userId), quiet: true);

  Future<void> leave(String id) => _api.post(
      ApiEndpoints.teamChatConversationAction(id, 'leave'),
      background: true);

  Future<DateTime?> mute(String id,
      {DateTime? until, bool forever = false}) async {
    final body = await _api.post(
        ApiEndpoints.teamChatConversationAction(id, 'mute'),
        body: {
          'until': forever ? 'forever' : until?.toUtc().toIso8601String()
        },
        background: true);
    return body is Map ? _date(body['muted_until']) : null;
  }

  Future<int> markRead(String id, int seq) async {
    final body = await _api.post(
        ApiEndpoints.teamChatConversationAction(id, 'read'),
        body: {'seq': seq},
        background: true);
    return body is Map ? _int(body['last_read_seq'], seq) : seq;
  }

  Future<List<RecordChip>> linkedRecords(String id) async => _list(
      await _api.get(ApiEndpoints.teamChatConversationAction(id, 'linked-records'),
          quiet: true),
      mapChip);

  // ── messages ──
  Future<MessagePage> messages(String conversationId,
      {int? beforeSeq, int? afterSeq, int limit = 50}) async {
    final body = await _api.get(ApiEndpoints.teamChatMessages(conversationId),
        query: {
          if (beforeSeq != null) 'before_seq': beforeSeq,
          if (afterSeq != null) 'after_seq': afterSeq,
          'limit': limit,
        });
    return mapMessagePage(body);
  }

  Future<ChatMessage> send(String conversationId, SendMessageInput input) async =>
      _message(await _api.post(ApiEndpoints.teamChatMessages(conversationId),
          body: input.toJson(), background: true));

  Future<ChatMessage> edit(String messageId,
          {required String body, List<String>? mentionedUserIds}) async =>
      _message(await _api.patch(ApiEndpoints.teamChatMessage(messageId),
          body: {
            'body': body,
            if (mentionedUserIds != null) 'mentioned_user_ids': mentionedUserIds,
          },
          background: true));

  Future<ChatMessage> delete(String messageId) async =>
      _message(await _api.delete(ApiEndpoints.teamChatMessage(messageId),
          quiet: true));

  Future<List<ChatReaction>> react(String messageId, String emoji) async =>
      mapReactions(await _api.post(ApiEndpoints.teamChatReactions(messageId),
          body: {'emoji': emoji}, background: true));

  Future<List<ChatReaction>> unreact(String messageId, String emoji) async =>
      mapReactions(await _api.delete(
          '${ApiEndpoints.teamChatReactions(messageId)}?emoji=${Uri.encodeQueryComponent(emoji)}',
          quiet: true));

  // ── files ──
  Future<ChatAttachment> upload(String conversationId, String filePath,
      {String? fileName,
      bool voice = false,
      int? durationMs,
      void Function(double progress)? onProgress}) async {
    final form = FormData.fromMap({
      'conversation_id': conversationId,
      'file': await MultipartFile.fromFile(filePath, filename: fileName),
      if (voice) 'voice': 'true',
      if (durationMs != null) 'duration_ms': '$durationMs',
    });
    final body = await _api.postForm(ApiEndpoints.teamChatAttachments, form,
        background: true,
        onSendProgress: onProgress == null
            ? null
            : (sent, total) => onProgress(total > 0 ? sent / total : 0));
    return _attachment(body);
  }

  Future<ChatAttachment> attachmentUrl(String attachmentId) async =>
      _attachment(await _api.get(ApiEndpoints.teamChatAttachmentUrl(attachmentId),
          quiet: true));

  // ── record links ──
  Future<LinkTypes> linkTypes(String conversationId) async => mapLinkTypes(
      await _api.get(ApiEndpoints.teamChatLinkTypes,
          query: {'conversation': conversationId}, quiet: true));

  Future<List<RecordChip>> linkSearch(String conversationId,
          {required String recordType, String query = ''}) async =>
      _list(
          await _api.get(ApiEndpoints.teamChatLinkSearch, query: {
            'conversation': conversationId,
            'type': recordType,
            if (query.isNotEmpty) 'q': query,
          }),
          mapChip);

  // ── strict unwrappers ──
  static ChatConversation _conversation(dynamic body) {
    final c = body is Map ? mapConversation(Map<String, dynamic>.from(body)) : null;
    if (c == null) throw const FormatException('Unexpected response from the server.');
    return c;
  }

  static ChatMessage _message(dynamic body) {
    final m = body is Map ? mapMessage(Map<String, dynamic>.from(body)) : null;
    if (m == null) throw const FormatException('Unexpected response from the server.');
    return m;
  }

  static ChatAttachment _attachment(dynamic body) {
    final a = body is Map ? mapAttachment(Map<String, dynamic>.from(body)) : null;
    if (a == null) throw const FormatException('Unexpected response from the server.');
    return a;
  }

  static List<T> _list<T>(dynamic body, T? Function(Map<String, dynamic>) map) {
    final rows = body is Map && body['results'] is List
        ? body['results'] as List
        : (body is List ? body : const []);
    return [
      for (final r in rows)
        if (r is Map)
          if (map(Map<String, dynamic>.from(r)) case final v?) v,
    ];
  }

  // ── mappers ────────────────────────────────────────────────────────────────
  static int _int(Object? v, [int fallback = 0]) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;
  static int? _intOrNull(Object? v) =>
      v is num ? v.toInt() : int.tryParse('${v ?? ''}');
  static String _str(Object? v) => v is String ? v : (v == null ? '' : '$v');
  static String? _strOrNull(Object? v) =>
      v is String && v.isNotEmpty ? v : null;
  static DateTime? _date(Object? v) =>
      v is String ? DateTime.tryParse(v)?.toLocal() : null;
  static Map<String, dynamic>? _map(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : null;
  static List<String> _ids(Object? v) =>
      v is List ? [for (final e in v) if (e != null) '$e'] : const [];

  static T _enum<T extends Enum>(List<T> values, Object? raw, T fallback) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return fallback;
  }

  static ChatUser? mapUser(Map<String, dynamic>? j) {
    if (j == null) return null;
    final id = _str(j['user_id'] ?? j['id']);
    if (id.isEmpty) return null;
    return ChatUser(
      userId: id,
      name: _str(j['name']).isEmpty ? 'Someone' : _str(j['name']),
      avatar: _strOrNull(j['avatar']),
      designation: _strOrNull(j['designation']),
      isActive: j['is_active'] != false,
    );
  }

  static ChatMember? mapMember(Map<String, dynamic> j) {
    final user = mapUser(j);
    if (user == null) return null;
    return ChatMember(
      user: user,
      role: _enum(MemberRole.values, j['role'], MemberRole.member),
      joinedAt: _date(j['joined_at']),
    );
  }

  static MessagePreview? mapPreview(Map<String, dynamic>? j) {
    if (j == null) return null;
    return MessagePreview(
      messageId: _str(j['message_id']),
      seq: _int(j['seq']),
      kind: _enum(MessageKind.values, j['kind'], MessageKind.user),
      sender: mapUser(_map(j['sender'])),
      body: _str(j['body']),
      systemPayload: _map(j['system_payload']),
      hasAttachments: j['has_attachments'] == true,
      deleted: j['deleted'] == true,
      createdAt: _date(j['created_at']),
    );
  }

  static ChatConversation? mapConversation(Map<String, dynamic> j) {
    final id = _str(j['conversation_id']);
    if (id.isEmpty) return null;
    final members = j['members'] is List
        ? [
            for (final m in j['members'] as List)
              if (m is Map)
                if (mapMember(Map<String, dynamic>.from(m)) case final v?) v,
          ]
        : const <ChatMember>[];
    return ChatConversation(
      conversationId: id,
      kind: _enum(ConversationKind.values, j['kind'], ConversationKind.group),
      title: _str(j['title']),
      description: _str(j['description']),
      directPeer: mapUser(_map(j['direct_peer'])),
      memberCount: _int(j['member_count'], members.length),
      myRole: _enum(MemberRole.values, j['my_role'], MemberRole.member),
      retentionDays: _intOrNull(j['retention_days']),
      lastSeq: _int(j['last_seq']),
      lastReadSeq: _int(j['last_read_seq']),
      unreadCount: _int(j['unread_count']),
      unreadMentions: _int(j['unread_mentions']),
      mutedUntil: _date(j['muted_until']),
      lastMessage: mapPreview(_map(j['last_message'])),
      lastMessageAt: _date(j['last_message_at']),
      createdAt: _date(j['created_at']),
      members: members,
    );
  }

  static ChatAttachment? mapAttachment(Map<String, dynamic> j) {
    final id = _str(j['attachment_id']);
    if (id.isEmpty) return null;
    final expires = _intOrNull(j['url_expires_at']);
    return ChatAttachment(
      attachmentId: id,
      kind: _enum(AttachmentKind.values, j['kind'], AttachmentKind.file),
      status: _enum(AttachmentStatus.values, j['status'], AttachmentStatus.ready),
      name: _str(j['name'] ?? j['original_name']),
      mimeType: _str(j['mime_type']),
      sizeBytes: _int(j['size_bytes']),
      durationMs: _intOrNull(j['duration_ms']),
      url: _strOrNull(j['url']),
      urlExpiresAt: expires == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(expires * 1000),
    );
  }

  static RecordChip? mapChip(Map<String, dynamic> j) {
    final type = _str(j['record_type']);
    final id = _str(j['record_id']);
    if (type.isEmpty || id.isEmpty) return null;
    return RecordChip(
      recordType: type,
      recordId: id,
      token: _str(j['token']),
      typeLabel: _str(j['type_label']),
      state: _enum(ChipState.values, j['state'], ChipState.visible),
      title: _str(j['title']),
      context: _str(j['context']),
      status: _str(j['status']),
    );
  }

  static List<ChatReaction> mapReactions(Object? raw) {
    final rows = raw is Map ? raw['reactions'] : raw;
    if (rows is! List) return const [];
    return [
      for (final r in rows)
        if (r is Map && _str(r['emoji']).isNotEmpty)
          ChatReaction(
            emoji: _str(r['emoji']),
            count: _int(r['count'], _ids(r['user_ids']).length),
            userIds: _ids(r['user_ids']),
            me: r['me'] == true,
          ),
    ];
  }

  static ReplyPreview? _reply(Map<String, dynamic>? j) {
    if (j == null || _str(j['message_id']).isEmpty) return null;
    return ReplyPreview(
      messageId: _str(j['message_id']),
      seq: _int(j['seq']),
      sender: mapUser(_map(j['sender'])),
      body: _str(j['body']),
      deleted: j['deleted'] == true,
    );
  }

  static ChatMessage? mapMessage(Map<String, dynamic> j) {
    final id = _str(j['message_id']);
    if (id.isEmpty) return null;
    return ChatMessage(
      messageId: id,
      conversationId: _str(j['conversation_id']),
      seq: _int(j['seq']),
      kind: _enum(MessageKind.values, j['kind'], MessageKind.user),
      sender: mapUser(_map(j['sender'])),
      body: _str(j['body']),
      systemPayload: _map(j['system_payload']),
      replyTo: _reply(_map(j['reply_to'])),
      attachments: _list(j['attachments'], mapAttachment),
      links: _list(j['links'], mapChip),
      mentionedUserIds: _ids(j['mentioned_user_ids']),
      reactions: mapReactions(j['reactions']),
      clientId: _strOrNull(j['client_id']),
      editedAt: _date(j['edited_at']),
      deletedAt: _date(j['deleted_at']),
      deletedByAdmin: j['deleted_by_admin'] == true,
      createdAt: _date(j['created_at']),
    );
  }

  static MessagePage mapMessagePage(Object? body) {
    final page = MessagePage(
      results: _list(body, mapMessage)..sort((a, b) => a.seq.compareTo(b.seq)),
      hasMoreBefore: body is Map && body['has_more_before'] == true,
      hasMoreAfter: body is Map && body['has_more_after'] == true,
    );
    return page;
  }

  static UnreadSummary mapUnreadSummary(Object? body) => body is Map
      ? UnreadSummary(
          unreadMessages: _int(body['unread_messages']),
          unreadMentions: _int(body['unread_mentions']),
          unreadConversations: _int(body['unread_conversations']),
        )
      : const UnreadSummary();

  static LinkTypes mapLinkTypes(Object? body) {
    final rows = body is Map && body['results'] is List
        ? body['results'] as List
        : const [];
    return LinkTypes(
      results: [
        for (final r in rows)
          if (r is Map && _str(r['token']).isNotEmpty)
            LinkType(
              token: _str(r['token']),
              recordType: _str(r['record_type']),
              label: _str(r['label']),
            ),
      ],
      linkingAvailable: !(body is Map && body['linking_available'] == false),
    );
  }
}
