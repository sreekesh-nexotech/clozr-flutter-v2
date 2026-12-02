/// Client-side rules for the reset-password screen.
///
/// They mirror the org security-policy *defaults* the backend's
/// `PasswordStrengthValidator` applies (≥8 chars, upper, lower, digit,
/// special). The signed-out screen can't fetch the org's real policy, so these
/// guide the user; the server's 400 stays authoritative. Same list as the
/// webapp's `PasswordResetConfirmScreen`.
class PasswordRule {
  const PasswordRule(this.label, this._test);

  final String label;
  final bool Function(String) _test;

  bool passes(String password) => _test(password);
}

final List<PasswordRule> passwordResetRules = [
  PasswordRule('At least 8 characters', (p) => p.length >= 8),
  PasswordRule('An uppercase letter', (p) => RegExp('[A-Z]').hasMatch(p)),
  PasswordRule('A lowercase letter', (p) => RegExp('[a-z]').hasMatch(p)),
  PasswordRule('A number', (p) => RegExp('[0-9]').hasMatch(p)),
  // Python's `[\W_]`: anything that is not a letter or digit.
  PasswordRule(
      'A special character', (p) => RegExp(r'[^A-Za-z0-9]').hasMatch(p)),
];

bool passesAllResetRules(String password) =>
    passwordResetRules.every((r) => r.passes(password));

/// The confirm endpoint stringifies Django's ValidationError, so a policy
/// failure arrives as `['This password must …']`. Strip that list wrapping.
String cleanServerMessage(String message) {
  final m = RegExp(r"""^\[\s*['"](.*)['"]\s*\]$""").firstMatch(message.trim());
  return m == null ? message : m.group(1)!;
}

/// Whether a confirm-endpoint error means the link itself is unusable (bad
/// uid, wrong/expired/already-used token) rather than a weak password.
bool isDeadResetLinkMessage(String message) {
  final m = message.toLowerCase();
  return m.contains('invalid link') ||
      m.contains('invalid or expired') ||
      m.contains('uid, token');
}
