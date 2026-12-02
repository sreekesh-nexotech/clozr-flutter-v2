import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/features/record_forms/application/record_forms_rules.dart';
import 'package:clozrapp/features/record_forms/domain/entities/record_form.dart';
import 'package:clozrapp/features/record_forms/infrastructure/data_sources/remote/record_forms_remote_ds.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real responses captured from the backend's `/api/v1/record-forms/` test client.
Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/record_forms/$name.json').readAsStringSync())
        as Map<String, dynamic>;

void main() {
  group('mappers (real backend responses)', () {
    test('available templates', () {
      final a = RecordFormsRemoteDataSource.mapAvailable(_fixture('available'));
      expect(a.canStart, isTrue);
      expect(a.templates.map((t) => t.kind).toSet(), {'form', 'checklist'});
      expect(a.templates.every((t) => t.canStart), isTrue);
    });

    test('a form detail keeps its pinned schema and answers', () {
      final d =
          RecordFormsRemoteDataSource.mapDetail(_fixture('submission_form'))!;
      expect(d.kind, 'form');
      expect(d.status, 'draft');
      expect(d.number, isNull);
      expect(d.answers, {'roof': 'Flat'});
      expect(d.schema.items.map((i) => i.type).toList(),
          ['dropdown', 'decimal', 'textarea', 'instruction']);
      expect(d.schema.items.first.required, isTrue);
      expect(d.recordLabel, isNotEmpty);
      expect(d.canUpdate, isTrue);
    });

    test(
        'a checklist detail splits ticks out of the answers and names who ticked',
        () {
      final d = RecordFormsRemoteDataSource.mapDetail(
          _fixture('submission_checklist'))!;
      expect(d.isChecklist, isTrue);
      expect(d.answers, isEmpty);
      final tick = d.ticks['panels']!;
      expect(tick.checked, isTrue);
      expect(d.userNames[tick.by], 'Admin User');
      expect(d.progressDone, 1);
      expect(d.schema.items.map((i) => i.note).toList(), ['none', 'required']);
    });

    test('a customer list carries its converted lead’s forms read-only', () {
      final body = _fixture('submission_list_customer');
      final rows = [
        for (final r in body['results'] as List)
          RecordFormsRemoteDataSource.mapSummary(
              Map<String, dynamic>.from(r as Map))!
      ];
      expect(rows, isNotEmpty);
      expect(
          rows.every(
              (r) => r.fromLead && !r.canUpdate && r.recordKind == 'lead'),
          isTrue);
    });

    test('malformed rows are skipped, not fatal', () {
      expect(RecordFormsRemoteDataSource.mapSummary({'title': 'x'}), isNull);
      expect(
          RecordFormsRemoteDataSource.mapSchema({
            'sections': [
              {
                'items': [
                  {'label': 'no id'}
                ]
              }
            ]
          }).items,
          isEmpty);
      expect(
          RecordFormsRemoteDataSource.mapAvailable('nope').templates, isEmpty);
    });
  });

  group('answer rules', () {
    const schema = FormSchemaDef(sections: [
      FormSection(sectionId: 's', items: [
        FormItem(
            fieldId: 'roof',
            label: 'Roof',
            type: 'dropdown',
            required: true,
            choices: ['Flat', 'Sloped']),
        FormItem(fieldId: 'area', label: 'Area', type: 'decimal'),
        FormItem(fieldId: 'panels', label: 'Panels', type: 'number'),
        FormItem(fieldId: 'ok', label: 'OK', type: 'boolean'),
        FormItem(
            fieldId: 'extras',
            label: 'Extras',
            type: 'multi_select',
            choices: ['A', 'B']),
        FormItem(
            fieldId: 'sig',
            label: 'Signature',
            type: 'signature',
            required: true),
        FormItem(fieldId: 'intro', label: 'Read me', type: 'instruction'),
      ]),
    ]);

    test('only changed keys are sent; blank clears with null', () {
      final r = answerPayload(schema, {
        'roof': 'Flat',
        'area': '',
        'panels': '12',
        'ok': true,
        'extras': ['B']
      }, {
        'roof': 'Flat',
        'area': '3.00',
        'panels': 12
      });
      expect(r.errors, isEmpty);
      expect(r.payload, {
        'area': null,
        'ok': true,
        'extras': ['B']
      });
    });

    test('types are checked on a draft, required fields only on submit', () {
      expect(
          answerPayload(schema, {'roof': 'Thatch'}, {}).errors.keys, ['roof']);
      expect(answerPayload(schema, {'panels': 'many'}, {}).errors.keys,
          ['panels']);
      expect(answerPayload(schema, {}, {}).errors, isEmpty);
      expect(answerPayload(schema, {}, {}, requireAll: true).errors.keys,
          ['roof']);
    });

    test('a field type this app does not know is never sent nor required here',
        () {
      final r = answerPayload(schema, {'roof': 'Flat', 'sig': 'x'}, {},
          requireAll: true);
      expect(r.payload.containsKey('sig'), isFalse);
      expect(r.errors, isEmpty);
    });

    test('nested answer errors map back to field ids', () {
      const e = AppError(
          type: AppErrorType.validation,
          message: 'Validation Error',
          fieldErrors: {
            'answers.roof': ['This field is required.'],
            'note': ['This item needs a note.'],
          });
      expect(answerFieldErrors(e), {
        'roof': 'This field is required.',
        'note': 'This item needs a note.'
      });
    });

    test('machine codes read as plain sentences', () {
      const stale = AppError(
          type: AppErrorType.conflict, message: 'x', code: 'STALE_VERSION');
      expect(recordFormErrorMessage(stale), contains('Reload'));
      const converted = AppError(
          type: AppErrorType.conflict, message: 'x', code: 'LEAD_CONVERTED');
      expect(recordFormErrorMessage(converted), contains('customer'));
    });

    test('403 and 404 hide the feature; other failures do not', () {
      expect(
          hidesFeature(
              const AppError(type: AppErrorType.forbidden, message: '')),
          isTrue);
      expect(
          hidesFeature(
              const AppError(type: AppErrorType.notFound, message: '')),
          isTrue);
      expect(
          hidesFeature(const AppError(type: AppErrorType.server, message: '')),
          isFalse);
    });
  });
}
