import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/features/record_forms/application/providers/record_forms_providers.dart';
import 'package:clozrapp/features/record_forms/domain/entities/record_form.dart';
import 'package:clozrapp/features/record_forms/infrastructure/repositories/record_forms_api_repository.dart';
import 'package:clozrapp/features/record_forms/presentation/components/record_forms_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake extends RecordFormsUnavailableRepository {
  const _Fake({this.rows = const [], this.templates = const [], this.error});
  final List<SubmissionSummary> rows;
  final List<AvailableTemplate> templates;
  final AppError? error;

  @override
  Future<List<SubmissionSummary>> submissions(RecordRef record,
      {String? kind}) async {
    if (error != null) throw error!;
    return [
      for (final r in rows)
        if (r.kind == kind) r
    ];
  }

  @override
  Future<AvailableTemplates> available(RecordRef record,
          {String? kind}) async =>
      AvailableTemplates(canStart: true, templates: [
        for (final t in templates)
          if (t.kind == kind) t
      ]);
}

SubmissionSummary _row(
        {String kind = 'form',
        bool fromLead = false,
        String status = 'submitted'}) =>
    SubmissionSummary(
      submissionId: 's-$kind-$fromLead',
      kind: kind,
      number: status == 'draft' ? null : 'FRM/26-27/0001',
      title: 'Site Survey — Acme',
      status: status,
      recordKind: fromLead ? 'lead' : 'customer',
      recordId: 'r1',
      templateName: kind == 'form' ? 'Site Survey' : 'Handover',
      versionNo: 1,
      schemaVersion: 1,
      rowVersion: 1,
      fromLead: fromLead,
    );

Future<void> _pump(
    WidgetTester tester, RecordFormsCard card, _Fake fake) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [recordFormsRepositoryProvider.overrideWithValue(fake)],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) =>
          MaterialApp(home: Scaffold(body: SingleChildScrollView(child: card))),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  const customer = (kind: 'customer', id: 'c1');
  const offered = AvailableTemplate(
      templateId: 't', kind: 'form', name: 'Site Survey', canStart: true);

  testWidgets('lists forms with a From lead tag and offers New form',
      (tester) async {
    await _pump(tester, const RecordFormsCard(record: customer),
        _Fake(rows: [_row(fromLead: true)], templates: const [offered]));
    expect(find.text('Forms & checklists'), findsOneWidget);
    expect(find.text('Site Survey'), findsOneWidget);
    expect(find.text('From lead'), findsOneWidget);
    expect(find.text('New form'), findsOneWidget);
  });

  testWidgets('a project’s view of its customer is read-only', (tester) async {
    await _pump(
        tester,
        const RecordFormsCard(
            record: customer, readOnly: true, title: 'Acme’s forms'),
        _Fake(rows: [_row()], templates: const [offered]));
    expect(find.text('Acme’s forms'), findsOneWidget);
    expect(find.text('New form'), findsNothing);
  });

  testWidgets(
      'a 404 (customer outside the viewer’s scope) or 403 shows nothing at all',
      (tester) async {
    for (final type in [AppErrorType.notFound, AppErrorType.forbidden]) {
      await _pump(
          tester,
          const RecordFormsCard(record: customer, readOnly: true),
          _Fake(error: AppError(type: type, message: 'no')));
      expect(find.textContaining('forms'), findsNothing);
      expect(find.textContaining('Forms'), findsNothing);
    }
  });

  testWidgets('nothing filled and nothing offered leaves the card out',
      (tester) async {
    await _pump(tester, const RecordFormsCard(record: (kind: 'lead', id: 'l1')),
        const _Fake());
    expect(find.text('Forms & checklists'), findsNothing);
  });

  testWidgets('a frozen record offers no start', (tester) async {
    await _pump(
        tester,
        const RecordFormsCard(record: (kind: 'lead', id: 'l1'), canFill: false),
        _Fake(rows: [_row()], templates: const [offered]));
    expect(find.text('New form'), findsNothing);
    expect(find.text('Site Survey'), findsOneWidget);
  });
}
