import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/providers/channels_providers.dart';
import '../infrastructure/realtime/channels_socket.dart';

/// Runs the Channels socket for the app (webapp `TeamChatRealtimeGate`): on
/// while signed in on a plan with `team_chat`, off in the background (FCM
/// covers that), back on — with a REST catch-up — on resume. Renders nothing.
class ChannelsRealtimeGate extends ConsumerStatefulWidget {
  const ChannelsRealtimeGate({super.key});

  @override
  ConsumerState<ChannelsRealtimeGate> createState() =>
      _ChannelsRealtimeGateState();
}

class _ChannelsRealtimeGateState extends ConsumerState<ChannelsRealtimeGate>
    with WidgetsBindingObserver {
  ChannelsSocket? _socket;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.listenManual<ChannelsSocket?>(channelsSocketProvider, (prev, next) {
      // The provider disposes the old socket itself (sign-out, user switch).
      _socket = next;
      if (next != null && _foreground) next.start();
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    final s = _socket;
    if (s == null) return;
    if (fg) {
      s.start(); // its `connected` event makes the controllers catch up
      ref.read(channelsUnreadProvider.notifier).refresh();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      s.stop();
    } else {
      _foreground = true; // `inactive` (a system sheet) keeps the socket
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the badge's poll alive while the app runs.
    ref.watch(channelsUnreadProvider.select((_) => 0));
    return const SizedBox.shrink();
  }
}
