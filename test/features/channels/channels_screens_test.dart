import 'package:clozrapp/features/channels/application/providers/channels_providers.dart';
import 'package:clozrapp/features/channels/domain/entities/chat.dart';
import 'package:clozrapp/features/channels/infrastructure/data_sources/local/channels_mock_repository.dart';
import 'package:clozrapp/features/channels/presentation/components/message_item.dart';
import 'package:clozrapp/features/channels/presentation/screens/channels_screen.dart';
import 'package:clozrapp/features/channels/presentation/screens/conversation_details_screen.dart';
import 'package:clozrapp/features/channels/presentation/screens/conversation_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ChannelsMockRepository> _pump(WidgetTester tester, Widget screen,
    {ChannelsMockRepository? repo, bool enabled = true}) async {
  final r = repo ?? ChannelsMockRepository();
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      channelsRepositoryProvider.overrideWithValue(r),
      channelsMyIdProvider.overrideWithValue(ChannelsMockRepository.me.userId),
      channelsMeProvider.overrideWithValue(ChannelsMockRepository.me),
      channelsEnabledProvider.overrideWithValue(enabled),
      channelsSocketProvider.overrideWithValue(null),
      channelsUnreadProvider
          .overrideWith((ref) => UnreadController(r, null, enabled: false)),
    ],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(home: Scaffold(body: screen)),
    ),
  ));
  await tester.pumpAndSettle();
  return r;
}

void main() {
  testWidgets('list shows both sections with unread pills', (tester) async {
    await _pump(tester, const ChannelsScreen());
    expect(find.text('Find a channel or person'), findsOneWidget);
    expect(find.text('CHANNELS'), findsOneWidget);
    expect(find.text('DIRECT MESSAGES'), findsOneWidget);
    expect(find.text('sales-team'), findsOneWidget);
    expect(find.text('project-updates'), findsOneWidget);
    expect(find.text('Rahul Krishnan'), findsOneWidget);
    // Unread: project-updates (1) and Rahul (2).
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('search filters both sections on the device', (tester) async {
    await _pump(tester, const ChannelsScreen());
    await tester.enterText(find.byType(TextField), 'anj');
    await tester.pumpAndSettle();
    expect(find.text('sales-team'), findsNothing);
    expect(find.text('Anjana Menon'), findsOneWidget);
    expect(find.text('No channels match.'), findsOneWidget);
  });

  testWidgets('without the plan feature the list explains itself',
      (tester) async {
    await _pump(tester, const ChannelsScreen(), enabled: false);
    expect(find.text('Channels are not available'), findsOneWidget);
  });

  testWidgets('conversation shows the day, runs, the record card and sends',
      (tester) async {
    await _pump(tester, const ConversationScreen(conversationId: 'c-sales'));
    expect(find.text('sales-team'), findsOneWidget);
    expect(find.text('Pipeline, follow-ups and quote approvals'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.byType(MessageItem), findsNWidgets(3));
    // Anjana's two messages are 29 minutes apart → two name rows.
    expect(find.text('Anjana Menon'), findsNWidgets(2));
    // The linked lead renders inline as a chip.
    expect(find.textContaining('Ramesh Pillai · Kalyan Silks'), findsOneWidget);
    expect(find.text('👍 1'), findsOneWidget);
    expect(find.text('Message #sales-team'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'On it');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('On it'), findsOneWidget);
    expect(find.byType(MessageItem), findsNWidgets(4));
  });

  testWidgets('typing @ suggests members and sends the mention',
      (tester) async {
    final repo =
        await _pump(tester, const ConversationScreen(conversationId: 'c-sales'));
    await tester.enterText(find.byType(TextField), 'hi @Sne');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Sneha Thomas  Sales Executive'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final page = await repo.messages('c-sales');
    final sent = page.results.last;
    expect(sent.body, 'hi @Sneha Thomas');
    expect(sent.mentionedUserIds, ['u-st']);
  });

  testWidgets('typing # picks a type, then a record, sent as #[0]',
      (tester) async {
    final repo =
        await _pump(tester, const ConversationScreen(conversationId: 'c-dm-am'));
    await tester.enterText(find.byType(TextField), 'see #');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Lead  #leads'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Trends Boutique  Lead'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    final sent = (await repo.messages('c-dm-am')).results.last;
    expect(sent.body, 'see #[0]');
    expect(sent.links.single.recordId, 'lead-2');
  });

  testWidgets('details lists members with roles and linked records',
      (tester) async {
    await _pump(
        tester, const ConversationDetailsScreen(conversationId: 'c-sales'));
    expect(find.text('ABOUT'), findsOneWidget);
    expect(find.text('MEMBERS · 5 MEMBERS'), findsOneWidget);
    expect(find.text('You'), findsOneWidget);
    expect(find.text('Member'), findsNWidgets(4));
    expect(find.text('Ramesh Pillai · Kalyan Silks'), findsOneWidget);
    expect(find.text('Leave channel'), findsOneWidget);
    expect(find.text('Add people'), findsOneWidget);
  });

  testWidgets('a DM with a deactivated person is read-only', (tester) async {
    final repo = ChannelsMockRepository();
    final dm = await repo.openDirect('u-fa');
    // Swap the peer for a deactivated one.
    final inactive = _ReadOnlyRepo(dm.conversationId);
    await _pump(tester, ConversationScreen(conversationId: dm.conversationId),
        repo: inactive);
    expect(find.textContaining('This conversation is read-only'), findsOneWidget);
  });
}

class _ReadOnlyRepo extends ChannelsMockRepository {
  _ReadOnlyRepo(this.id);
  final String id;

  @override
  Future<ChatConversation> conversation(String cid) async {
    final c = await super.conversation('c-dm-fa');
    return ChatConversation(
      conversationId: cid,
      kind: ConversationKind.direct,
      directPeer: const ChatUser(
          userId: 'u-fa', name: 'Fariz Ahmed', isActive: false),
      members: c.members,
    );
  }

  @override
  Future<MessagePage> messages(String conversationId,
          {int? beforeSeq, int? afterSeq, int limit = 50}) =>
      super.messages('c-dm-fa',
          beforeSeq: beforeSeq, afterSeq: afterSeq, limit: limit);
}
