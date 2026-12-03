import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/features/channels/domain/entities/chat.dart';
import 'package:clozrapp/features/channels/infrastructure/data_sources/remote/channels_remote_ds.dart';
import 'package:flutter_test/flutter_test.dart';

dynamic _fixture(String name) =>
    jsonDecode(File('test/fixtures/channels/$name.json').readAsStringSync());

void main() {
  group('inbox', () {
    final body = _fixture('inbox') as Map<String, dynamic>;
    final rows = [
      for (final r in body['results'] as List)
        ChannelsRemoteDataSource.mapConversation(Map<String, dynamic>.from(r as Map))
    ];

    test('skips a row without an id', () {
      expect(rows.whereType<ChatConversation>(), hasLength(2));
      expect(rows.last, isNull);
    });

    test('maps a direct chat with its peer and unread state', () {
      final dm = rows.first!;
      expect(dm.kind, ConversationKind.direct);
      expect(dm.displayName, 'Anjana Menon');
      expect(dm.directPeer!.designation, 'Sales Manager');
      expect(dm.unreadCount, 2);
      expect(dm.unreadMentions, 1);
      expect(dm.amAdmin, isTrue);
      expect(dm.lastMessage!.body, 'see #[0]');
      expect(dm.lastMessage!.seq, 42);
    });

    test('maps a muted group with retention', () {
      final g = rows[1]!;
      expect(g.isGroup, isTrue);
      expect(g.displayName, 'sales-team');
      expect(g.retentionDays, 90);
      expect(g.isMuted(DateTime(2026, 12, 3)), isTrue);
      expect(g.lastMessage, isNull);
    });
  });

  test('conversation detail carries members with roles', () {
    final c = ChannelsRemoteDataSource.mapConversation(
        Map<String, dynamic>.from(_fixture('conversation_detail') as Map))!;
    expect(c.members, hasLength(2));
    expect(c.members.first.isAdmin, isTrue);
    expect(c.members.last.user.isActive, isFalse);
    expect(c.members.last.joinedAt, isNotNull);
  });

  group('messages', () {
    final page = ChannelsRemoteDataSource.mapMessagePage(_fixture('messages'));

    test('sorts ascending by seq and reads the paging flags', () {
      expect(page.results.map((m) => m.seq), [41, 42, 43]);
      expect(page.hasMoreBefore, isTrue);
      expect(page.hasMoreAfter, isFalse);
    });

    test('maps a user message in full', () {
      final m = page.results[1];
      expect(m.sender!.name, 'Asha Rao');
      expect(m.replyTo!.seq, 40);
      expect(m.replyTo!.sender!.name, 'Ravi');
      expect(m.attachments.single.isImage, isTrue);
      expect(m.attachments.single.urlExpiresAt,
          DateTime.fromMillisecondsSinceEpoch(1764670000 * 1000));
      expect(m.links.single.title, 'Website revamp');
      expect(m.links.single.state, ChipState.visible);
      expect(m.mentionedUserIds, ['u-rk']);
      expect(m.reactions.single.me, isTrue);
      expect(m.reactions.single.count, 2);
      expect(m.clientId, 'c-171234');
    });

    test('maps a system message', () {
      final m = page.results.first;
      expect(m.isSystem, isTrue);
      expect(m.sender, isNull);
      expect(m.systemPayload!['event'], 'renamed');
    });

    test('maps a deleted message and a restricted chip', () {
      final m = page.results.last;
      expect(m.isDeleted, isTrue);
      expect(m.deletedByAdmin, isTrue);
      expect(m.links.single.state, ChipState.restricted);
    });
  });

  test('reactions accept the bare reaction endpoint answer', () {
    final r = ChannelsRemoteDataSource.mapReactions({
      'conversation_id': 'c',
      'message_id': 'm',
      'reactions': [
        {'emoji': '🎉', 'count': 1, 'user_ids': ['u']}
      ],
    });
    expect(r.single.emoji, '🎉');
    expect(r.single.me, isFalse);
  });

  test('link types and unread summary', () {
    final t = ChannelsRemoteDataSource.mapLinkTypes({
      'results': [
        {'token': 'leads', 'record_type': 'lead', 'label': 'Lead'}
      ],
      'linking_available': false,
    });
    expect(t.results.single.recordType, 'lead');
    expect(t.linkingAvailable, isFalse);

    final s = ChannelsRemoteDataSource.mapUnreadSummary(
        {'unread_messages': 5, 'unread_mentions': 1, 'unread_conversations': 2});
    expect(s.unreadMessages, 5);
    expect(s.unreadConversations, 2);
  });

  test('send input serialises to the backend shape', () {
    const input = SendMessageInput(
      clientId: 'c-1',
      body: 'see #[0]',
      attachmentIds: ['a'],
      links: [(recordType: 'lead', recordId: 'l')],
      mentionedUserIds: ['u'],
    );
    expect(input.toJson(), {
      'client_id': 'c-1',
      'body': 'see #[0]',
      'reply_to': null,
      'attachment_ids': ['a'],
      'links': [
        {'record_type': 'lead', 'record_id': 'l'}
      ],
      'mentioned_user_ids': ['u'],
    });
  });
}
