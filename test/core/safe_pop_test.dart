import 'package:clozrapp/core/utils/safe_pop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// UAT-2A: `context.pop()` on a screen that is alone on the stack threw
/// `GoError: There is nothing to pop`.
void main() {
  GoRouter router(String initial) => GoRouter(
        initialLocation: initial,
        routes: [
          GoRoute(
            path: '/leads',
            builder: (_, __) => const Scaffold(body: Text('leads list')),
          ),
          GoRoute(
            path: '/leads/add',
            builder: (context, __) => Scaffold(
              body: TextButton(
                onPressed: () => context.popOrGo('/leads'),
                child: const Text('close'),
              ),
            ),
          ),
        ],
      );

  testWidgets('alone on the stack: goes to the fallback instead of throwing',
      (tester) async {
    final r = router('/leads/add');
    await tester.pumpWidget(MaterialApp.router(routerConfig: r));
    expect(r.canPop(), isFalse);

    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('leads list'), findsOneWidget);
  });

  testWidgets('pushed: pops back to the page underneath', (tester) async {
    final r = router('/leads');
    await tester.pumpWidget(MaterialApp.router(routerConfig: r));
    r.push('/leads/add');
    await tester.pumpAndSettle();
    expect(find.text('close'), findsOneWidget);

    await tester.tap(find.text('close'));
    await tester.pumpAndSettle();

    expect(find.text('leads list'), findsOneWidget);
    expect(find.text('close'), findsNothing);
  });
}
