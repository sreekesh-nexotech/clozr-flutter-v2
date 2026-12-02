import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../application/providers/auth_providers.dart';
import '../components/auth_form_widgets.dart';

/// Public "forgot password" screen: takes the work email and asks the server
/// to send a reset link.
///
/// The endpoint always answers 200 (anti-enumeration), so the confirmation is
/// deliberately conditional — "if that address is on file" — as on the webapp.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  /// Wait before "Resend" re-enables. The server allows 5 requests a minute
  /// per device and 3 emails an hour per address, so a short cooldown stops
  /// impatient taps from silently burning the hourly allowance.
  static const resendCooldown = Duration(seconds: 30);

  /// Prefilled from the sign-in screen's email field.
  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  late final TextEditingController _email =
      TextEditingController(text: widget.initialEmail?.trim() ?? '');

  bool _busy = false;
  String? _error;
  String? _sentTo;
  int _cooldownLeft = 0;
  Timer? _cooldownTimer;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _email.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    setState(
        () => _cooldownLeft = ForgotPasswordScreen.resendCooldown.inSeconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldownLeft--);
      if (_cooldownLeft <= 0) t.cancel();
    });
  }

  Future<void> _send() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = 'Enter your work email.');
      return;
    }
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).requestPasswordReset(email);
      if (!mounted) return;
      setState(() => _sentTo = email);
      _startCooldown();
    } on AppError catch (e) {
      if (mounted) {
        setState(() => _error = e.type == AppErrorType.throttled
            ? 'Too many reset requests. Please wait a minute and try again.'
            : e.message);
      }
    } on Object {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _backToSignIn() => context.go(Routes.login);

  void _useDifferentEmail() {
    _cooldownTimer?.cancel();
    setState(() {
      _sentTo = null;
      _error = null;
      _cooldownLeft = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentTo != null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _backToSignIn();
      },
      child: AuthCardShell(
        title: sent ? 'Check your email' : 'Reset your password',
        subtitle: sent
            ? 'We\'ve sent you a reset link'
            : 'We\'ll email you a link to set a new one',
        children: [
          if (_error != null) ...[
            AuthNotice(_error!,
                icon: Icons.error_outline, color: AppColors.error),
            SizedBox(height: 16.h),
          ],
          ...(sent ? _sentView() : _requestView()),
        ],
      ),
    );
  }

  List<Widget> _requestView() => [
        AuthTextField(
          controller: _email,
          label: 'Work email',
          hint: 'you@company.com',
          enabled: !_busy,
          keyboard: TextInputType.emailAddress,
          autofill: const [AutofillHints.email],
          action: TextInputAction.done,
          onSubmitted: (_) => _send(),
        ),
        SizedBox(height: 20.h),
        AuthPrimaryButton(
          label: 'Send reset link',
          busy: _busy,
          onPressed: _send,
        ),
        SizedBox(height: 8.h),
        AuthTextLink('Back to sign in',
            onPressed: _busy ? null : _backToSignIn),
      ];

  List<Widget> _sentView() => [
        AuthNotice(
          '',
          icon: Icons.mark_email_read_outlined,
          color: AppColors.success,
          body: TextSpan(children: [
            const TextSpan(text: 'If '),
            TextSpan(
                text: _sentTo,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const TextSpan(
                text: ' is on file, we\'ve sent a password reset link. '
                    'It expires in 24 hours.'),
          ]),
        ),
        SizedBox(height: 14.h),
        Text(
          'Open the link on this phone or any browser to choose a new '
          'password, then come back here to sign in. Check your spam folder '
          'if it doesn\'t arrive in a few minutes.',
          style: AppText.caption(),
        ),
        SizedBox(height: 20.h),
        AuthPrimaryButton(label: 'Back to sign in', onPressed: _backToSignIn),
        SizedBox(height: 8.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: AuthTextLink(
                _cooldownLeft > 0
                    ? 'Resend in ${_cooldownLeft}s'
                    : (_busy ? 'Sending…' : 'Resend link'),
                onPressed: _cooldownLeft > 0 || _busy ? null : _send,
              ),
            ),
            Text('·', style: AppText.caption()),
            Flexible(
              child: AuthTextLink('Use a different email',
                  onPressed: _busy ? null : _useDifferentEmail),
            ),
          ],
        ),
      ];
}
