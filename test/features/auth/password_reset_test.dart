// Forgot-password / reset-password flow.
//
// Backend contract (nexocrm-django-api accounts/views/password_reset.py):
//   POST /auth/password-reset/          {email}               → generic 200
//   POST /auth/password-reset/confirm/  {uid, token, password} → 200 | 400
// 400 bodies are the real shapes the live backend returns.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:clozrapp/app/router/routes.dart';
import 'package:clozrapp/core/network/api_service.dart';
import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/core/storage/token_storage.dart';
import 'package:clozrapp/features/auth/application/providers/auth_providers.dart';
import 'package:clozrapp/features/auth/domain/password_reset_rules.dart';
import 'package:clozrapp/features/auth/domain/repositories/auth_repository.dart';
import 'package:clozrapp/features/auth/infrastructure/data_sources/remote/auth_remote_ds.dart';
import 'package:clozrapp/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:clozrapp/features/auth/presentation/screens/password_reset_confirm_screen.dart';

class _FakeAuthRepo extends Fake implements AuthRepository {
  final List<String> requested = [];
  final List<Map<String, String>> confirmed = [];
  Object? requestError;
  Object? confirmError;

  @override
  Future<void> requestPasswordReset(String email) async {
    requested.add(email);
    if (requestError != null) throw requestError!;
  }

  @override
  Future<void> confirmPasswordReset({
    required String uid,
    required String token,
    required String password,
  }) async {
    confirmed.add({'uid': uid, 'token': token, 'password': password});
    if (confirmError != null) throw confirmError!;
  }
}

/// Records each request and answers with [status] + [body].
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);
  final int status;
  final Map<String, dynamic> body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    return ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

AppError _validation(String message) =>
    AppError(type: AppErrorType.validation, message: message, statusCode: 400);

Widget _app(_FakeAuthRepo repo, String initial) {
  final router = GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
          path: Routes.login,
          builder: (_, __) => const Scaffold(body: Text('LOGIN SCREEN'))),
      GoRoute(
        path: Routes.forgotPassword,
        builder: (_, s) =>
            ForgotPasswordScreen(initialEmail: s.uri.queryParameters['email']),
      ),
      GoRoute(
        path: Routes.passwordResetConfirm,
        builder: (_, s) => PasswordResetConfirmScreen(
          uid: s.uri.queryParameters['uid'] ?? '',
          token: s.uri.queryParameters['token'] ?? '',
        ),
      ),
    ],
  );
  return ProviderScope(
    overrides: [authRepositoryProvider.overrideWithValue(repo)],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp.router(routerConfig: router),
    ),
  );
}

Future<void> _settle(WidgetTester t) async {
  // The login backdrop animates forever, so pumpAndSettle would never return.
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

FilledButton _button(WidgetTester t, String label) => t.widget<FilledButton>(
    find.ancestor(of: find.text(label), matching: find.byType(FilledButton)));

void main() {
  // A phone-sized window, so the whole card (and its buttons) is on screen.
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1170, 2532);
    view.devicePixelRatio = 3;
  });
  tearDown(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  group('password rules', () {
    test('mirror the backend default policy', () {
      expect(passesAllResetRules('TempPass123!'), isTrue);
      expect(passesAllResetRules('Tp1!'), isFalse); // too short
      expect(passesAllResetRules('temppass123!'), isFalse); // no upper
      expect(passesAllResetRules('TEMPPASS123!'), isFalse); // no lower
      expect(passesAllResetRules('TempPass!!!'), isFalse); // no digit
      expect(passesAllResetRules('TempPass1234'), isFalse); // no special
      expect(passesAllResetRules('Temp_Pass12'), isTrue); // _ counts, as [\W_]
    });

    test('server messages lose the stringified-list wrapping', () {
      expect(
          cleanServerMessage(
              "['This password must contain at least 8 characters.']"),
          'This password must contain at least 8 characters.');
      expect(cleanServerMessage('Invalid link.'), 'Invalid link.');
    });

    test('dead-link messages are told apart from policy failures', () {
      expect(isDeadResetLinkMessage('Invalid link.'), isTrue);
      expect(isDeadResetLinkMessage('Invalid or expired token.'), isTrue);
      expect(
          isDeadResetLinkMessage(
              'This password must contain at least one uppercase letter.'),
          isFalse);
    });
  });

  group('AuthRemoteDataSource', () {
    test('requestPasswordReset posts the email to the reset endpoint',
        () async {
      final adapter = _Adapter(200, {'message': 'If an account exists…'});
      final dio = Dio(BaseOptions(baseUrl: 'https://x/api/v1'))
        ..httpClientAdapter = adapter;
      final ds =
          AuthRemoteDataSource(ApiService(tokens: TokenStorage(), dio: dio));

      await ds.requestPasswordReset('a@b.co');

      final r = adapter.requests.single;
      expect(r.method, 'POST');
      expect(r.path, '/auth/password-reset/');
      expect(r.data, {'email': 'a@b.co'});
      expect(r.headers['Authorization'], isNull);
    });

    test('confirmPasswordReset posts uid/token/password; 400 → AppError',
        () async {
      final adapter = _Adapter(400, {
        'code': 'VALIDATION_ERROR',
        'message': 'Invalid or expired token.',
        'errors': ['Invalid or expired token.'],
      });
      final dio = Dio(BaseOptions(baseUrl: 'https://x/api/v1'))
        ..httpClientAdapter = adapter;
      final ds =
          AuthRemoteDataSource(ApiService(tokens: TokenStorage(), dio: dio));

      await expectLater(
        ds.confirmPasswordReset(uid: 'MTI', token: 'tok', password: 'P@ssw0rd'),
        throwsA(isA<AppError>()
            .having((e) => e.type, 'type', AppErrorType.validation)
            .having((e) => e.message, 'message', 'Invalid or expired token.')),
      );
      final r = adapter.requests.single;
      expect(r.path, '/auth/password-reset/confirm/');
      expect(r.data, {'uid': 'MTI', 'token': 'tok', 'password': 'P@ssw0rd'});
    });
  });

  group('ForgotPasswordScreen', () {
    testWidgets('prefills the email carried over from sign-in', (tester) async {
      await tester
          .pumpWidget(_app(_FakeAuthRepo(), '/forgot-password?email=a%40b.co'));
      await _settle(tester);
      expect(find.text('Reset your password'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'a@b.co'), findsOneWidget);
    });

    testWidgets('validates the address before calling the server',
        (tester) async {
      final repo = _FakeAuthRepo();
      await tester.pumpWidget(_app(repo, Routes.forgotPassword));
      await _settle(tester);

      await tester.tap(find.text('Send reset link'));
      await _settle(tester);
      expect(find.text('Enter your work email.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'not-an-email');
      await tester.tap(find.text('Send reset link'));
      await _settle(tester);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(repo.requested, isEmpty);
    });

    testWidgets('sends, confirms neutrally, and rate-limits resend',
        (tester) async {
      final repo = _FakeAuthRepo();
      await tester.pumpWidget(_app(repo, Routes.forgotPassword));
      await _settle(tester);

      await tester.enterText(find.byType(TextField), '  user@co.com ');
      await tester.tap(find.text('Send reset link'));
      await _settle(tester);

      expect(repo.requested, ['user@co.com']); // trimmed
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.textContaining('is on file', findRichText: true),
          findsOneWidget);
      expect(find.textContaining('user@co.com', findRichText: true),
          findsOneWidget);

      // Resend is locked for the cooldown, then sends again.
      expect(find.textContaining('Resend in'), findsOneWidget);
      await tester.tap(find.textContaining('Resend in'));
      await _settle(tester);
      expect(repo.requested, hasLength(1));

      await tester.pump(ForgotPasswordScreen.resendCooldown);
      await _settle(tester);
      await tester.tap(find.text('Resend link'));
      await _settle(tester);
      expect(repo.requested, hasLength(2));

      // "Use a different email" returns to the form.
      await tester.tap(find.text('Use a different email'));
      await _settle(tester);
      expect(find.text('Send reset link'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a throttled request explains the wait', (tester) async {
      final repo = _FakeAuthRepo()
        ..requestError = const AppError(
            type: AppErrorType.throttled, message: 'x', statusCode: 429);
      await tester.pumpWidget(_app(repo, Routes.forgotPassword));
      await _settle(tester);
      await tester.enterText(find.byType(TextField), 'user@co.com');
      await tester.tap(find.text('Send reset link'));
      await _settle(tester);
      expect(find.textContaining('Too many reset requests'), findsOneWidget);
      expect(find.text('Check your email'), findsNothing);
    });

    testWidgets('Back to sign in returns to the login screen', (tester) async {
      await tester.pumpWidget(_app(_FakeAuthRepo(), Routes.forgotPassword));
      await _settle(tester);
      await tester.tap(find.text('Back to sign in'));
      await _settle(tester);
      expect(find.text('LOGIN SCREEN'), findsOneWidget);
    });
  });

  group('PasswordResetConfirmScreen', () {
    const link = '/password-reset/confirm?uid=MTI&token=abc-123';

    Future<void> fill(WidgetTester t, String pw, String confirm) async {
      await t.enterText(find.byType(TextField).at(0), pw);
      await t.enterText(find.byType(TextField).at(1), confirm);
      await _settle(t);
    }

    testWidgets('a link without uid/token is rejected up front',
        (tester) async {
      await tester
          .pumpWidget(_app(_FakeAuthRepo(), Routes.passwordResetConfirm));
      await _settle(tester);
      expect(find.text('Invalid reset link'), findsOneWidget);
      expect(find.textContaining('missing or incomplete'), findsOneWidget);
      await tester.tap(find.text('Request a new link'));
      await _settle(tester);
      expect(find.text('Reset your password'), findsOneWidget);
    });

    testWidgets('submit stays disabled until rules pass and passwords match',
        (tester) async {
      await tester.pumpWidget(_app(_FakeAuthRepo(), link));
      await _settle(tester);
      expect(find.text('Set a new password'), findsOneWidget);
      expect(_button(tester, 'Reset password').onPressed, isNull);

      await fill(tester, 'weakpass', 'weakpass');
      expect(_button(tester, 'Reset password').onPressed, isNull);

      await fill(tester, 'NewPass123!', 'NewPass123?');
      expect(find.text("Passwords don't match"), findsOneWidget);
      expect(_button(tester, 'Reset password').onPressed, isNull);

      await fill(tester, 'NewPass123!', 'NewPass123!');
      expect(find.text("Passwords don't match"), findsNothing);
      expect(find.byIcon(Icons.check_circle), findsNWidgets(5));
      expect(_button(tester, 'Reset password').onPressed, isNotNull);
    });

    testWidgets('success sends uid/token/password and offers sign-in',
        (tester) async {
      final repo = _FakeAuthRepo();
      await tester.pumpWidget(_app(repo, link));
      await _settle(tester);
      await fill(tester, 'NewPass123!', 'NewPass123!');
      await tester.tap(find.text('Reset password'));
      await _settle(tester);

      expect(repo.confirmed.single,
          {'uid': 'MTI', 'token': 'abc-123', 'password': 'NewPass123!'});
      expect(find.text('Password updated'), findsOneWidget);
      await tester.tap(find.text('Go to sign in'));
      await _settle(tester);
      expect(find.text('LOGIN SCREEN'), findsOneWidget);
    });

    testWidgets('an expired/used token switches to the dead-link state',
        (tester) async {
      final repo = _FakeAuthRepo()
        ..confirmError = _validation('Invalid or expired token.');
      await tester.pumpWidget(_app(repo, link));
      await _settle(tester);
      await fill(tester, 'NewPass123!', 'NewPass123!');
      await tester.tap(find.text('Reset password'));
      await _settle(tester);
      expect(find.text('Invalid reset link'), findsOneWidget);
      expect(find.textContaining('already used'), findsOneWidget);
    });

    testWidgets('an org-policy rejection stays on the form, cleaned up',
        (tester) async {
      final repo = _FakeAuthRepo()
        ..confirmError = _validation(
            "['This password must contain at least 12 characters.']");
      await tester.pumpWidget(_app(repo, link));
      await _settle(tester);
      await fill(tester, 'NewPass123!', 'NewPass123!');
      await tester.tap(find.text('Reset password'));
      await _settle(tester);
      expect(find.text('This password must contain at least 12 characters.'),
          findsOneWidget);
      expect(find.text('Set a new password'), findsOneWidget);
    });
  });
}
