import 'package:clozrapp/core/monitoring/http_failure_reporting.dart';
import 'package:clozrapp/core/monitoring/sentry_config.dart';
import 'package:clozrapp/core/network/app_error.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

DioException _dioFailure(String method, String path, int status) {
  final options = RequestOptions(
    baseUrl: 'https://app.clozr.co.in/api/v1',
    path: path,
    method: method,
  );
  return DioException(
    requestOptions: options,
    response: Response<dynamic>(requestOptions: options, statusCode: status),
    type: DioExceptionType.badResponse,
  );
}

/// The event `sentry_dio`'s FailedRequestInterceptor produces: the
/// DioException wrapped in a ThrowableMechanism, under whatever screen the
/// call happened on.
SentryEvent _captured(DioException e, {String? route}) => SentryEvent(
      throwable: ThrowableMechanism(
          Mechanism(type: 'SentryDioClientAdapter'), e),
      transaction: route,
      request: SentryRequest(
        url: e.requestOptions.uri.toString(),
        method: e.requestOptions.method,
        headers: const {
          'Authorization': 'Bearer secret',
          'Accept': 'application/json',
        },
      ),
    );

void main() {
  group('httpPathTemplate', () {
    test('drops host and query, keeps the API path', () {
      expect(
          httpPathTemplate(
              'https://app.clozr.co.in/api/v1/crm/notifications/?page=2&q=acme'),
          '/api/v1/crm/notifications/');
    });

    test('collapses numeric ids, uuids and tokens', () {
      expect(httpPathTemplate('/api/v1/crm/leads/42/notes/'),
          '/api/v1/crm/leads/{id}/notes/');
      expect(
          httpPathTemplate(
              '/api/v1/crm/leads/8efb9143-841a-44c3-a8bf-86846a193d9c/'),
          '/api/v1/crm/leads/{id}/');
      expect(httpPathTemplate('/api/v1/share/a1b2c3d4e5f6a7b8c9d0e1f2/'),
          '/api/v1/share/{id}/');
    });

    test('leaves word segments alone', () {
      expect(
          httpPathTemplate(
              '/api/v1/crm/dashboard-crm/employee-performance/'),
          '/api/v1/crm/dashboard-crm/employee-performance/');
      expect(httpPathTemplate('/api/v1/team-chat/unread-summary/'),
          '/api/v1/team-chat/unread-summary/');
    });
  });

  group('groupHttpFailure', () {
    test('one fingerprint per method + endpoint + status, whatever the screen',
        () {
      final a = groupHttpFailure(_captured(
          _dioFailure('GET', '/crm/leads/41/', 500),
          route: '/dashboard'));
      final b = groupHttpFailure(_captured(
          _dioFailure('get', '/crm/leads/42/', 500),
          route: '/leads/detail'));
      expect(a.fingerprint, ['http-failure', 'GET', '/api/v1/crm/leads/{id}/', '500']);
      expect(b.fingerprint, a.fingerprint);
      expect(a.transaction, 'GET /api/v1/crm/leads/{id}/');
      expect(a.tags?['route'], '/dashboard');
      expect(a.tags?['http.status_code'], '500');
    });

    test('a different status or method is a different issue', () {
      final f500 = groupHttpFailure(
          _captured(_dioFailure('GET', '/team-chat/unread-summary/', 500)));
      final f502 = groupHttpFailure(
          _captured(_dioFailure('GET', '/team-chat/unread-summary/', 502)));
      final post = groupHttpFailure(
          _captured(_dioFailure('POST', '/team-chat/unread-summary/', 500)));
      expect(f500.fingerprint, isNot(f502.fingerprint));
      expect(f500.fingerprint, isNot(post.fingerprint));
    });

    test('500 stays an error; 502/503/504 become warnings', () {
      final server = groupHttpFailure(
          _captured(_dioFailure('GET', '/crm/notifications/', 500)));
      expect(server.level, isNot(SentryLevel.warning));
      for (final status in [502, 503, 504]) {
        final gateway = groupHttpFailure(
            _captured(_dioFailure('GET', '/crm/notifications/', status)));
        expect(gateway.level, SentryLevel.warning, reason: '$status');
      }
    });

    test('falls back to the request + response context', () {
      final event = SentryEvent(
        request: SentryRequest(
            url: 'https://app.clozr.co.in/api/v1/sla/clocks/', method: 'GET'),
        contexts: Contexts(response: SentryResponse(statusCode: 502)),
      );
      final grouped = groupHttpFailure(event);
      expect(grouped.fingerprint, ['http-failure', 'GET', '/api/v1/sla/clocks/', '502']);
      expect(grouped.level, SentryLevel.warning);
    });

    test('leaves non-HTTP events untouched', () {
      final event = SentryEvent(throwable: StateError('boom'));
      final out = groupHttpFailure(event);
      expect(out.fingerprint, isNull);
      expect(out.level, event.level);
    });
  });

  group('SentryConfig.beforeSend', () {
    test('groups a Dio 5xx and strips credentials', () {
      final out = SentryConfig.beforeSend(
          _captured(_dioFailure('POST', '/auth/login/', 504), route: '/login'),
          Hint());
      expect(out, isNotNull);
      expect(out!.fingerprint, ['http-failure', 'POST', '/api/v1/auth/login/', '504']);
      expect(out.level, SentryLevel.warning);
      expect(out.request?.headers.keys, isNot(contains('Authorization')));
      expect(out.request?.headers['Accept'], 'application/json');
    });

    test('drops the AppError re-capture of a response Dio already reported',
        () {
      final dio = _dioFailure('POST', '/crm/devices/', 500);
      final appError = AppError.fromDio(dio);
      expect(appError.type, AppErrorType.server);
      expect(SentryConfig.beforeSend(SentryEvent(throwable: appError), Hint()),
          isNull);
      expect(isDuplicateOfHttpCapture(appError), isTrue);
    });

    test('keeps a server AppError that did not come from a response', () {
      const appError =
          AppError(type: AppErrorType.server, message: 'x', statusCode: 500);
      expect(isDuplicateOfHttpCapture(appError), isFalse);
      expect(SentryConfig.beforeSend(SentryEvent(throwable: appError), Hint()),
          isNotNull);
    });

    test('still drops expected failures', () {
      const offline = AppError(type: AppErrorType.network, message: 'offline');
      expect(SentryConfig.beforeSend(SentryEvent(throwable: offline), Hint()),
          isNull);
    });
  });
}
