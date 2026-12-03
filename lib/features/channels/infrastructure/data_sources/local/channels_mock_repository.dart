import '../../../domain/entities/chat.dart';
import '../../../domain/repositories/channels_repository.dart';

/// In-memory Channels for mock mode (`ApiConfig.apiEnabled == false`) and
/// widget tests. Seeded like the webapp mock-up: #sales-team with a linked
/// lead, a couple of DMs. Writes stick for the life of the process.
class ChannelsMockRepository implements ChannelsRepository {
  ChannelsMockRepository({DateTime? now}) {
    _seed(now ?? DateTime.now());
  }

  static const me = ChatUser(
      userId: 'u-me', name: 'Manoj Varma', designation: 'Admin');
  static const anjana = ChatUser(
      userId: 'u-am', name: 'Anjana Menon', designation: 'Sales Manager');
  static const rahul = ChatUser(
      userId: 'u-rk', name: 'Rahul Krishnan', designation: 'Sales Executive');
  static const fariz = ChatUser(
      userId: 'u-fa', name: 'Fariz Ahmed', designation: 'Site Engineer');
  static const sneha = ChatUser(
      userId: 'u-st', name: 'Sneha Thomas', designation: 'Sales Executive');
  static const people = [anjana, rahul, fariz, sneha];

  final _conversations = <String, ChatConversation>{};
  final _messages = <String, List<ChatMessage>>{};
  var _ids = 0;

  String _id(String prefix) => '$prefix-${++_ids}';

  void _seed(DateTime now) {
    final today = DateTime(now.year, now.month, now.day, 9);
    ChatConversation group(String id, String title, String description,
            List<ChatUser> members) =>
        ChatConversation(
          conversationId: id,
          kind: ConversationKind.group,
          title: title,
          description: description,
          memberCount: members.length + 1,
          myRole: MemberRole.admin,
          createdAt: DateTime(now.year, 1, 12),
          members: [
            const ChatMember(user: me, role: MemberRole.admin),
            for (final u in members) ChatMember(user: u, role: MemberRole.member),
          ],
        );
    ChatConversation dm(String id, ChatUser peer) => ChatConversation(
          conversationId: id,
          kind: ConversationKind.direct,
          directPeer: peer,
          memberCount: 2,
          myRole: MemberRole.admin,
          createdAt: DateTime(now.year, 1, 12),
          members: [
            const ChatMember(user: me, role: MemberRole.admin),
            ChatMember(user: peer, role: MemberRole.admin),
          ],
        );

    _put(group('c-general', 'general', 'Company-wide announcements', people));
    _put(group('c-sales', 'sales-team',
        'Pipeline, follow-ups and quote approvals', people));
    _put(group('c-proj', 'project-updates', 'Site progress', [fariz, rahul]));
    _put(dm('c-dm-am', anjana));
    _put(dm('c-dm-rk', rahul));
    _put(dm('c-dm-fa', fariz));

    const lead = RecordChip(
      recordType: 'lead',
      recordId: 'lead-1',
      token: 'leads',
      typeLabel: 'Lead',
      title: 'Ramesh Pillai · Kalyan Silks',
      status: 'Won',
    );
    _add('c-sales', anjana,
        'Kalyan Silks has signed. Handing the showroom over to delivery this week. #[0]',
        at: today.add(const Duration(minutes: 12)), links: [lead]);
    _add('c-sales', sneha,
        "Trends Boutique wants rack lighting in the estimate. I'll update the quote today.",
        at: today.add(const Duration(minutes: 30)),
        reactions: const [ChatReaction(emoji: '👍', count: 1, userIds: ['u-am'])]);
    _add('c-sales', anjana,
        'Please update the lead status once the first call is done so the funnel stays current.',
        at: today.add(const Duration(minutes: 41)));
    _add('c-proj', fariz, 'Electrical first fix done at the Kochi site.',
        at: today.add(const Duration(minutes: 50)));
    _add('c-dm-am', anjana,
        'Can you review the quote draft for Trends Boutique before I send it?',
        at: today.add(const Duration(minutes: 5)));
    _add('c-dm-rk', rahul, 'Reached the client office.',
        at: today.add(const Duration(minutes: 20)));
    _add('c-dm-rk', rahul, 'They want a revised layout.',
        at: today.add(const Duration(minutes: 21)));
    // Everything starts read except the two above.
    for (final id in _conversations.keys.toList()) {
      final c = _conversations[id]!;
      final unread = switch (id) { 'c-proj' => 1, 'c-dm-rk' => 2, _ => 0 };
      _conversations[id] = c.copyWith(lastReadSeq: c.lastSeq - unread);
    }
  }

  void _put(ChatConversation c) {
    _conversations[c.conversationId] = c;
    _messages.putIfAbsent(c.conversationId, () => []);
  }

  ChatMessage _add(String cid, ChatUser sender, String body,
      {DateTime? at,
      List<RecordChip> links = const [],
      List<ChatReaction> reactions = const [],
      List<ChatAttachment> attachments = const [],
      String? clientId,
      ReplyPreview? replyTo,
      List<String> mentions = const []}) {
    final c = _conversations[cid]!;
    final seq = c.lastSeq + 1;
    final m = ChatMessage(
      messageId: _id('m'),
      conversationId: cid,
      seq: seq,
      sender: sender,
      body: body,
      links: links,
      reactions: reactions,
      attachments: attachments,
      clientId: clientId,
      replyTo: replyTo,
      mentionedUserIds: mentions,
      createdAt: at ?? DateTime.now(),
    );
    _messages[cid]!.add(m);
    _conversations[cid] = c.copyWith(
      lastSeq: seq,
      lastReadSeq: sender == me ? seq : c.lastReadSeq,
      lastMessageAt: m.createdAt,
      lastMessage: MessagePreview(
          messageId: m.messageId,
          seq: seq,
          kind: MessageKind.user,
          sender: sender,
          body: body,
          hasAttachments: attachments.isNotEmpty,
          createdAt: m.createdAt),
    );
    return m;
  }

  ChatConversation _withUnread(ChatConversation c) =>
      c.copyWith(unreadCount: c.lastSeq - c.lastReadSeq);

  ChatConversation _get(String id) {
    final c = _conversations[id];
    if (c == null) throw StateError('Conversation not found');
    return _withUnread(c);
  }

  @override
  Future<List<ChatUser>> directory({String? query}) async {
    final q = (query ?? '').toLowerCase();
    return [
      for (final p in people)
        if (q.isEmpty || p.name.toLowerCase().contains(q)) p
    ];
  }

  @override
  Future<UnreadSummary> unreadSummary() async {
    final rows = _conversations.values.map(_withUnread);
    return UnreadSummary(
      unreadMessages: rows.fold(0, (s, c) => s + c.unreadCount),
      unreadConversations: rows.where((c) => c.unreadCount > 0).length,
    );
  }

  @override
  Future<InboxPage> inbox({String? before}) async {
    final rows = _conversations.values.map(_withUnread).toList()
      ..sort((a, b) => (b.lastMessageAt ?? DateTime(0))
          .compareTo(a.lastMessageAt ?? DateTime(0)));
    return InboxPage(results: rows);
  }

  @override
  Future<ChatConversation> conversation(String id) async => _get(id);

  @override
  Future<ChatConversation> createChannel(
      {required String title,
      String description = '',
      required List<String> memberIds}) async {
    final id = _id('c');
    _put(ChatConversation(
      conversationId: id,
      kind: ConversationKind.group,
      title: title,
      description: description,
      memberCount: memberIds.length + 1,
      myRole: MemberRole.admin,
      createdAt: DateTime.now(),
      lastMessageAt: DateTime.now(),
      members: [
        const ChatMember(user: me, role: MemberRole.admin),
        for (final p in people)
          if (memberIds.contains(p.userId))
            ChatMember(user: p, role: MemberRole.member),
      ],
    ));
    return _get(id);
  }

  @override
  Future<ChatConversation> openDirect(String userId) async {
    for (final c in _conversations.values) {
      if (c.isDirect && c.directPeer?.userId == userId) return _get(c.conversationId);
    }
    final peer = people.firstWhere((p) => p.userId == userId);
    final id = _id('c-dm');
    _put(ChatConversation(
      conversationId: id,
      kind: ConversationKind.direct,
      directPeer: peer,
      memberCount: 2,
      myRole: MemberRole.admin,
      createdAt: DateTime.now(),
      lastMessageAt: DateTime.now(),
      members: [
        const ChatMember(user: me, role: MemberRole.admin),
        ChatMember(user: peer, role: MemberRole.admin),
      ],
    ));
    return _get(id);
  }

  @override
  Future<ChatConversation> updateConversation(String id,
      {String? title, String? description, int? Function()? retentionDays}) async {
    _conversations[id] = _get(id).copyWith(
        title: title, description: description, retentionDays: retentionDays);
    return _get(id);
  }

  @override
  Future<ChatConversation> addMembers(String id, List<String> userIds) async {
    final c = _get(id);
    final have = {for (final m in c.members) m.user.userId};
    final members = [
      ...c.members,
      for (final p in people)
        if (userIds.contains(p.userId) && !have.contains(p.userId))
          ChatMember(user: p, role: MemberRole.member),
    ];
    _conversations[id] = c.copyWith(members: members, memberCount: members.length);
    return _get(id);
  }

  @override
  Future<ChatConversation> setMemberRole(
      String id, String userId, MemberRole role) async {
    final c = _get(id);
    _conversations[id] = c.copyWith(members: [
      for (final m in c.members)
        m.user.userId == userId ? ChatMember(user: m.user, role: role) : m
    ]);
    return _get(id);
  }

  @override
  Future<void> removeMember(String id, String userId) async {
    final c = _get(id);
    final members = [
      for (final m in c.members)
        if (m.user.userId != userId) m
    ];
    _conversations[id] = c.copyWith(members: members, memberCount: members.length);
  }

  @override
  Future<void> leave(String id) async {
    _conversations.remove(id);
    _messages.remove(id);
  }

  @override
  Future<DateTime?> mute(String id, {DateTime? until, bool forever = false}) async {
    final value = forever ? DateTime(9999) : until;
    _conversations[id] = _get(id).copyWith(mutedUntil: () => value);
    return value;
  }

  @override
  Future<int> markRead(String id, int seq) async {
    final c = _get(id);
    final next = seq > c.lastReadSeq ? seq : c.lastReadSeq;
    _conversations[id] = c.copyWith(lastReadSeq: next);
    return next;
  }

  @override
  Future<List<RecordChip>> linkedRecords(String id) async => [
        for (final m in (_messages[id] ?? const <ChatMessage>[]).reversed)
          ...m.links
      ];

  @override
  Future<MessagePage> messages(String conversationId,
      {int? beforeSeq, int? afterSeq, int limit = 50}) async {
    var rows = List.of(_messages[conversationId] ?? const <ChatMessage>[]);
    if (afterSeq != null) {
      rows = rows.where((m) => m.seq > afterSeq).take(limit).toList();
      return MessagePage(results: rows);
    }
    if (beforeSeq != null) rows = rows.where((m) => m.seq < beforeSeq).toList();
    final more = rows.length > limit;
    return MessagePage(
        results: rows.sublist(more ? rows.length - limit : 0),
        hasMoreBefore: more);
  }

  @override
  Future<ChatMessage> send(String conversationId, SendMessageInput input) async {
    final existing = (_messages[conversationId] ?? const <ChatMessage>[])
        .where((m) => m.clientId == input.clientId);
    if (existing.isNotEmpty) return existing.first;
    ReplyPreview? reply;
    if (input.replyTo != null) {
      final parent = _messages[conversationId]!
          .where((m) => m.messageId == input.replyTo)
          .firstOrNull;
      if (parent != null) {
        reply = ReplyPreview(
            messageId: parent.messageId,
            seq: parent.seq,
            sender: parent.sender,
            body: parent.body.length > 120
                ? parent.body.substring(0, 120)
                : parent.body);
      }
    }
    return _add(conversationId, me, input.body,
        clientId: input.clientId,
        replyTo: reply,
        mentions: input.mentionedUserIds,
        attachments: [
          for (final id in input.attachmentIds)
            if (_uploads[id] case final a?) a
        ],
        links: [
          for (final l in input.links)
            RecordChip(
                recordType: l.recordType,
                recordId: l.recordId,
                typeLabel: l.recordType,
                title: l.recordId)
        ]);
  }

  ChatMessage _replace(String messageId, ChatMessage Function(ChatMessage) f) {
    for (final list in _messages.values) {
      final i = list.indexWhere((m) => m.messageId == messageId);
      if (i >= 0) return list[i] = f(list[i]);
    }
    throw StateError('Message not found');
  }

  @override
  Future<ChatMessage> edit(String messageId,
          {required String body, List<String>? mentionedUserIds}) async =>
      _replace(
          messageId,
          (m) => m.copyWith(
              body: body,
              mentionedUserIds: mentionedUserIds,
              editedAt: DateTime.now()));

  @override
  Future<ChatMessage> delete(String messageId) async => _replace(
      messageId,
      (m) => ChatMessage(
            messageId: m.messageId,
            conversationId: m.conversationId,
            seq: m.seq,
            sender: m.sender,
            createdAt: m.createdAt,
            deletedAt: DateTime.now(),
          ));

  List<ChatReaction> _toggle(String messageId, String emoji, bool add) {
    final m = _replace(messageId, (m) {
      final byEmoji = {for (final r in m.reactions) r.emoji: r};
      final r = byEmoji[emoji];
      final users = {...?r?.userIds};
      add ? users.add(me.userId) : users.remove(me.userId);
      if (users.isEmpty) {
        byEmoji.remove(emoji);
      } else {
        byEmoji[emoji] = ChatReaction(
            emoji: emoji, count: users.length, userIds: users.toList(), me: add);
      }
      return m.copyWith(reactions: byEmoji.values.toList());
    });
    return m.reactions;
  }

  @override
  Future<List<ChatReaction>> react(String messageId, String emoji) async =>
      _toggle(messageId, emoji, true);
  @override
  Future<List<ChatReaction>> unreact(String messageId, String emoji) async =>
      _toggle(messageId, emoji, false);

  final _uploads = <String, ChatAttachment>{};

  @override
  Future<ChatAttachment> upload(String conversationId, String filePath,
      {String? fileName,
      bool voice = false,
      int? durationMs,
      void Function(double progress)? onProgress}) async {
    onProgress?.call(1);
    final name = fileName ?? filePath.split('/').last;
    final a = ChatAttachment(
      attachmentId: _id('a'),
      kind: voice
          ? AttachmentKind.voice
          : (RegExp(r'\.(png|jpe?g|gif|webp|heic)$', caseSensitive: false)
                  .hasMatch(name)
              ? AttachmentKind.image
              : AttachmentKind.file),
      name: name,
      durationMs: durationMs,
    );
    _uploads[a.attachmentId] = a;
    return a;
  }

  @override
  Future<ChatAttachment> attachmentUrl(String attachmentId) async =>
      _uploads[attachmentId] ??
      ChatAttachment(attachmentId: attachmentId, kind: AttachmentKind.file);

  @override
  Future<LinkTypes> linkTypes(String conversationId) async =>
      const LinkTypes(results: [
        LinkType(token: 'leads', recordType: 'lead', label: 'Lead'),
        LinkType(token: 'customers', recordType: 'customer', label: 'Customer'),
        LinkType(token: 'quotes', recordType: 'quotation', label: 'Quote'),
        LinkType(token: 'projects', recordType: 'project', label: 'Project'),
        LinkType(token: 'tickets', recordType: 'issue', label: 'Ticket'),
      ]);

  @override
  Future<List<RecordChip>> linkSearch(String conversationId,
      {required String recordType, String query = ''}) async {
    const sample = [
      RecordChip(
          recordType: 'lead',
          recordId: 'lead-1',
          token: 'leads',
          typeLabel: 'Lead',
          title: 'Ramesh Pillai · Kalyan Silks',
          status: 'Won'),
      RecordChip(
          recordType: 'lead',
          recordId: 'lead-2',
          token: 'leads',
          typeLabel: 'Lead',
          title: 'Trends Boutique',
          status: 'Qualified'),
      RecordChip(
          recordType: 'project',
          recordId: 'proj-1',
          token: 'projects',
          typeLabel: 'Project',
          title: 'Kochi showroom',
          status: 'In progress'),
    ];
    final q = query.toLowerCase();
    return [
      for (final c in sample)
        if (c.recordType == recordType &&
            (q.isEmpty || c.title.toLowerCase().contains(q)))
          c
    ];
  }
}
