import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/api_config.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/app_error.dart';
import '../../../../core/network/auth_interceptor.dart';
import '../../../../core/network/network_providers.dart';
import '../../../accounting/application/providers/accounting_providers.dart';
import '../../../auth/application/providers/auth_providers.dart';
import '../../domain/entities/chat.dart';
import '../../domain/repositories/channels_repository.dart';
import '../../infrastructure/data_sources/local/channels_mock_repository.dart';
import '../../infrastructure/data_sources/remote/channels_remote_ds.dart';
import '../../infrastructure/realtime/channels_socket.dart';
import '../../infrastructure/repositories/channels_api_repository.dart';
import '../channels_rules.dart';

/// DI seam: API-backed when a base URL is configured, else the in-memory mock.
final channelsRepositoryProvider = Provider<ChannelsRepository>((ref) {
  if (!ApiConfig.apiEnabled) return ChannelsMockRepository();
  return ChannelsApiRepository(
      ChannelsRemoteDataSource(ref.watch(apiServiceProvider)));
});

/// The signed-in user's id ('' when signed out). Members, senders and
/// mentions are compared against it.
final channelsMyIdProvider = Provider<String>((ref) {
  if (!ApiConfig.apiEnabled) return ChannelsMockRepository.me.userId;
  return ref.watch(sessionControllerProvider.select((s) => s.user?.id)) ?? '';
});

final channelsMeProvider = Provider<ChatUser>((ref) {
  if (!ApiConfig.apiEnabled) return ChannelsMockRepository.me;
  final u = ref.watch(sessionControllerProvider.select((s) => s.user));
  return ChatUser(
      userId: u?.id ?? '',
      name: (u?.fullName ?? '').isEmpty ? 'You' : u!.fullName,
      designation: u?.designation);
});

/// Whether Channels is on for this tenant: the `team_chat` plan feature
/// (fail-open while the plan is unknown — the server enforces it anyway with
/// 403 `feature_not_in_plan` / socket close 4004).
final channelsEnabledProvider = Provider<bool>((ref) {
  if (!ApiConfig.apiEnabled) return true;
  final features = ref.watch(planFeaturesProvider).valueOrNull;
  return features == null || features.contains('team_chat');
});

/// The app-wide socket, alive while signed in and the feature is on. The
/// realtime gate in the shell starts / stops it with the app lifecycle.
/// Null in mock mode (nothing to connect to).
final channelsSocketProvider = Provider<ChannelsSocket?>((ref) {
  if (!ApiConfig.apiEnabled) return null;
  final userId = ref.watch(channelsMyIdProvider);
  if (userId.isEmpty || !ref.watch(channelsEnabledProvider)) return null;
  final api = ref.watch(apiServiceProvider);
  final socket = ChannelsSocket(
    url: ApiConfig.teamChatWsUrl,
    // The socket takes the token in its URL and cannot refresh it in flight,
    // so a near-expiry token is renewed first: any authenticated REST call
    // runs the interceptor's pre-flight refresh.
    freshToken: () async {
      final t = api.tokens.accessToken;
      if (t != null && !AuthInterceptor.expiresSoon(t)) return t;
      await api.get(ApiEndpoints.teamChatUnreadSummary, quiet: true);
      return api.tokens.accessToken;
    },
  );
  ref.onDispose(socket.dispose);
  return socket;
});

/// The conversation on screen (set by the conversation screen). The socket
/// tells the server so it does not push it; foreground banners skip it too.
final channelsViewingProvider = StateProvider<String?>((ref) => null);

// ── unread badge ─────────────────────────────────────────────────────────────

/// `unread-summary/` for the drawer / header badges: refreshed on socket
/// events, and polled every 2 minutes as a backstop (webapp parity).
final channelsUnreadProvider =
    StateNotifierProvider<UnreadController, UnreadSummary>((ref) {
  final enabled = ref.watch(channelsEnabledProvider) &&
      ref.watch(channelsMyIdProvider).isNotEmpty;
  return UnreadController(
    ref.watch(channelsRepositoryProvider),
    enabled ? ref.watch(channelsSocketProvider) : null,
    enabled: enabled,
  );
});

class UnreadController extends StateNotifier<UnreadSummary> {
  UnreadController(this._repo, ChannelsSocket? socket, {bool enabled = true})
      : super(const UnreadSummary()) {
    if (!enabled) return;
    refresh();
    _poll = Timer.periodic(const Duration(minutes: 2), (_) => refresh());
    if (socket != null) {
      _subs.add(socket.events.listen((e) {
        if (e.type.startsWith('message.') ||
            e.type == 'read.updated' ||
            e.type.startsWith('conversation.')) {
          _debounced();
        }
      }));
      _subs.add(socket.connected.listen((_) => refresh()));
    }
  }

  final ChannelsRepository _repo;
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _poll;
  Timer? _debounce;

  void _debounced() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), refresh);
  }

  Future<void> refresh() async {
    try {
      final s = await _repo.unreadSummary();
      if (mounted) state = s;
    } on Object {
      // Keep the last known count; the next poll tries again.
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _debounce?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

// ── inbox ────────────────────────────────────────────────────────────────────

class InboxState {
  const InboxState({
    this.rows = const [],
    this.next,
    this.loading = true,
    this.loadingMore = false,
    this.error,
  });

  final List<ChatConversation> rows;
  final String? next;
  final bool loading;
  final bool loadingMore;
  final Object? error;

  bool get hasMore => next != null;

  InboxState copyWith({
    List<ChatConversation>? rows,
    String? Function()? next,
    bool? loading,
    bool? loadingMore,
    Object? Function()? error,
  }) =>
      InboxState(
        rows: rows ?? this.rows,
        next: next != null ? next() : this.next,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        error: error != null ? error() : this.error,
      );
}

/// Kept for the session (rebuilt when the user or socket changes) so a chat
/// opened from a push can clear its row's badge without a throwaway fetch.
final channelsInboxProvider =
    StateNotifierProvider<InboxController, InboxState>((ref) {
  return InboxController(
    ref.watch(channelsRepositoryProvider),
    ref.watch(channelsSocketProvider),
  );
});

class InboxController extends StateNotifier<InboxState> {
  InboxController(this._repo, ChannelsSocket? socket)
      : super(const InboxState()) {
    load();
    if (socket != null) {
      _subs.add(socket.events.listen((e) {
        if (e.type == 'typing' || e.type == 'attachment.ready') return;
        _debounced();
      }));
      _subs.add(socket.connected.listen((_) => load(silent: true)));
    }
  }

  final ChannelsRepository _repo;
  final _subs = <StreamSubscription<dynamic>>[];
  Timer? _debounce;

  void _debounced() {
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 300), () => load(silent: true));
  }

  /// First page again. [silent] keeps the rows on screen while it loads.
  Future<void> load({bool silent = false}) async {
    if (!silent) state = state.copyWith(loading: true, error: () => null);
    try {
      final page = await _repo.inbox();
      if (!mounted) return;
      // Keep pages already scrolled into beyond the first one.
      final firstIds = {for (final c in page.results) c.conversationId};
      final tail = state.rows.length > page.results.length
          ? [
              for (final c in state.rows.skip(page.results.length))
                if (!firstIds.contains(c.conversationId)) c
            ]
          : const <ChatConversation>[];
      state = InboxState(
        rows: [...page.results, ...tail],
        next: tail.isEmpty ? page.next : state.next,
        loading: false,
      );
    } on Object catch (e) {
      if (!mounted) return;
      state = state.copyWith(loading: false, error: () => e);
    }
  }

  Future<void> loadMore() async {
    final cursor = state.next;
    if (cursor == null || state.loadingMore) return;
    state = state.copyWith(loadingMore: true);
    try {
      final page = await _repo.inbox(before: cursor);
      if (!mounted) return;
      final have = {for (final c in state.rows) c.conversationId};
      state = state.copyWith(
        rows: [
          ...state.rows,
          for (final c in page.results)
            if (!have.contains(c.conversationId)) c
        ],
        next: () => page.next,
        loadingMore: false,
      );
    } on Object {
      if (mounted) state = state.copyWith(loadingMore: false);
    }
  }

  /// Puts a conversation the user just opened / created at the top.
  void upsert(ChatConversation c) {
    state = state.copyWith(rows: [
      c,
      for (final r in state.rows)
        if (r.conversationId != c.conversationId) r
    ]);
  }

  void remove(String conversationId) {
    state = state.copyWith(rows: [
      for (final r in state.rows)
        if (r.conversationId != conversationId) r
    ]);
  }

  /// Clears a row's badge as soon as it is read, before the refetch.
  void markReadLocally(String conversationId, int seq) {
    state = state.copyWith(rows: [
      for (final r in state.rows)
        r.conversationId == conversationId && seq >= r.lastReadSeq
            ? r.copyWith(
                lastReadSeq: seq,
                unreadCount: (r.lastSeq - seq).clamp(0, 1 << 30),
                unreadMentions: 0)
            : r
    ]);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

// ── one conversation ─────────────────────────────────────────────────────────

class ConversationState {
  const ConversationState({
    this.conversation,
    this.messages = const [],
    this.hasMoreBefore = false,
    this.loading = true,
    this.loadingOlder = false,
    this.error,
    this.removed = false,
    this.typing = const {},
  });

  final ChatConversation? conversation;

  /// Ascending by seq; optimistic sends last.
  final List<ChatMessage> messages;
  final bool hasMoreBefore;
  final bool loading;
  final bool loadingOlder;
  final Object? error;

  /// The user was removed / left, or the conversation is gone.
  final bool removed;

  /// userId → when their last "typing" frame arrived.
  final Map<String, DateTime> typing;

  ConversationState copyWith({
    ChatConversation? conversation,
    List<ChatMessage>? messages,
    bool? hasMoreBefore,
    bool? loading,
    bool? loadingOlder,
    Object? Function()? error,
    bool? removed,
    Map<String, DateTime>? typing,
  }) =>
      ConversationState(
        conversation: conversation ?? this.conversation,
        messages: messages ?? this.messages,
        hasMoreBefore: hasMoreBefore ?? this.hasMoreBefore,
        loading: loading ?? this.loading,
        loadingOlder: loadingOlder ?? this.loadingOlder,
        error: error != null ? error() : this.error,
        removed: removed ?? this.removed,
        typing: typing ?? this.typing,
      );

  /// Names of the people typing right now (not me).
  List<String> typingNames(String myId, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final names = {
      for (final m in conversation?.members ?? const <ChatMember>[])
        m.user.userId: m.user.name
    };
    return [
      for (final e in typing.entries)
        if (e.key != myId && n.difference(e.value) < typingTtl)
          names[e.key] ?? 'Someone'
    ];
  }

  /// userId → name of every member, for mentions and system lines.
  Map<String, String> get names => {
        for (final m in conversation?.members ?? const <ChatMember>[])
          m.user.userId: m.user.name
      };
}

final conversationControllerProvider = StateNotifierProvider.autoDispose
    .family<ConversationController, ConversationState, String>((ref, id) {
  final c = ConversationController(
    id,
    ref.watch(channelsRepositoryProvider),
    ref.watch(channelsSocketProvider),
    me: ref.watch(channelsMeProvider),
    onRead: (seq) {
      ref.read(channelsInboxProvider.notifier).markReadLocally(id, seq);
      ref.read(channelsUnreadProvider.notifier).refresh();
    },
  );
  return c;
});

class ConversationController extends StateNotifier<ConversationState> {
  ConversationController(this.id, this._repo, this._socket,
      {required this.me, this.onRead, this.pageSize = 50})
      : super(const ConversationState()) {
    load();
    final socket = _socket;
    if (socket != null) {
      _subs.add(socket.events.listen(_onEvent));
      _subs.add(socket.connected.listen((_) => catchUp(refreshDetail: true)));
    }
  }

  final String id;
  final ChannelsRepository _repo;
  final ChannelsSocket? _socket;
  final ChatUser me;
  final void Function(int seq)? onRead;
  final int pageSize;
  final _subs = <StreamSubscription<dynamic>>[];
  bool _markingRead = false;

  /// Inputs of sends that failed, by client id, so Retry re-posts the same
  /// payload with the same idempotency key.
  final _failedInputs = <String, SendMessageInput>{};

  Future<void> load() async {
    state = state.copyWith(loading: true, error: () => null);
    try {
      final results = await Future.wait([
        _repo.conversation(id),
        _repo.messages(id, limit: pageSize),
      ]);
      if (!mounted) return;
      final convo = results[0] as ChatConversation;
      final page = results[1] as MessagePage;
      state = state.copyWith(
        conversation: convo,
        messages: mergeMessages(
            [for (final m in state.messages) if (!m.isConfirmed) m],
            page.results),
        hasMoreBefore: page.hasMoreBefore,
        loading: false,
      );
    } on Object catch (e) {
      if (!mounted) return;
      state = state.copyWith(loading: false, error: () => e);
    }
  }

  Future<void> refreshDetail() async {
    try {
      final c = await _repo.conversation(id);
      if (mounted) state = state.copyWith(conversation: c);
    } on AppError catch (e) {
      // 404: no longer a member (removed while away), or deleted.
      if (mounted && e.type == AppErrorType.notFound) {
        state = state.copyWith(removed: true);
      }
    } on Object {
      // Keep what is on screen.
    }
  }

  Future<void> loadOlder() async {
    if (!state.hasMoreBefore || state.loadingOlder) return;
    final first = state.messages.where((m) => m.isConfirmed).firstOrNull;
    if (first == null) return;
    state = state.copyWith(loadingOlder: true);
    try {
      final page =
          await _repo.messages(id, beforeSeq: first.seq, limit: pageSize);
      if (!mounted) return;
      state = state.copyWith(
        messages: mergeMessages(state.messages, page.results),
        hasMoreBefore: page.hasMoreBefore,
        loadingOlder: false,
      );
    } on Object {
      if (mounted) state = state.copyWith(loadingOlder: false);
    }
  }

  /// After a reconnect: everything newer than the last confirmed message
  /// (≤ 10 pages of 100, as on the webapp).
  Future<void> catchUp({bool refreshDetail = false}) async {
    if (refreshDetail) unawaited(this.refreshDetail());
    var after = lastConfirmedSeq(state.messages);
    if (after == 0 && state.messages.isEmpty) return load();
    for (var i = 0; i < 10; i++) {
      final MessagePage page;
      try {
        page = await _repo.messages(id, afterSeq: after, limit: 100);
      } on Object {
        return;
      }
      if (!mounted) return;
      if (page.results.isNotEmpty) {
        state = state.copyWith(
            messages: mergeMessages(state.messages, page.results));
        after = page.results.last.seq;
      }
      if (!page.hasMoreAfter) return;
    }
  }

  // ── socket ──
  void _onEvent(ChannelsSocketEvent e) {
    if (e.conversationId != id) return;
    switch (e.type) {
      case 'message.created' || 'message.updated' || 'message.deleted':
        final m = ChannelsRemoteDataSource.mapMessage(e.data);
        if (m == null) return;
        final typing = {...state.typing}..remove(m.sender?.userId);
        state = state.copyWith(
            messages: mergeMessages(state.messages, [m]), typing: typing);
      case 'reaction.changed':
        _patch('${e.data['message_id']}',
            (m) => m.copyWith(reactions: _withMe(
                ChannelsRemoteDataSource.mapReactions(e.data))));
      case 'attachment.ready':
        final a = ChannelsRemoteDataSource.mapAttachment(e.data);
        if (a == null) return;
        _patch(
            '${e.data['message_id']}',
            (m) => m.copyWith(attachments: [
                  for (final x in m.attachments)
                    x.attachmentId == a.attachmentId ? a : x
                ]));
      case 'typing':
        final user = e.data['user_id'];
        if (user is String && user != me.userId) {
          state = state.copyWith(
              typing: {...state.typing, user: DateTime.now()});
        }
      case 'conversation.removed':
        state = state.copyWith(removed: true);
      case 'conversation.member_removed':
        if (e.data['user_id'] == me.userId) {
          state = state.copyWith(removed: true);
        } else {
          refreshDetail();
        }
      case 'conversation.updated' || 'conversation.member_added':
        refreshDetail();
      case 'read.updated':
        if (e.data['user_id'] == me.userId) refreshDetail();
    }
  }

  /// The socket's reaction list has no `me`; derive it from `user_ids`.
  List<ChatReaction> _withMe(List<ChatReaction> rs) => [
        for (final r in rs)
          ChatReaction(
              emoji: r.emoji,
              count: r.count,
              userIds: r.userIds,
              me: r.me || r.userIds.contains(me.userId))
      ];

  void _patch(String messageId, ChatMessage Function(ChatMessage) f) {
    state = state.copyWith(messages: [
      for (final m in state.messages) m.messageId == messageId ? f(m) : m
    ]);
  }

  // ── reading ──
  /// Called when the newest message is on screen: moves the read marker.
  Future<void> markReadIfNeeded() async {
    final c = state.conversation;
    final seq = lastConfirmedSeq(state.messages);
    if (c == null || seq == 0 || seq <= c.lastReadSeq || _markingRead) return;
    _markingRead = true;
    state = state.copyWith(
        conversation: c.copyWith(
            lastReadSeq: seq, unreadCount: 0, unreadMentions: 0));
    try {
      await _repo.markRead(id, seq);
      onRead?.call(seq);
    } on Object {
      // Not fatal: the next view marks it again.
    } finally {
      _markingRead = false;
    }
  }

  void typing() => _socket?.typing(id);

  // ── sending ──
  /// Optimistic send: the message shows at once as "Sending…", is replaced
  /// by the server's copy (same `client_id`), or turns "Not sent".
  Future<bool> send(SendMessageInput input,
      {List<ChatAttachment> attachments = const [],
      List<RecordChip> chips = const [],
      ChatMessage? replyTo}) async {
    final optimistic = ChatMessage(
      messageId: 'local-${input.clientId}',
      conversationId: id,
      seq: ChatMessage.pendingSeq,
      sender: me,
      body: input.body,
      replyTo: replyTo == null
          ? null
          : ReplyPreview(
              messageId: replyTo.messageId,
              seq: replyTo.seq,
              sender: replyTo.sender,
              body: replyTo.body),
      attachments: attachments,
      links: chips,
      mentionedUserIds: input.mentionedUserIds,
      clientId: input.clientId,
      createdAt: DateTime.now(),
      pending: true,
    );
    state = state.copyWith(messages: [
      for (final m in state.messages)
        if (m.clientId != input.clientId || m.isConfirmed) m,
      optimistic,
    ]);
    try {
      final sent = await _repo.send(id, input);
      _failedInputs.remove(input.clientId);
      if (!mounted) return true;
      state = state.copyWith(messages: mergeMessages(state.messages, [sent]));
      unawaited(markReadIfNeeded());
      return true;
    } on Object {
      _failedInputs[input.clientId] = input;
      if (!mounted) return false;
      _patchLocal(input.clientId,
          (m) => m.copyWith(pending: false, failed: true));
      return false;
    }
  }

  void _patchLocal(String clientId, ChatMessage Function(ChatMessage) f) {
    state = state.copyWith(messages: [
      for (final m in state.messages)
        !m.isConfirmed && m.clientId == clientId ? f(m) : m
    ]);
  }

  Future<void> retry(String clientId) async {
    final input = _failedInputs[clientId];
    final local = state.messages
        .where((m) => !m.isConfirmed && m.clientId == clientId)
        .firstOrNull;
    if (input == null || local == null) return;
    await send(input,
        attachments: local.attachments,
        chips: local.links,
        replyTo: null);
  }

  void discard(String clientId) {
    _failedInputs.remove(clientId);
    state = state.copyWith(messages: [
      for (final m in state.messages)
        if (m.isConfirmed || m.clientId != clientId) m
    ]);
  }

  Future<void> edit(ChatMessage m,
      {required String body, List<String>? mentionedUserIds}) async {
    final updated = await _repo.edit(m.messageId,
        body: body, mentionedUserIds: mentionedUserIds);
    if (mounted) {
      state = state.copyWith(messages: mergeMessages(state.messages, [updated]));
    }
  }

  Future<void> delete(ChatMessage m) async {
    final placeholder = await _repo.delete(m.messageId);
    if (mounted) {
      state = state.copyWith(
          messages: mergeMessages(state.messages, [placeholder]));
    }
  }

  /// Adds my [emoji], or takes it back when I already reacted with it.
  Future<void> toggleReaction(ChatMessage m, String emoji) async {
    final mine = m.reactions.any((r) => r.emoji == emoji && r.me);
    try {
      final rs = mine
          ? await _repo.unreact(m.messageId, emoji)
          : await _repo.react(m.messageId, emoji);
      if (mounted) _patch(m.messageId, (x) => x.copyWith(reactions: _withMe(rs)));
    } on Object {
      // The pill simply stays as it was.
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}

// ── side data ────────────────────────────────────────────────────────────────

final channelsDirectoryProvider =
    FutureProvider.autoDispose.family<List<ChatUser>, String>(
        (ref, query) => ref.watch(channelsRepositoryProvider).directory(
            query: query));

final linkTypesProvider = FutureProvider.autoDispose
    .family<LinkTypes, String>((ref, conversationId) =>
        ref.watch(channelsRepositoryProvider).linkTypes(conversationId));

final linkedRecordsProvider = FutureProvider.autoDispose
    .family<List<RecordChip>, String>((ref, conversationId) =>
        ref.watch(channelsRepositoryProvider).linkedRecords(conversationId));

/// Key: `(conversationId, recordType, query)`.
final linkSearchProvider = FutureProvider.autoDispose
    .family<List<RecordChip>, (String, String, String)>((ref, key) {
  final (conversationId, recordType, query) = key;
  return ref
      .watch(channelsRepositoryProvider)
      .linkSearch(conversationId, recordType: recordType, query: query);
});
