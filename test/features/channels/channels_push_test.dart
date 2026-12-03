import 'package:clozrapp/app/router/routes.dart';
import 'package:clozrapp/core/config/api_config.dart';
import 'package:clozrapp/features/channels/application/channels_push.dart';
import 'package:clozrapp/features/shell/domain/nav_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const data = {
    'notification_id': 'tchat-c1',
    'type': 'team_chat',
    'conversation_id': 'c1',
    'message_id': 'm1',
  };

  test('recognises a chat push and routes it to the conversation', () {
    expect(isTeamChatPush(data), isTrue);
    expect(isTeamChatPush({'type': 'TaskAssigned'}), isFalse);
    expect(isTeamChatPush({'type': 'team_chat'}), isFalse);
    expect(channelRouteFor('c1'), '${Routes.channelChat}?id=c1');
  });

  test('the banner row is synthetic and targets the conversation', () {
    final n = teamChatBannerFromPush(data,
        title: 'Anjana Menon in sales-team', body: 'Kalyan Silks has signed');
    expect(n.id, startsWith('push-tchat-c1-m1'));
    expect(n.targetKind, teamChatTargetKind);
    expect(n.targetId, 'c1');
    expect(n.title, 'Anjana Menon in sales-team');
    expect(teamChatBannerFromPush(data).title, 'New message');
  });

  test('Channels sits in the drawer behind the team_chat plan feature', () {
    final e = navCatalog.firstWhere((e) => e.key == channelsNavKey);
    expect(e.path, Routes.channels);
    expect(e.planFeature, 'team_chat');
    expect(e.modules, isEmpty);
    expect(e.landing, isFalse);
  });

  test('the socket URL follows the API origin', () {
    final url = Uri.parse(ApiConfig.teamChatWsUrl);
    expect(url.scheme, anyOf('wss', 'ws'));
    expect(url.path, '/ws/team-chat/');
  });
}
