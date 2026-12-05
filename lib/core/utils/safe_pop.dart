import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// Back navigation that cannot throw.
///
/// `context.pop()` throws `GoError: There is nothing to pop` when the screen
/// is the only page on the stack — opened from a notification, a deep link, a
/// `go(...)` rather than a `push(...)`, or after a `pushReplacement` (UAT-2A on
/// the Add Lead screen). Every "close this screen" path should come through
/// here instead.
extension SafePop on BuildContext {
  /// Pops the current page, or — when there is nothing under it — replaces it
  /// with [fallback] (a route location such as `Routes.leads`).
  void popOrGo(String fallback) {
    final router = GoRouter.of(this);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go(fallback);
    }
  }
}
