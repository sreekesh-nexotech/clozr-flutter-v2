// The record-page approval banner ("Closing to Completed is waiting for
// approval from …") with Escalate / Reject / Approve.
//
// It used to lay the buttons out in a `Wrap`, so on a normal phone Approve
// dropped onto a second line. Then, sharing the row equally, the labels broke
// mid-word ("Escalat/e", "Approv/e") on a small phone or with a larger system
// font. These pin: one row, every label on a single line, at the widths and
// text sizes real devices use. The real Manrope font is loaded so the
// measurements match the device.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import 'package:clozrapp/app/theme/app_theme.dart';
import 'package:clozrapp/features/approvals/application/providers/approvals_providers.dart';
import 'package:clozrapp/features/approvals/domain/entities/approval.dart';
import 'package:clozrapp/features/approvals/presentation/components/approval_parts.dart';

Future<void> _pump(
  WidgetTester tester, {
  required double width,
  required double textScale,
  bool canDecide = true,
  bool canEscalate = true,
  bool canWithdraw = false,
}) async {
  tester.view.physicalSize = Size(width * 3, 900 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      recordApprovalProvider
          .overrideWith((ref, key) async => RecordApprovalState(
                pending: PendingApproval(
                  id: 'a1',
                  kind: ApprovalKinds.close,
                  approverName: 'Ashish Kurian',
                  from: 'In progress',
                  to: 'Completed',
                  createdAt: DateTime(2026, 12, 1),
                  canDecide: canDecide,
                  canEscalate: canEscalate,
                  canWithdraw: canWithdraw,
                ),
              )),
    ],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 900),
            textScaler: TextScaler.linear(textScale),
          ),
          // The task screen's list padding.
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: const [
                ApprovalBanner(module: ApprovalModules.task, objectId: 'T1'),
              ],
            ),
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await (FontLoader('Manrope')
          ..addFont(
              rootBundle.load('assets/fonts/Manrope-VariableFont_wght.ttf')))
        .load();
  });

  for (final width in [320.0, 360.0, 393.0, 411.0]) {
    for (final scale in [1.0, 1.3, 1.5]) {
      testWidgets('one row, single-line labels — ${width.toInt()}dp × $scale',
          (tester) async {
        await _pump(tester, width: width, textScale: scale);
        expect(tester.takeException(), isNull);

        final buttons = [
          for (final l in ['Escalate', 'Reject', 'Approve'])
            tester.getRect(find.ancestor(
                of: find.text(l),
                matching:
                    find.byWidgetPredicate((w) => w is ButtonStyleButton)))
        ];
        // Same row: every button shares a vertical centre.
        for (final b in buttons) {
          expect(b.center.dy, closeTo(buttons.first.center.dy, 0.5));
        }
        // Left to right, inside the card.
        expect(buttons[0].right, lessThan(buttons[1].left));
        expect(buttons[1].right, lessThan(buttons[2].left));
        expect(buttons[2].right, lessThanOrEqualTo(width - 16));

        // No label broke onto a second line inside its button.
        for (final l in ['Escalate', 'Reject', 'Approve']) {
          final para = tester.renderObject<RenderParagraph>(find.text(l));
          expect(para.didExceedMaxLines, isFalse, reason: l);
          final lineHeight =
              para.text.style!.fontSize! * scale * 1.6; // generous 1-line cap
          expect(tester.getSize(find.text(l)).height, lessThan(lineHeight),
              reason: '$l wrapped');
        }
      });
    }
  }

  testWidgets('icons show where they fit, and drop before words squeeze',
      (tester) async {
    await _pump(tester, width: 411, textScale: 1.0);
    expect(find.byIcon(PhosphorIconsRegular.check), findsOneWidget);

    await _pump(tester, width: 320, textScale: 1.5);
    expect(find.byIcon(PhosphorIconsRegular.check), findsNothing);
    expect(find.text('Approve'), findsOneWidget);
  });

  testWidgets('a lone Withdraw keeps its natural width, right-aligned',
      (tester) async {
    await _pump(tester,
        width: 393,
        textScale: 1.0,
        canDecide: false,
        canEscalate: false,
        canWithdraw: true);
    final r = tester.getRect(find.ancestor(
        of: find.text('Withdraw'),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    expect(r.width, lessThan(200));
    expect(r.right, closeTo(393 - 16 - 12, 1.5)); // card padding 12
  });
}
