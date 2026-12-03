import 'dart:async';
import 'dart:convert';

import 'package:clozrapp/features/channels/application/providers/channels_providers.dart';
import 'package:clozrapp/features/channels/domain/entities/chat.dart';
import 'package:clozrapp/features/channels/infrastructure/data_sources/local/channels_mock_repository.dart';
import 'package:clozrapp/features/channels/infrastructure/realtime/channels_socket.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A mock repository whose sends can be made to fail.
class _FlakyRepo extends ChannelsMockRepository {
  bool failSends = false;
  int sendCalls = 0;
  final afterCalls = <int?>[];

  @override
  Future<ChatMessage> send(String conversationId, SendMessageInput input) {
    sendCalls++;
    if (failSends) return Future.error(Exception('offline'));
    return super.send(conversationId, input);
  }

  @override
  Future<MessagePage> messages(String conversationId,
      {int? beforeSeq, int? afterSeq, int limit = 50}) {
    afterCalls.add(afterSeq);
    return super.messages(conversationId,
        beforeSeq: beforeSeq, afterSeq: afterSeq, limit: limit);
  }
}

/// An in-memory WebSocketChannel: the test pushes server frames and reads
/// what the client sent.
class _FakeWs extends StreamChannelMixin<dynamic> implements WebSocketChannel {
  final server = StreamController<dynamic>();
  final sent = <Map<String, dynamic>>[];
  late final _sink = _Sink(this);

  @override
  Stream<dynamic> get stream => server.stream;
  @override
  WebSocketSink get sink => _sink;
  @override
  Future<void> get ready => Future.value();
  @override
  int? closeCode;
  @override
  String? get closeReason => null;
  @override
  String? get protocol => null;

  void push(String type, Map<String, dynamic> data) =>
      server.add(jsonEncode({'type': type, 'data': data}));
}

class _Sink implements WebSocketSink {
  _Sink(this.ws);
  final _FakeWs ws;
  @override
  void add(dynamic data) =>
      ws.sent.add(Map<String, dynamic>.from(jsonDecode(data as String) as Map));
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<dynamic> stream) async {}
  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}
  @override
  Future<void> get done => Future.value();
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  const me = ChannelsMockRepository.me;

  test('optimistic send is replaced by the server copy', () async {
    final repo = _FlakyRepo();
    final c = ConversationController('c-sales', repo, null, me: me);
    await _settle();
    final before = c.state.messages.length;

    final done = c.send(const SendMessageInput(clientId: 'k1', body: 'hello'));
    expect(c.state.messages.last.pending, isTrue);
    expect(c.state.messages.last.body, 'hello');
    await done;

    expect(c.state.messages, hasLength(before + 1));
    expect(c.state.messages.last.isConfirmed, isTrue);
    expect(c.state.messages.last.clientId, 'k1');
    c.dispose();
  });

  test('a failed send can be retried with the same client id, or discarded',
      () async {
    final repo = _FlakyRepo()..failSends = true;
    final c = ConversationController('c-sales', repo, null, me: me);
    await _settle();
    final before = c.state.messages.length;

    expect(await c.send(const SendMessageInput(clientId: 'k2', body: 'x')),
        isFalse);
    expect(c.state.messages.last.failed, isTrue);

    repo.failSends = false;
    await c.retry('k2');
    expect(c.state.messages, hasLength(before + 1));
    expect(c.state.messages.last.isConfirmed, isTrue);

    repo.failSends = true;
    await c.send(const SendMessageInput(clientId: 'k3', body: 'y'));
    c.discard('k3');
    expect(c.state.messages.where((m) => m.clientId == 'k3'), isEmpty);
    c.dispose();
  });

  test('marking read moves the marker and reports it', () async {
    final repo = _FlakyRepo();
    int? reported;
    final c = ConversationController('c-dm-rk', repo, null,
        me: me, onRead: (s) => reported = s);
    await _settle();
    expect(c.state.conversation!.unreadCount, 2);
    await c.markReadIfNeeded();
    expect(c.state.conversation!.unreadCount, 0);
    expect(reported, c.state.messages.last.seq);
    expect((await repo.conversation('c-dm-rk')).unreadCount, 0);
    c.dispose();
  });

  test('reactions toggle mine', () async {
    final c = ConversationController('c-sales', _FlakyRepo(), null, me: me);
    await _settle();
    final m = c.state.messages.first;
    await c.toggleReaction(m, '🎉');
    expect(c.state.messages.first.reactions.single.me, isTrue);
    await c.toggleReaction(c.state.messages.first, '🎉');
    expect(c.state.messages.first.reactions, isEmpty);
    c.dispose();
  });

  group('socket', () {
    late _FakeWs ws;
    late ChannelsSocket socket;

    setUp(() {
      ws = _FakeWs();
      socket = ChannelsSocket(
        url: 'wss://example.test/ws/team-chat/',
        freshToken: () async => 'tok',
        connector: (uri) {
          expect(uri.queryParameters['token'], 'tok');
          return ws;
        },
      );
    });

    tearDown(() => socket.dispose());

    test('pings with viewing and throttles typing', () async {
      socket.start();
      await _settle();
      expect(socket.isConnected, isTrue);
      expect(ws.sent.first, {'type': 'ping', 'viewing': null});
      socket.setViewing('c1');
      expect(ws.sent.last, {'type': 'ping', 'viewing': 'c1'});
      socket.typing('c1');
      socket.typing('c1');
      expect(ws.sent.where((f) => f['type'] == 'typing'), hasLength(1));
    });

    test('close 4004 stops for good', () async {
      socket.start();
      await _settle();
      ws.closeCode = 4004;
      await ws.server.close();
      await _settle();
      expect(socket.status.value, SocketStatus.stopped);
      expect(socket.stopCode, 4004);
    });

    test('events reach the open conversation; reconnect catches up', () async {
      final repo = _FlakyRepo();
      socket.start();
      await _settle();
      final c = ConversationController('c-sales', repo, socket, me: me);
      await _settle();
      final last = c.state.messages.last.seq;

      ws.push('message.created', {
        'message_id': 'srv-1',
        'conversation_id': 'c-sales',
        'seq': last + 1,
        'kind': 'user',
        'sender': {'user_id': 'u-am', 'name': 'Anjana Menon'},
        'body': 'from the web',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
      ws.push('typing', {'conversation_id': 'c-sales', 'user_id': 'u-rk'});
      ws.push('message.created',
          {'message_id': 'other', 'conversation_id': 'elsewhere', 'seq': 1});
      await _settle();
      expect(c.state.messages.last.body, 'from the web');
      expect(c.state.messages.where((m) => m.messageId == 'other'), isEmpty);
      expect(c.state.typingNames(me.userId), hasLength(1));

      repo.afterCalls.clear();
      // A reconnect announces itself; the controller pages after_seq.
      await ws.server.close();
      await _settle();
      expect(socket.status.value, SocketStatus.waiting);
      ws = _FakeWs();
      socket.reconnectNow();
      await _settle();
      expect(socket.isConnected, isTrue);
      expect(repo.afterCalls, contains(last + 1));
      c.dispose();
    });
  });
}
