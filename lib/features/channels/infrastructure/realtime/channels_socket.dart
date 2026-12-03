import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// One server frame: `{"type": "message.created", "data": {...}}`.
class ChannelsSocketEvent {
  const ChannelsSocketEvent(this.type, this.data);
  final String type;
  final Map<String, dynamic> data;

  String? get conversationId {
    final id = data['conversation_id'];
    return id is String ? id : null;
  }
}

enum SocketStatus { idle, connecting, connected, waiting, stopped }

typedef SocketConnector = WebSocketChannel Function(Uri uri);

/// The Channels WebSocket (`/ws/team-chat/?token=<access JWT>`): push-only
/// and never the source of truth. It reconnects with backoff and announces
/// every (re)connect on [connected], so the controllers can catch up over REST
/// (`messages/?after_seq=`) — events missed while offline are not replayed.
///
/// Close codes: 4001 (token refused) → fetch a fresh token and retry; 4003
/// (impersonated session) and 4004 (plan feature off) → stop for good.
class ChannelsSocket {
  ChannelsSocket({
    required this.url,
    required this.freshToken,
    SocketConnector? connector,
    this.pingEvery = const Duration(seconds: 30),
    this.typingEvery = const Duration(milliseconds: 2500),
  }) : _connect = connector ?? WebSocketChannel.connect;

  /// `wss://host/ws/team-chat/`.
  final String url;

  /// A usable access token (refreshed when near expiry), or null when signed
  /// out. Called before every connect.
  final Future<String?> Function() freshToken;
  final SocketConnector _connect;
  final Duration pingEvery;
  final Duration typingEvery;

  final status = ValueNotifier<SocketStatus>(SocketStatus.idle);
  final _events = StreamController<ChannelsSocketEvent>.broadcast();
  final _connected = StreamController<void>.broadcast();

  Stream<ChannelsSocketEvent> get events => _events.stream;

  /// Fires after each successful (re)connect.
  Stream<void> get connected => _connected.stream;

  /// The close code that stopped the socket for good (4003 / 4004).
  int? stopCode;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _ping;
  Timer? _retry;
  int _attempt = 0;
  bool _running = false;
  String? _viewing;
  final _lastTyping = <String, DateTime>{};
  final _rand = Random();

  bool get isConnected => status.value == SocketStatus.connected;

  /// Starts (or keeps) the connection. Safe to call repeatedly.
  void start() {
    if (_running) return;
    _running = true;
    stopCode = null;
    _attempt = 0;
    _open();
  }

  /// Closes and stays closed until [start] (app paused, signed out).
  Future<void> stop() async {
    _running = false;
    _retry?.cancel();
    await _teardown();
    status.value = SocketStatus.idle;
  }

  Future<void> dispose() async {
    await stop();
    await _events.close();
    await _connected.close();
    status.dispose();
  }

  /// The conversation on screen; the server skips its push notifications.
  void setViewing(String? conversationId) {
    if (_viewing == conversationId) return;
    _viewing = conversationId;
    _sendPing();
  }

  /// "X is typing…" for the others; throttled per conversation.
  void typing(String conversationId) {
    final now = DateTime.now();
    final last = _lastTyping[conversationId];
    if (last != null && now.difference(last) < typingEvery) return;
    _lastTyping[conversationId] = now;
    _send({'type': 'typing', 'conversation_id': conversationId});
  }

  Future<void> _open() async {
    if (!_running) return;
    status.value = SocketStatus.connecting;
    final String? token;
    try {
      token = await freshToken();
    } on Object {
      _scheduleRetry();
      return;
    }
    if (!_running) return;
    if (token == null || token.isEmpty) {
      _scheduleRetry();
      return;
    }
    final uri = Uri.parse(url).replace(queryParameters: {'token': token});
    try {
      final channel = _connect(uri);
      _channel = channel;
      await channel.ready;
      if (!_running || !identical(_channel, channel)) {
        await channel.sink.close();
        return;
      }
      _sub = channel.stream.listen(_onFrame,
          onDone: () => _onClosed(channel.closeCode),
          onError: (_) => _onClosed(channel.closeCode),
          cancelOnError: true);
      _attempt = 0;
      status.value = SocketStatus.connected;
      _ping?.cancel();
      _ping = Timer.periodic(pingEvery, (_) => _sendPing());
      _sendPing();
      _connected.add(null);
    } on Object {
      await _teardown();
      _scheduleRetry();
    }
  }

  void _onFrame(dynamic raw) {
    if (raw is! String) return;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return;
    }
    if (decoded is! Map) return;
    final type = decoded['type'];
    if (type is! String || type == 'pong') return;
    final data = decoded['data'];
    _events.add(ChannelsSocketEvent(
        type, data is Map ? Map<String, dynamic>.from(data) : const {}));
  }

  Future<void> _onClosed(int? code) async {
    await _teardown();
    if (!_running) return;
    if (code == 4003 || code == 4004) {
      _running = false;
      stopCode = code;
      status.value = SocketStatus.stopped;
      return;
    }
    _scheduleRetry();
  }

  /// 1 s, 2 s, 4 s … capped at 30 s, with jitter so a server restart is not
  /// met by every client at the same instant.
  void _scheduleRetry() {
    if (!_running) return;
    status.value = SocketStatus.waiting;
    final base = min(30, 1 << min(_attempt, 5));
    _attempt++;
    final delay = Duration(milliseconds: base * 1000 + _rand.nextInt(1000));
    _retry?.cancel();
    _retry = Timer(delay, _open);
  }

  /// Reconnect now (network came back, app resumed) instead of waiting.
  void reconnectNow() {
    if (!_running || isConnected) return;
    _retry?.cancel();
    _attempt = 0;
    _open();
  }

  void _sendPing() => _send({'type': 'ping', 'viewing': _viewing});

  void _send(Map<String, dynamic> frame) {
    if (!isConnected) return;
    try {
      _channel?.sink.add(jsonEncode(frame));
    } on Object {
      // A dead socket surfaces through onDone; nothing to do here.
    }
  }

  Future<void> _teardown() async {
    _ping?.cancel();
    _ping = null;
    await _sub?.cancel();
    _sub = null;
    final c = _channel;
    _channel = null;
    if (c != null) {
      try {
        await c.sink.close();
      } on Object {
        // already closed
      }
    }
  }
}
