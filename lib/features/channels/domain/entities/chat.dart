import 'package:equatable/equatable.dart';

/// Channels (backend app `team_chat`, `docs/apis/team-chat.md`): Slack-style
/// group channels and direct messages between colleagues of one tenant.
///
/// The entities mirror the server serializers one-for-one; the mappers in
/// `ChannelsRemoteDataSource` are the only place that reads raw JSON.

enum ConversationKind { direct, group }

enum MemberRole { admin, member }

enum MessageKind { user, system }

enum AttachmentKind { file, image, audio, video, voice }

enum AttachmentStatus { processing, ready, failed }

/// How the reader may see a linked record (§20.6.3).
enum ChipState { visible, restricted, gone }

/// The record types a message may link to (`MessageRecordLink.record_type`).
const recordTypes = <String>[
  'lead',
  'customer',
  'task',
  'followup',
  'quotation',
  'project',
  'project_task',
  'issue',
];

class ChatUser extends Equatable {
  const ChatUser({
    required this.userId,
    required this.name,
    this.avatar,
    this.designation,
    this.isActive = true,
  });

  final String userId;
  final String name;
  final String? avatar;
  final String? designation;
  final bool isActive;

  @override
  List<Object?> get props => [userId, name, avatar, designation, isActive];
}

class ChatMember extends Equatable {
  const ChatMember({required this.user, required this.role, this.joinedAt});

  final ChatUser user;
  final MemberRole role;
  final DateTime? joinedAt;

  bool get isAdmin => role == MemberRole.admin;

  @override
  List<Object?> get props => [user, role, joinedAt];
}

/// The inbox row's one-line preview of the newest message.
class MessagePreview extends Equatable {
  const MessagePreview({
    required this.messageId,
    required this.seq,
    required this.kind,
    this.sender,
    this.body = '',
    this.systemPayload,
    this.hasAttachments = false,
    this.deleted = false,
    this.createdAt,
  });

  final String messageId;
  final int seq;
  final MessageKind kind;
  final ChatUser? sender;
  final String body;
  final Map<String, dynamic>? systemPayload;
  final bool hasAttachments;
  final bool deleted;
  final DateTime? createdAt;

  @override
  List<Object?> get props => [
        messageId,
        seq,
        kind,
        sender,
        body,
        systemPayload,
        hasAttachments,
        deleted,
        createdAt
      ];
}

class ChatConversation extends Equatable {
  const ChatConversation({
    required this.conversationId,
    required this.kind,
    this.title = '',
    this.description = '',
    this.directPeer,
    this.memberCount = 0,
    this.myRole = MemberRole.member,
    this.retentionDays,
    this.lastSeq = 0,
    this.lastReadSeq = 0,
    this.unreadCount = 0,
    this.unreadMentions = 0,
    this.mutedUntil,
    this.lastMessage,
    this.lastMessageAt,
    this.createdAt,
    this.members = const [],
  });

  final String conversationId;
  final ConversationKind kind;
  final String title;
  final String description;
  final ChatUser? directPeer;
  final int memberCount;
  final MemberRole myRole;
  final int? retentionDays;
  final int lastSeq;
  final int lastReadSeq;
  final int unreadCount;
  final int unreadMentions;

  /// `DateTime(9999)`-ish far future for "forever"; null = not muted.
  final DateTime? mutedUntil;
  final MessagePreview? lastMessage;
  final DateTime? lastMessageAt;
  final DateTime? createdAt;

  /// Filled by the detail endpoint only; empty on inbox rows.
  final List<ChatMember> members;

  bool get isDirect => kind == ConversationKind.direct;
  bool get isGroup => kind == ConversationKind.group;
  bool get amAdmin => myRole == MemberRole.admin;

  /// The name shown everywhere: a group's title, a DM's other person.
  String get displayName =>
      isDirect ? (directPeer?.name ?? 'Direct message') : title;

  bool isMuted([DateTime? now]) =>
      mutedUntil != null && mutedUntil!.isAfter(now ?? DateTime.now());

  ChatConversation copyWith({
    String? title,
    String? description,
    int? memberCount,
    MemberRole? myRole,
    int? Function()? retentionDays,
    int? lastSeq,
    int? lastReadSeq,
    int? unreadCount,
    int? unreadMentions,
    DateTime? Function()? mutedUntil,
    MessagePreview? lastMessage,
    DateTime? lastMessageAt,
    List<ChatMember>? members,
  }) =>
      ChatConversation(
        conversationId: conversationId,
        kind: kind,
        title: title ?? this.title,
        description: description ?? this.description,
        directPeer: directPeer,
        memberCount: memberCount ?? this.memberCount,
        myRole: myRole ?? this.myRole,
        retentionDays:
            retentionDays != null ? retentionDays() : this.retentionDays,
        lastSeq: lastSeq ?? this.lastSeq,
        lastReadSeq: lastReadSeq ?? this.lastReadSeq,
        unreadCount: unreadCount ?? this.unreadCount,
        unreadMentions: unreadMentions ?? this.unreadMentions,
        mutedUntil: mutedUntil != null ? mutedUntil() : this.mutedUntil,
        lastMessage: lastMessage ?? this.lastMessage,
        lastMessageAt: lastMessageAt ?? this.lastMessageAt,
        createdAt: createdAt,
        members: members ?? this.members,
      );

  @override
  List<Object?> get props => [
        conversationId,
        kind,
        title,
        description,
        directPeer,
        memberCount,
        myRole,
        retentionDays,
        lastSeq,
        lastReadSeq,
        unreadCount,
        unreadMentions,
        mutedUntil,
        lastMessage,
        lastMessageAt,
        createdAt,
        members,
      ];
}

/// One page of the inbox. [next] is the opaque `?before=` cursor.
class InboxPage extends Equatable {
  const InboxPage({required this.results, this.next});

  final List<ChatConversation> results;
  final String? next;

  @override
  List<Object?> get props => [results, next];
}

class ReplyPreview extends Equatable {
  const ReplyPreview({
    required this.messageId,
    required this.seq,
    this.sender,
    this.body = '',
    this.deleted = false,
  });

  final String messageId;
  final int seq;
  final ChatUser? sender;
  final String body;
  final bool deleted;

  @override
  List<Object?> get props => [messageId, seq, sender, body, deleted];
}

class ChatAttachment extends Equatable {
  const ChatAttachment({
    required this.attachmentId,
    required this.kind,
    this.status = AttachmentStatus.ready,
    this.name = '',
    this.mimeType = '',
    this.sizeBytes = 0,
    this.durationMs,
    this.url,
    this.urlExpiresAt,
  });

  final String attachmentId;
  final AttachmentKind kind;
  final AttachmentStatus status;
  final String name;
  final String mimeType;
  final int sizeBytes;
  final int? durationMs;
  final String? url;

  /// When [url] stops working; re-sign through `attachments/{id}/url/`.
  final DateTime? urlExpiresAt;

  bool get isImage =>
      kind == AttachmentKind.image || mimeType.startsWith('image/');
  bool get isAudio =>
      kind == AttachmentKind.voice || kind == AttachmentKind.audio;

  bool urlExpired([DateTime? now]) =>
      url == null ||
      (urlExpiresAt != null &&
          !urlExpiresAt!
              .isAfter((now ?? DateTime.now()).add(const Duration(seconds: 10))));

  @override
  List<Object?> get props => [
        attachmentId,
        kind,
        status,
        name,
        mimeType,
        sizeBytes,
        durationMs,
        url,
        urlExpiresAt
      ];
}

/// A record as the reader may see it — inline (`#[N]`) or as a card.
class RecordChip extends Equatable {
  const RecordChip({
    required this.recordType,
    required this.recordId,
    this.token = '',
    this.typeLabel = '',
    this.state = ChipState.visible,
    this.title = '',
    this.context = '',
    this.status = '',
  });

  final String recordType;
  final String recordId;

  /// The `#token` the composer uses for this type (`leads`, `projects`, …).
  final String token;
  final String typeLabel;
  final ChipState state;
  final String title;
  final String context;
  final String status;

  @override
  List<Object?> get props =>
      [recordType, recordId, token, typeLabel, state, title, context, status];
}

class ChatReaction extends Equatable {
  const ChatReaction({
    required this.emoji,
    required this.count,
    this.userIds = const [],
    this.me = false,
  });

  final String emoji;
  final int count;
  final List<String> userIds;
  final bool me;

  @override
  List<Object?> get props => [emoji, count, userIds, me];
}

class ChatMessage extends Equatable {
  const ChatMessage({
    required this.messageId,
    required this.conversationId,
    required this.seq,
    this.kind = MessageKind.user,
    this.sender,
    this.body = '',
    this.systemPayload,
    this.replyTo,
    this.attachments = const [],
    this.links = const [],
    this.mentionedUserIds = const [],
    this.reactions = const [],
    this.clientId,
    this.editedAt,
    this.deletedAt,
    this.deletedByAdmin = false,
    this.createdAt,
    this.pending = false,
    this.failed = false,
  });

  /// Sentinel seq of an optimistic message: sorts after every confirmed one.
  static const pendingSeq = 1 << 53;

  final String messageId;
  final String conversationId;
  final int seq;
  final MessageKind kind;
  final ChatUser? sender;
  final String body;
  final Map<String, dynamic>? systemPayload;
  final ReplyPreview? replyTo;
  final List<ChatAttachment> attachments;
  final List<RecordChip> links;
  final List<String> mentionedUserIds;
  final List<ChatReaction> reactions;
  final String? clientId;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final bool deletedByAdmin;
  final DateTime? createdAt;

  /// Client-only: an optimistic send still in flight / refused.
  final bool pending;
  final bool failed;

  bool get isSystem => kind == MessageKind.system;
  bool get isDeleted => deletedAt != null;
  bool get isConfirmed => !pending && !failed;

  ChatMessage copyWith({
    String? body,
    List<ChatAttachment>? attachments,
    List<String>? mentionedUserIds,
    List<ChatReaction>? reactions,
    DateTime? editedAt,
    bool? pending,
    bool? failed,
  }) =>
      ChatMessage(
        messageId: messageId,
        conversationId: conversationId,
        seq: seq,
        kind: kind,
        sender: sender,
        body: body ?? this.body,
        systemPayload: systemPayload,
        replyTo: replyTo,
        attachments: attachments ?? this.attachments,
        links: links,
        mentionedUserIds: mentionedUserIds ?? this.mentionedUserIds,
        reactions: reactions ?? this.reactions,
        clientId: clientId,
        editedAt: editedAt ?? this.editedAt,
        deletedAt: deletedAt,
        deletedByAdmin: deletedByAdmin,
        createdAt: createdAt,
        pending: pending ?? this.pending,
        failed: failed ?? this.failed,
      );

  @override
  List<Object?> get props => [
        messageId,
        conversationId,
        seq,
        kind,
        sender,
        body,
        systemPayload,
        replyTo,
        attachments,
        links,
        mentionedUserIds,
        reactions,
        clientId,
        editedAt,
        deletedAt,
        deletedByAdmin,
        createdAt,
        pending,
        failed,
      ];
}

/// One page of a conversation's messages, ascending by seq.
class MessagePage extends Equatable {
  const MessagePage({
    required this.results,
    this.hasMoreBefore = false,
    this.hasMoreAfter = false,
  });

  final List<ChatMessage> results;
  final bool hasMoreBefore;
  final bool hasMoreAfter;

  @override
  List<Object?> get props => [results, hasMoreBefore, hasMoreAfter];
}

class UnreadSummary extends Equatable {
  const UnreadSummary({
    this.unreadMessages = 0,
    this.unreadMentions = 0,
    this.unreadConversations = 0,
  });

  final int unreadMessages;
  final int unreadMentions;
  final int unreadConversations;

  @override
  List<Object?> get props =>
      [unreadMessages, unreadMentions, unreadConversations];
}

class LinkType extends Equatable {
  const LinkType(
      {required this.token, required this.recordType, required this.label});

  final String token;
  final String recordType;
  final String label;

  @override
  List<Object?> get props => [token, recordType, label];
}

class LinkTypes extends Equatable {
  const LinkTypes({this.results = const [], this.linkingAvailable = true});

  final List<LinkType> results;

  /// False in a group over 50 members (`RECORD_LINKING_UNAVAILABLE`).
  final bool linkingAvailable;

  @override
  List<Object?> get props => [results, linkingAvailable];
}

/// What the composer posts (`SendMessageInput`).
class SendMessageInput extends Equatable {
  const SendMessageInput({
    required this.clientId,
    this.body = '',
    this.replyTo,
    this.attachmentIds = const [],
    this.links = const [],
    this.mentionedUserIds = const [],
  });

  final String clientId;
  final String body;
  final String? replyTo;
  final List<String> attachmentIds;
  final List<({String recordType, String recordId})> links;
  final List<String> mentionedUserIds;

  Map<String, dynamic> toJson() => {
        'client_id': clientId,
        'body': body,
        'reply_to': replyTo,
        'attachment_ids': attachmentIds,
        'links': [
          for (final l in links)
            {'record_type': l.recordType, 'record_id': l.recordId}
        ],
        'mentioned_user_ids': mentionedUserIds,
      };

  @override
  List<Object?> get props =>
      [clientId, body, replyTo, attachmentIds, links, mentionedUserIds];
}
