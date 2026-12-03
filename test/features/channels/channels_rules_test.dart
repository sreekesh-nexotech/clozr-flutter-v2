import 'package:clozrapp/features/channels/application/channels_rules.dart';
import 'package:clozrapp/features/channels/domain/entities/chat.dart';
import 'package:flutter_test/flutter_test.dart';

const _asha = ChatUser(userId: 'u-a', name: 'Asha Rao');
const _ravi = ChatUser(userId: 'u-r', name: 'Ravi');

ChatMessage _m(int seq, ChatUser sender, DateTime at,
        {MessageKind kind = MessageKind.user, ReplyPreview? reply}) =>
    ChatMessage(
        messageId: 'm$seq',
        conversationId: 'c',
        seq: seq,
        sender: sender,
        kind: kind,
        createdAt: at,
        replyTo: reply);

void main() {
  final t0 = DateTime(2026, 12, 3, 9, 0);

  group('dayLabel', () {
    final now = DateTime(2026, 12, 3, 15);
    test('today / yesterday / weekday / date', () {
      expect(dayLabel(DateTime(2026, 12, 3, 1), now: now), 'Today');
      expect(dayLabel(DateTime(2026, 12, 2, 23), now: now), 'Yesterday');
      expect(dayLabel(DateTime(2026, 11, 30), now: now), 'Monday');
      expect(dayLabel(DateTime(2026, 11, 3), now: now), '3 Nov');
      expect(dayLabel(DateTime(2025, 11, 3), now: now), '3 Nov 2025');
    });
  });

  group('runs', () {
    test('same sender within 5 minutes continues the run', () {
      final a = _m(1, _asha, t0);
      expect(continuesRun(a, _m(2, _asha, t0.add(const Duration(minutes: 4)))),
          isTrue);
    });
    test('a gap, another sender, a reply or a system line breaks it', () {
      final a = _m(1, _asha, t0);
      expect(continuesRun(a, _m(2, _asha, t0.add(const Duration(minutes: 6)))),
          isFalse);
      expect(continuesRun(a, _m(2, _ravi, t0)), isFalse);
      expect(
          continuesRun(
              a,
              _m(2, _asha, t0,
                  reply: const ReplyPreview(messageId: 'm1', seq: 1))),
          isFalse);
      expect(continuesRun(a, _m(2, _asha, t0, kind: MessageKind.system)),
          isFalse);
      expect(continuesRun(null, a), isFalse);
    });
    test('a day divider goes above the first message of a day', () {
      final a = _m(1, _asha, t0);
      expect(startsDay(null, a), isTrue);
      expect(startsDay(a, _m(2, _asha, t0.add(const Duration(hours: 1)))),
          isFalse);
      expect(startsDay(a, _m(2, _asha, t0.add(const Duration(days: 1)))),
          isTrue);
    });
  });

  group('mergeMessages', () {
    test('the server copy replaces the optimistic one by client id', () {
      final local = ChatMessage(
          messageId: 'local-x',
          conversationId: 'c',
          seq: ChatMessage.pendingSeq,
          clientId: 'x',
          pending: true);
      final server =
          const ChatMessage(messageId: 'm9', conversationId: 'c', seq: 9, clientId: 'x');
      final merged = mergeMessages([_m(8, _asha, t0), local], [server]);
      expect(merged.map((m) => m.messageId), ['m8', 'm9']);
      expect(lastConfirmedSeq(merged), 9);
    });
    test('an update replaces in place and order stays by seq', () {
      final merged = mergeMessages(
          [_m(2, _asha, t0), _m(1, _asha, t0)],
          [_m(1, _asha, t0).copyWith(body: 'edited')]);
      expect(merged.map((m) => m.seq), [1, 2]);
      expect(merged.first.body, 'edited');
    });
  });

  group('composer', () {
    const mentions = [MentionEntry(userId: 'u-a', label: 'Asha Rao')];
    const project = LinkEntry(
        recordType: 'project',
        recordId: 'p1',
        token: 'projects',
        title: 'Website revamp');
    const lead =
        LinkEntry(recordType: 'lead', recordId: 'l1', token: 'leads', title: 'Kalyan');

    test('toWire: mentions listed, records become #[N], repeats share N', () {
      final w = toWire(
          '@Asha Rao check #projects:Website revamp and #leads:Kalyan, '
          'again #projects:Website revamp',
          mentions,
          [project, lead]);
      expect(w.body, '@Asha Rao check #[0] and #[1], again #[0]');
      expect(w.mentionedUserIds, ['u-a']);
      expect(w.links.map((l) => l.recordId), ['p1', 'l1']);
    });

    test('toWire: a deleted token is not sent; emails are not mentions', () {
      final w = toWire('mail asha@Asha Rao.com', mentions, [project]);
      expect(w.mentionedUserIds, isEmpty);
      expect(w.links, isEmpty);
    });

    test('toWire with fixed order keeps the original indices', () {
      final w = toWire('see #leads:Kalyan', const [], [project, lead],
          fixedLinkOrder: true);
      expect(w.body, 'see #[1]');
      expect(w.links, hasLength(2));
    });

    test('fromWire rebuilds the draft for editing', () {
      const m = ChatMessage(
        messageId: 'm',
        conversationId: 'c',
        seq: 1,
        body: '@Asha Rao see #[0]',
        mentionedUserIds: ['u-a'],
        links: [
          RecordChip(
              recordType: 'project',
              recordId: 'p1',
              token: 'projects',
              title: 'Website revamp')
        ],
      );
      final d = fromWire(m, names: {'u-a': 'Asha Rao'});
      expect(d.draft, '@Asha Rao see #projects:Website revamp');
      expect(d.mentions.single.userId, 'u-a');
      final back = toWire(d.draft, d.mentions, d.links, fixedLinkOrder: true);
      expect(back.body, m.body);
    });

    test('activeTriggerAt', () {
      expect(activeTriggerAt('hi @as', 6), isA<MentionTrigger>());
      expect((activeTriggerAt('hi @as', 6) as MentionTrigger).query, 'as');
      expect(activeTriggerAt('a@b', 3), isNull);
      final t = activeTriggerAt('see #proj', 9) as LinkTrigger;
      expect(t.token, isNull);
      expect(t.query, 'proj');
      final s = activeTriggerAt('see #projects:web', 17) as LinkTrigger;
      expect(s.token, 'projects');
      expect(s.query, 'web');
      expect(activeTriggerAt('issue#4', 7), isNull);
      expect(activeTriggerAt('@a\nb', 4), isNull);
    });

    test('replaceRange adds one space and moves the caret after it', () {
      final r = replaceRange('hi @as', 3, 6, '@Asha Rao');
      expect(r.text, 'hi @Asha Rao ');
      expect(r.caret, 13);
    });
  });

  test('parseBody splits text, known mentions and chips', () {
    final segs = parseBody('@Asha Rao see #[0] and #[5] or a@b.com',
        mentionNames: {'u-a': 'Asha Rao'}, linkCount: 1);
    expect(segs[0], isA<MentionSegment>());
    expect(segs[1], isA<TextSegment>());
    expect(segs[2], isA<ChipSegment>());
    // #[5] has no link → stays text.
    expect((segs[3] as TextSegment).text, ' and #[5] or a@b.com');
  });

  group('system events', () {
    ChatMessage sys(Map<String, dynamic> p) => ChatMessage(
        messageId: 's', conversationId: 'c', seq: 1,
        kind: MessageKind.system, systemPayload: p);
    const names = {'u-a': 'Asha', 'u-r': 'Ravi', 'u-m': 'Meera'};
    test('reads like a sentence', () {
      expect(
          describeSystemEvent(
              sys({'event': 'members_added', 'actor_id': 'u-a', 'user_ids': ['u-r', 'u-m']}),
              myId: 'me', names: names),
          'Asha added Ravi and Meera');
      expect(
          describeSystemEvent(sys({'event': 'renamed', 'actor_id': 'me', 'title': 'x'}),
              myId: 'me', names: names),
          'You renamed the channel to x');
      expect(
          describeSystemEvent(
              sys({'event': 'retention_changed', 'actor_id': 'u-a', 'retention_days': 30}),
              myId: 'me', names: names),
          'Asha set messages to delete after 30 days');
    });
  });

  group('permissions', () {
    const group = ChatConversation(
        conversationId: 'c', kind: ConversationKind.group, myRole: MemberRole.admin);
    const dmInactive = ChatConversation(
        conversationId: 'd',
        kind: ConversationKind.direct,
        directPeer: ChatUser(userId: 'x', name: 'X', isActive: false));
    test('edit own only; delete own or as group admin', () {
      final theirs = _m(1, _asha, t0);
      final mine = _m(2, const ChatUser(userId: 'me', name: 'Me'), t0);
      expect(canEditMessage(mine, 'me'), isTrue);
      expect(canEditMessage(theirs, 'me'), isFalse);
      expect(canDeleteMessage(theirs, group, 'me'), isTrue);
      expect(
          canDeleteMessage(theirs,
              group.copyWith(myRole: MemberRole.member), 'me'),
          isFalse);
    });
    test('a DM with a deactivated person is read-only', () {
      expect(isReadOnly(dmInactive), isTrue);
      expect(isReadOnly(group), isFalse);
    });
    test('members: you, admins, then by name', () {
      final sorted = sortMembers(const [
        ChatMember(user: ChatUser(userId: 'b', name: 'Zed'), role: MemberRole.member),
        ChatMember(user: ChatUser(userId: 'c', name: 'Amy'), role: MemberRole.member),
        ChatMember(user: ChatUser(userId: 'd', name: 'Bob'), role: MemberRole.admin),
        ChatMember(user: ChatUser(userId: 'me', name: 'Me'), role: MemberRole.member),
      ], 'me');
      expect(sorted.map((m) => m.user.name), ['Me', 'Bob', 'Amy', 'Zed']);
    });
  });

  test('inbox split and badge', () {
    final s = splitInbox([
      ChatConversation(
          conversationId: '1',
          kind: ConversationKind.group,
          title: 'sales',
          createdAt: DateTime(2026, 2)),
      ChatConversation(
          conversationId: '2',
          kind: ConversationKind.group,
          title: 'general',
          createdAt: DateTime(2026, 1)),
      const ChatConversation(
          conversationId: '3', kind: ConversationKind.direct, directPeer: _ravi),
    ], query: '');
    expect(s.channels.map((c) => c.title), ['general', 'sales']);
    expect(s.directs.single.displayName, 'Ravi');
    expect(splitInbox(s.channels, query: 'SAL').channels.single.title, 'sales');
    expect(unreadBadge(5), '5');
    expect(unreadBadge(120), '99+');
    expect(initialsOf('Anjana Menon'), 'AM');
    expect(initialsOf('sales'), 'S');
  });

  test('record routes and labels', () {
    const c = RecordChip(
        recordType: 'lead', recordId: 'l1', typeLabel: 'Lead', status: 'Won',
        title: 'Ramesh Pillai · Kalyan Silks');
    expect(recordRoute(c), '/leads/detail?id=l1');
    expect(chipSubtitle(c), 'Lead · Won');
    expect(
        recordRoute(const RecordChip(
            recordType: 'lead', recordId: 'x', state: ChipState.restricted)),
        isNull);
    expect(
        chipTitle(const RecordChip(
            recordType: 'lead', recordId: 'x', state: ChipState.gone)),
        'Record no longer available');
  });

  test('client ids are unique and short', () {
    final a = newClientId(), b = newClientId();
    expect(a, isNot(b));
    expect(a.length, lessThanOrEqualTo(64));
  });
}
