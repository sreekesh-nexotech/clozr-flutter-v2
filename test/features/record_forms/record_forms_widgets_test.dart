import 'package:clozrapp/features/record_forms/domain/entities/record_form.dart';
import 'package:clozrapp/features/record_forms/presentation/components/checklist_item_row.dart';
import 'package:clozrapp/features/record_forms/presentation/components/form_field_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester, Widget child) =>
    tester.pumpWidget(ProviderScope(
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: child))),
      ),
    ));

void main() {
  group('FormFieldInput', () {
    for (final type in [
      'text',
      'textarea',
      'number',
      'decimal',
      'email',
      'phone',
      'url',
      'date',
      'datetime',
      'dropdown',
      'multi_select',
      'boolean'
    ]) {
      testWidgets('renders an input for $type', (tester) async {
        await _pump(
          tester,
          FormFieldInput(
            item: FormItem(
                fieldId: 'f',
                label: 'Field $type',
                type: type,
                choices: const ['A', 'B']),
            value: null,
            onChanged: (_) {},
          ),
        );
        expect(find.textContaining('Field $type'), findsWidgets);
        expect(find.textContaining('open this form on the web'), findsNothing);
      });
    }

    testWidgets('text input reports what is typed', (tester) async {
      Object? got;
      await _pump(
          tester,
          FormFieldInput(
              item: const FormItem(fieldId: 'n', label: 'Notes', type: 'text'),
              value: '',
              onChanged: (v) => got = v));
      await tester.enterText(find.byType(TextField), 'Tall roof');
      expect(got, 'Tall roof');
    });

    testWidgets('a type this app does not know asks to open the web',
        (tester) async {
      await _pump(
          tester,
          FormFieldInput(
              item: const FormItem(
                  fieldId: 'sig',
                  label: 'Signature',
                  type: 'signature',
                  required: true),
              value: null,
              onChanged: (_) {}));
      expect(find.textContaining('open this form on the web'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('read-only shows the stored answer in words', (tester) async {
      await _pump(
          tester,
          const FormFieldInput(
              item: FormItem(fieldId: 'ok', label: 'Safe?', type: 'boolean'),
              value: true));
      expect(find.text('Yes'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('instruction text is shown, never answered', (tester) async {
      await _pump(
          tester,
          FormFieldInput(
              item: const FormItem(
                  fieldId: 'i', label: 'Measure twice.', type: 'instruction'),
              value: null,
              onChanged: (_) {}));
      expect(find.text('Measure twice.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('ChecklistItemRow', () {
    testWidgets('a required note is asked for before the tick is sent',
        (tester) async {
      final ticks = <(bool, String)>[];
      await _pump(
        tester,
        ChecklistItemRow(
            item: const FormItem(
                fieldId: 'inv', label: 'Inverter tested', note: 'required'),
            onTick: (c, n) => ticks.add((c, n))),
      );
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(ticks, isEmpty);
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '230V ok');
      await tester.tap(find.byType(Checkbox));
      expect(ticks, [(true, '230V ok')]);
    });

    testWidgets('read-only shows who ticked it', (tester) async {
      await _pump(
        tester,
        const ChecklistItemRow(
          item: FormItem(fieldId: 'p', label: 'Panels fixed', note: 'none'),
          tick: ChecklistTick(
              checked: true, by: 'u1', at: '2026-12-02T10:00:00Z'),
          tickedBy: 'Asha',
        ),
      );
      expect(find.byType(Checkbox), findsNothing);
      expect(find.textContaining('by Asha'), findsOneWidget);
    });
  });
}
