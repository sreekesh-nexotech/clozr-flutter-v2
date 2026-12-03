import 'package:flutter/foundation.dart' show kReleaseMode;

/// Compile-time API configuration.
///
/// The base URL is injected with `--dart-define` so no environment secrets
/// live in source control:
///
/// ```sh
/// flutter run --dart-define=API_BASE_URL=https://api.example.com
/// ```
///
/// When [baseUrl] is empty the app runs in **mock mode**: every repository
/// serves the bundled seed data exactly as the presentation build did, so
/// designers/QA can keep using the app without a backend.
class ApiConfig {
  ApiConfig._();

  /// Backend origin, e.g. `https://crm.example.com`. No trailing slash.
  ///
  /// Defaults to the production backend; `--dart-define=API_BASE_URL=…`
  /// still overrides it per build (pass the dev URL below for dev builds,
  /// or an empty value / `--dart-define=USE_MOCK_DATA=true` to get
  /// mock mode back).
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://app.clozr.co.in',
  );

  // Dev backend:
  // 'https://dev.clozr.tech'

  /// All REST routes mount under this prefix on the backend.
  static const String apiPrefix = '/api/v1';

  /// Force mock data even when a base URL is configured (demo/QA builds).
  static const bool forceMocks = bool.fromEnvironment('USE_MOCK_DATA');

  /// Whether the remote data sources should be wired in.
  ///
  /// A **release** build always talks to the API: the bundled seed data is a
  /// development / demo aid and must never reach a production user, whatever
  /// `--dart-define` flags the build was made with. (An empty base URL in a
  /// release build then fails loudly as a network error, not as demo data.)
  static bool get apiEnabled =>
      kReleaseMode || (baseUrl.isNotEmpty && !forceMocks);

  /// True when the configured base URL uses TLS, or points at a local dev host
  /// (loopback / Android emulator) where cleartext is acceptable in debug.
  static bool get isBaseUrlSecure {
    final uri = Uri.tryParse(baseUrl);
    if (uri == null) return false;
    if (uri.scheme == 'https') return true;
    const localHosts = {'localhost', '127.0.0.1', '10.0.2.2', '::1'};
    return uri.scheme == 'http' && localHosts.contains(uri.host);
  }

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const Duration sendTimeout = Duration(seconds: 30);

  /// Server page size ceiling is 200; the mobile lists load in pages of 50.
  static const int defaultPageSize = 50;

  /// Origin of the Channels (team chat) WebSocket server, e.g.
  /// `wss://chat.example.com`. Empty = the API origin with `https`→`wss`.
  static const String teamChatWsBaseUrl =
      String.fromEnvironment('TEAM_CHAT_WS_URL');

  /// `wss://<host>/ws/team-chat/` — the token goes in the query string.
  static String get teamChatWsUrl {
    final origin = teamChatWsBaseUrl.isNotEmpty ? teamChatWsBaseUrl : baseUrl;
    final uri = Uri.parse(origin);
    final scheme = switch (uri.scheme) {
      'https' || 'wss' => 'wss',
      _ => 'ws',
    };
    return uri.replace(scheme: scheme, path: '/ws/team-chat/').toString();
  }
}
