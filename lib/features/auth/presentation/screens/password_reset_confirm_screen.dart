import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/router/routes.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_text_styles.dart';
import '../../../../core/network/app_error.dart';
import '../../application/providers/auth_providers.dart';
import '../../domain/password_reset_rules.dart';
import '../components/auth_form_widgets.dart';

/// Public "set a new password" screen, opened from the emailed reset link
/// (`/password-reset/confirm?uid=…&token=…`, or the same path under
/// `clozr://app/`). POSTs the pair with the new password; on success the user
/// signs in with it.
class PasswordResetConfirmScreen extends ConsumerStatefulWidget {
  const PasswordResetConfirmScreen({
    super.key,
    required this.uid,
    required this.token,
  });

  final String uid;
  final String token;

  @override
  ConsumerState<PasswordResetConfirmScreen> createState() =>
      _PasswordResetConfirmScreenState();
}

enum _ResetStage { form, done, deadLink }

class _PasswordResetConfirmScreenState
    extends ConsumerState<PasswordResetConfirmScreen> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  late _ResetStage _stage = widget.uid.isEmpty || widget.token.isEmpty
      ? _ResetStage.deadLink
      : _ResetStage.form;
  bool _busy = false;
  bool _obscure = true;
  bool _obscureConfirm = true;
  String? _error;

  /// Set when the server rejected the link (not the password).
  String? _deadLinkReason;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  bool get _rulesPass => passesAllResetRules(_password.text);
  bool get _matches =>
      _confirm.text.isNotEmpty && _confirm.text == _password.text;
  bool get _canSubmit => _rulesPass && _matches && !_busy;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).confirmPasswordReset(
            uid: widget.uid,
            token: widget.token,
            password: _password.text,
          );
      if (!mounted) return;
      setState(() => _stage = _ResetStage.done);
    } on AppError catch (e) {
      if (!mounted) return;
      final message = cleanServerMessage(e.message);
      setState(() {
        if (e.type == AppErrorType.validation &&
            isDeadResetLinkMessage(message)) {
          _deadLinkReason = message;
          _stage = _ResetStage.deadLink;
        } else if (e.type == AppErrorType.throttled) {
          _error = 'Too many attempts. Please wait a minute and try again.';
        } else {
          _error = message;
        }
      });
    } on Object {
      if (mounted) {
        setState(() => _error = 'Something went wrong. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toSignIn() => context.go(Routes.login);
  void _requestNewLink() => context.go(Routes.forgotPassword);

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (_stage) {
      _ResetStage.form => (
          'Set a new password',
          'Choose a strong password for your account'
        ),
      _ResetStage.done => ('Password updated', 'You\'re all set'),
      _ResetStage.deadLink => (
          'Invalid reset link',
          'Request a fresh link to continue'
        ),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _toSignIn();
      },
      child: AuthCardShell(
        title: title,
        subtitle: subtitle,
        children: switch (_stage) {
          _ResetStage.form => _formView(),
          _ResetStage.done => _doneView(),
          _ResetStage.deadLink => _deadLinkView(),
        },
      ),
    );
  }

  List<Widget> _formView() => [
        if (_error != null) ...[
          AuthNotice(_error!,
              icon: Icons.error_outline, color: AppColors.error),
          SizedBox(height: 16.h),
        ],
        AuthTextField(
          controller: _password,
          label: 'New password',
          hint: 'Enter a new password',
          enabled: !_busy,
          obscure: _obscure,
          autofill: const [AutofillHints.newPassword],
          action: TextInputAction.next,
          onChanged: (_) => setState(() {}),
          suffix: PasswordVisibilityToggle(
            obscured: _obscure,
            onToggle: () => setState(() => _obscure = !_obscure),
          ),
        ),
        SizedBox(height: 12.h),
        ...passwordResetRules
            .map((r) => _ruleRow(r.label, r.passes(_password.text))),
        SizedBox(height: 16.h),
        AuthTextField(
          controller: _confirm,
          label: 'Confirm new password',
          hint: 'Re-enter the new password',
          enabled: !_busy,
          obscure: _obscureConfirm,
          autofill: const [AutofillHints.newPassword],
          action: TextInputAction.done,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
          suffix: PasswordVisibilityToggle(
            obscured: _obscureConfirm,
            onToggle: () => setState(() => _obscureConfirm = !_obscureConfirm),
          ),
        ),
        if (_confirm.text.isNotEmpty && !_matches) ...[
          SizedBox(height: 6.h),
          Text('Passwords don\'t match',
              style: AppText.caption(color: AppColors.error)),
        ],
        SizedBox(height: 20.h),
        AuthPrimaryButton(
          label: 'Reset password',
          busy: _busy,
          onPressed: _canSubmit ? _submit : null,
        ),
        SizedBox(height: 8.h),
        AuthTextLink('Back to sign in', onPressed: _busy ? null : _toSignIn),
      ];

  Widget _ruleRow(String label, bool ok) => Padding(
        padding: EdgeInsets.only(bottom: 6.h),
        child: Row(
          children: [
            Icon(
              ok ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 15.r,
              color: ok ? AppColors.success : AppColors.textPlaceholder,
            ),
            SizedBox(width: 8.w),
            Text(label,
                style: AppText.caption(
                    color: ok ? AppColors.textSecondary : AppColors.textMuted)),
          ],
        ),
      );

  List<Widget> _doneView() => [
        const AuthNotice(
          'Your password has been reset. Sign in with your new password.',
          icon: Icons.check_circle_outline,
          color: AppColors.success,
        ),
        SizedBox(height: 20.h),
        AuthPrimaryButton(label: 'Go to sign in', onPressed: _toSignIn),
      ];

  List<Widget> _deadLinkView() => [
        AuthNotice(
          _deadLinkReason == null
              ? 'This reset link is missing or incomplete. Request a new one '
                  'from the sign-in screen.'
              : 'This reset link is invalid, has expired, or was already '
                  'used. Request a new one to continue.',
          icon: Icons.warning_amber_rounded,
          color: AppColors.error,
        ),
        SizedBox(height: 20.h),
        AuthPrimaryButton(
            label: 'Request a new link', onPressed: _requestNewLink),
        SizedBox(height: 8.h),
        AuthTextLink('Back to sign in', onPressed: _toSignIn),
      ];
}
