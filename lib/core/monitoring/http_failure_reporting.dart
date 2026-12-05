import 'package:dio/dio.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../network/app_error.dart';

/// One failed HTTP call as Sentry should group it: the endpoint, not the
/// screen or the call stack it happened under.
class HttpFailure {
  const HttpFailure({
    required this.method,
    required this.pathTemplate,
    required this.statusCode,
  });

  /// Upper-cased HTTP verb (`GET`, `POST`, …).
  final String method;

  /// The request path with record ids collapsed — see [httpPathTemplate].
  final String pathTemplate;

  final int statusCode;

  /// 502 / 503 / 504: the proxy in front of the API answering for it (a
  /// deploy, a restart, an upstream timeout). Transient and outside the app's
  /// control, so it is recorded as a warning rather than an error.
  bool get isGateway =>
      statusCode == 502 || statusCode == 503 || statusCode == 504;

  /// `GET /api/v1/crm/leads/{id}/ 500` — the same endpoint failing the same
  /// way is one issue however many screens or call sites ran into it.
  List<String> get fingerprint =>
      ['http-failure', method, pathTemplate, '$statusCode'];

  String get endpoint => '$method $pathTemplate';
}

final RegExp _uuid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
final RegExp _number = RegExp(r'^\d+$');
final RegExp _longHex = RegExp(r'^[0-9a-fA-F]{16,}$');
// Opaque tokens (share links, reset tokens, base64-ish ids): long, and mixing
// letters with digits — plain words like `employee-performance` never do both.
final RegExp _token = RegExp(r'^(?=.*\d)(?=.*[A-Za-z])[A-Za-z0-9_\-=.]{20,}$');

/// `https://host/api/v1/crm/leads/42/notes/?page=2` →
/// `/api/v1/crm/leads/{id}/notes/`.
///
/// Drops scheme, host, query and fragment (the query can carry search text,
/// i.e. customer data) and replaces every path segment that is a record
/// identifier, so `/leads/41/` and `/leads/42/` group together.
String httpPathTemplate(String urlOrPath) {
  var path = urlOrPath.trim();
  final parsed = Uri.tryParse(path);
  if (parsed != null) path = parsed.path;
  final cut = path.indexOf(RegExp(r'[?#]'));
  if (cut >= 0) path = path.substring(0, cut);
  if (path.isEmpty) return '/';
  if (!path.startsWith('/')) path = '/$path';
  return path.split('/').map((segment) {
    if (segment.isEmpty) return segment;
    if (_uuid.hasMatch(segment) ||
        _number.hasMatch(segment) ||
        _longHex.hasMatch(segment) ||
        _token.hasMatch(segment)) {
      return '{id}';
    }
    return segment;
  }).join('/');
}

/// The HTTP failure behind [event], when it is one the Dio integration
/// (`sentry_dio`'s failed-request capture) reported: a [DioException] with a
/// response status. Falls back to the event's request + response context,
/// which `sentry_dio` fills from the same exception.
HttpFailure? httpFailureOf(SentryEvent event) {
  final dio = _dioExceptionOf(event);
  if (dio != null) {
    final status = dio.response?.statusCode;
    if (status == null) return null;
    return HttpFailure(
      method: dio.requestOptions.method.toUpperCase(),
      pathTemplate: httpPathTemplate(dio.requestOptions.uri.path),
      statusCode: status,
    );
  }
  final request = event.request;
  final status = event.contexts.response?.statusCode;
  final url = request?.url;
  if (request == null || status == null || url == null || url.isEmpty) {
    return null;
  }
  return HttpFailure(
    method: (request.method ?? 'GET').toUpperCase(),
    pathTemplate: httpPathTemplate(url),
    statusCode: status,
  );
}

DioException? _dioExceptionOf(SentryEvent event) {
  final direct = event.throwable;
  if (direct is DioException) return direct;
  for (final exception in event.exceptions ?? const <SentryException>[]) {
    final t = exception.throwable;
    if (t is DioException) return t;
  }
  return null;
}

/// Whether [error] is an [AppError] made from a 5xx response.
///
/// `sentry_dio` has already reported that response, with its method and URL,
/// by the time `ApiService` turns it into an [AppError]. A second capture of
/// the AppError (a caller's `AppMonitoring.captureError`, or one escaping a
/// provider unhandled) carries neither and only double-counts the outage —
/// UAT-24 and UAT-25 were the same `POST /crm/devices/` 500.
bool isDuplicateOfHttpCapture(Object? error) {
  if (error is! AppError) return false;
  final status = error.statusCode ?? 0;
  return error.type == AppErrorType.server &&
      status >= 500 &&
      error.cause is DioException;
}

/// Regroups an HTTP-failure event by endpoint and status, and demotes gateway
/// errors to warnings. Events that are not HTTP failures pass through as-is.
///
/// Without this, Sentry grouped each 5xx by the in-app stack it surfaced
/// under, so one backend outage became twenty-odd issues (one per call site
/// and screen), and one issue mixed different endpoints and statuses.
SentryEvent groupHttpFailure(SentryEvent event) {
  final failure = httpFailureOf(event);
  if (failure == null) return event;
  final route = event.transaction;
  return event.copyWith(
    fingerprint: failure.fingerprint,
    level: failure.isGateway ? SentryLevel.warning : event.level,
    // The issue's culprit line: the endpoint, which is what is broken. The
    // screen it was called from is kept as the `route` tag.
    transaction: failure.endpoint,
    tags: {
      ...?event.tags,
      'http.method': failure.method,
      'http.path': failure.pathTemplate,
      'http.status_code': '${failure.statusCode}',
      if (route != null && route.isNotEmpty) 'route': route,
    },
  );
}
