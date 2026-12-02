import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/features/record_forms/application/providers/record_forms_providers.dart';
import 'package:clozrapp/features/record_forms/domain/entities/record_form.dart';
import 'package:clozrapp/features/record_forms/infrastructure/data_sources/remote/record_forms_remote_ds.dart';
import 'package:clozrapp/features/record_forms/infrastructure/repositories/record_forms_api_repository.dart';
import 'package:clozrapp/features/record_forms/presentation/sheets/submission_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves one detail; everything else behaves like the offline repository.
class _Fake extends RecordFormsUnavailableRepository {
  const _Fake(this.detail);
  final SubmissionDetail detail;

  @override
  Future<SubmissionDetail> submission(String id,
          {String? viaCustomerId}) async =>
      detail;
}

SubmissionDetail _detail(String fixture,
    {Map<String, dynamic> over = const {}}) {
  final json = jsonDecode(
          File('test/fixtures/record_forms/$fixture.json').readAsStringSync())
      as Map<String, dynamic>;
  return RecordFormsRemoteDataSource.mapDetail({...json, ...over})!;
}

Future<void> _pump(WidgetTester tester, SubmissionDetail d) async {
  // A tall phone, so the lazy list builds every field.
  tester.view.physicalSize = const Size(1170, 3600);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [recordFormsRepositoryProvider.overrideWithValue(_Fake(d))],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => MaterialApp(
          home: Scaffold(
              body: Column(children: [
        Flexible(child: SubmissionSheet(submissionId: d.submissionId))
      ]))),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a draft form shows its fields and the fill actions',
      (tester) async {
    await _pump(tester, _detail('submission_form'));
    expect(find.text('Roof type'), findsWidgets);
    expect(find.text('Measure twice.'), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);
    expect(find.text('Save draft'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
  });

  testWidgets('a converted lead’s form on the customer is read-only',
      (tester) async {
    await _pump(
        tester,
        _detail('submission_form', over: {
          'from_lead': true,
          'can_update': false,
          'status': 'submitted',
          'number': 'FRM/26-27/0001'
        }));
    expect(find.textContaining('Filled on the lead'), findsOneWidget);
    expect(find.text('Submit'), findsNothing);
    expect(find.text('Save draft'), findsNothing);
    expect(find.text('Flat'), findsOneWidget); // the stored answer, as text
  });

  testWidgets('a checklist shows progress and Mark complete', (tester) async {
    await _pump(tester, _detail('submission_checklist'));
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.text('Mark complete'), findsOneWidget);
    expect(find.textContaining('by Admin User'), findsOneWidget);
  });
}
