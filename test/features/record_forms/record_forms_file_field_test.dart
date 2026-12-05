import 'dart:convert';
import 'dart:io';

import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/features/record_forms/application/providers/record_forms_providers.dart';
import 'package:clozrapp/features/record_forms/application/record_forms_rules.dart';
import 'package:clozrapp/features/record_forms/domain/entities/record_form.dart';
import 'package:clozrapp/features/record_forms/infrastructure/data_sources/remote/record_forms_remote_ds.dart';
import 'package:clozrapp/features/record_forms/infrastructure/repositories/record_forms_api_repository.dart';
import 'package:clozrapp/features/record_forms/presentation/components/form_file_field.dart';
import 'package:clozrapp/features/record_forms/presentation/sheets/submission_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

/// Form File fields (rulebook §9.19.2, v1.29).

Map<String, dynamic> _json(String name) =>
    jsonDecode(File('test/fixtures/record_forms/$name.json').readAsStringSync())
        as Map<String, dynamic>;

SubmissionDetail _detail({Map<String, dynamic> over = const {}}) =>
    RecordFormsRemoteDataSource.mapDetail(
        {..._json('submission_form_files'), ...over})!;

const _photos = FormItem(
    fieldId: 'photos',
    label: 'Site photos',
    type: 'file',
    required: true,
    accept: ['image', 'pdf'],
    maxFiles: 3);

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(home: Scaffold(body: child)),
      ),
    );

/// Serves one detail and records the writes; an upload adds a file and
/// bumps the row version, as the server does.
class _Repo extends RecordFormsUnavailableRepository {
  _Repo(this.detail);
  SubmissionDetail detail;
  final saves = <(Map<String, dynamic>, int)>[];
  final uploads = <(String, String)>[];
  final removals = <String>[];

  @override
  Future<SubmissionDetail> submission(String id,
          {String? viaCustomerId}) async =>
      detail;

  @override
  Future<SubmissionDetail> uploadFile(String id,
      {required String fieldId,
      required String path,
      required String name,
      void Function(double progress)? onProgress}) async {
    uploads.add((fieldId, name));
    onProgress?.call(1);
    final json = _json('submission_form_files');
    const newId = '0b7c2a52-6a0e-4f1e-9d55-2f7a3b8e1c03';
    json['row_version'] = detail.rowVersion + 1;
    (json['answers'] as Map)['photos'] = [
      ...(json['answers'] as Map)['photos'] as List,
      newId
    ];
    (json['files'] as Map)[newId] = {
      'attachment_id': newId,
      'field_id': fieldId,
      'name': name,
      'mime_type': 'image/jpeg',
      'size_bytes': 1000,
      'is_image': true,
      'url': 'https://cdn.test/new.jpg',
    };
    return detail = RecordFormsRemoteDataSource.mapDetail(json)!;
  }

  @override
  Future<SubmissionDetail> removeFile(String id, String attachmentId) async {
    removals.add(attachmentId);
    return detail;
  }

  @override
  Future<SubmissionDetail> saveAnswers(
      String id, Map<String, dynamic> answers, int rowVersion) async {
    saves.add((answers, rowVersion));
    return detail;
  }

  @override
  Map<String, dynamic>? localDraft(String id) => null;
}

void main() {
  group('mapping', () {
    test('a file item keeps its kinds and limit; defaults when left out', () {
      final d = _detail();
      final items = {for (final i in d.schema.items) i.fieldId: i};
      expect(items['photos']!.isFile, isTrue);
      expect(items['photos']!.accept, ['image', 'pdf']);
      expect(items['photos']!.maxFiles, 3);
      expect(items['bill']!.accept, ['pdf']);

      final bare = RecordFormsRemoteDataSource.mapSchema({
        'sections': [
          {
            'items': [
              {'field_id': 'f', 'label': 'F', 'type': 'file'}
            ]
          }
        ]
      }).items.single;
      expect(bare.accept, ['image', 'pdf']);
      expect(bare.maxFiles, 1);
    });

    test('files map parses; filesFor follows the answer order', () {
      final d = _detail();
      expect(d.files, hasLength(2));
      expect(d.filesFor('photos').map((f) => f.name),
          ['plan.pdf', 'roof.jpg']); // the unknown id is skipped
      expect(d.filesFor('photos').last.isImage, isTrue);
      expect(d.filesFor('bill'), isEmpty);
      expect(_detail(over: {'files': null}).files, isEmpty);
    });

    test('a v2 form with a file field is fully supported', () {
      expect(hasUnsupportedFields(_detail()), isFalse);
    });
  });

  group('rules', () {
    test('file fields never enter typed values nor the PATCH', () {
      final d = _detail();
      final values = initialValues(d.schema, d.answers);
      expect(values.containsKey('photos'), isFalse);
      final r = answerPayload(
          d.schema, {...values, 'photos': ['x']}, d.answers);
      expect(r.payload.containsKey('photos'), isFalse);
      expect(r.errors, isEmpty);
    });

    test('a required file field needs a file to submit', () {
      final d = _detail();
      final values = initialValues(d.schema, d.answers);
      final none = answerPayload(d.schema, values, d.answers,
          requireAll: true, fileCounts: const {'photos': 0});
      expect(none.errors['photos'], 'This field is required.');
      final one = answerPayload(d.schema, values, d.answers,
          requireAll: true, fileCounts: const {'photos': 1});
      expect(one.errors.containsKey('photos'), isFalse);
    });

    test('allowed extensions follow the ticked kinds', () {
      expect(allowedExtensionsFor(['image', 'pdf']).toSet(),
          {'png', 'jpg', 'jpeg', 'gif', 'webp', 'pdf'});
      expect(allowedExtensionsFor(['spreadsheet']).toSet(),
          {'xlsx', 'xls', 'csv'});
    });

    test('a file is checked on the device before upload', () {
      expect(fileFieldProblem(_photos, 'a.jpg', 1000), '');
      expect(fileFieldProblem(_photos, 'a.docx', 1000),
          'Accepted here: Image, PDF.');
      expect(fileFieldProblem(_photos, 'a.jpg', 1000, currentCount: 3),
          'This field takes at most 3 files.');
      expect(fileFieldProblem(_photos, 'a.jpg', 11 * 1024 * 1024),
          contains('The limit is 10 MB'));
    });

    test('upload refusals read as sentences and land on the field', () {
      const tooMany = AppError(
          type: AppErrorType.conflict,
          message: 'x',
          code: 'TOO_MANY_FILES');
      expect(recordFormErrorMessage(tooMany),
          'This field already has its maximum number of files.');
      const bad = AppError(
          type: AppErrorType.validation,
          message: 'x',
          fieldErrors: {
            'file': ['Accepted here: PNG.']
          });
      expect(answerFieldErrors(bad, fileFieldId: 'photos'),
          {'photos': 'Accepted here: PNG.'});
    });
  });

  group('FormFileField', () {
    final files = _detail().filesFor('photos');

    testWidgets('shows count, a thumbnail and a file row; Add while room',
        (tester) async {
      await tester.pumpWidget(_app(FormFileField(
          item: _photos,
          files: files,
          editable: true,
          onAdd: () {},
          onRemove: (_) {})));
      expect(find.text('2 / 3 · Image, PDF'), findsOneWidget);
      expect(find.byKey(ValueKey('form-file-thumb-${files.last.attachmentId}')),
          findsOneWidget);
      expect(find.text('plan.pdf'), findsOneWidget);
      expect(find.text('Add another'), findsOneWidget);
      expect(find.bySemanticsLabel('Remove plan.pdf'), findsOneWidget);
    });

    testWidgets('no Add at the maximum', (tester) async {
      await tester.pumpWidget(_app(FormFileField(
          item: const FormItem(
              fieldId: 'photos', label: 'P', type: 'file', maxFiles: 2),
          files: files,
          editable: true,
          onAdd: () {})));
      expect(find.text('Add another'), findsNothing);
    });

    testWidgets('read-only: no Add and no remove', (tester) async {
      await tester.pumpWidget(_app(FormFileField(
          item: _photos, files: files, onAdd: () {}, onRemove: (_) {})));
      expect(find.text('Add another'), findsNothing);
      expect(find.bySemanticsLabel('Remove plan.pdf'), findsNothing);
      expect(find.text('plan.pdf'), findsOneWidget);
    });

    testWidgets('shows the error and the upload in flight', (tester) async {
      await tester.pumpWidget(_app(FormFileField(
          item: _photos,
          files: const [],
          editable: true,
          error: 'Accepted here: Image, PDF.',
          uploading: (name: 'roof.jpg', progress: 0.5),
          onAdd: () {})));
      expect(find.text('Accepted here: Image, PDF.'), findsOneWidget);
      expect(find.text('Uploading roof.jpg…'), findsOneWidget);
      expect(find.text('Add file'), findsNothing); // one upload at a time
    });
  });

  group('submission sheet', () {
    Future<_Repo> pump(WidgetTester tester,
        {FormFilePicker? pick, SubmissionDetail? detail}) async {
      tester.view.physicalSize = const Size(1170, 4200);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final repo = _Repo(detail ?? _detail());
      await tester.pumpWidget(_app(
        Column(children: [
          Flexible(
              child: SubmissionSheet(
                  submissionId: repo.detail.submissionId,
                  pickFile: pick ?? (_, __) async => null)),
        ]),
        overrides: [recordFormsRepositoryProvider.overrideWithValue(repo)],
      ));
      await tester.pumpAndSettle();
      return repo;
    }

    testWidgets('no "newer version" banner for a form with a file field',
        (tester) async {
      await pump(tester);
      expect(find.textContaining('newer version'), findsNothing);
      expect(find.text('Site photos *', findRichText: true), findsOneWidget);
    });

    testWidgets(
        'upload keeps typed answers and the next save uses the new row version',
        (tester) async {
      final repo = await pump(tester,
          pick: (_, __) async => (path: '/tmp/x.jpg', name: 'x.jpg', size: 1000));
      await tester.enterText(find.byType(TextField).last, 'Typed before');
      await tester.tap(find.text('Add another'));
      await tester.pumpAndSettle();
      expect(repo.uploads, [('photos', 'x.jpg')]);
      expect(find.text('3 / 3 · Image, PDF'), findsOneWidget);
      expect(find.text('Typed before'), findsOneWidget); // not lost

      await tester.tap(find.text('Save draft'));
      await tester.pumpAndSettle();
      expect(repo.saves, hasLength(1));
      final (answers, rowVersion) = repo.saves.single;
      expect(answers, {'notes': 'Typed before'});
      expect(rowVersion, 4); // the upload's, not the stale 3
    });

    testWidgets('a wrong kind is refused on the device, nothing is sent',
        (tester) async {
      final repo = await pump(tester,
          pick: (_, __) async =>
              (path: '/tmp/a.docx', name: 'a.docx', size: 1000));
      await tester.tap(find.text('Add another'));
      await tester.pumpAndSettle();
      expect(repo.uploads, isEmpty);
      expect(find.text('Accepted here: Image, PDF.'), findsOneWidget);
    });

    testWidgets('a submitted form shows its files read-only', (tester) async {
      await pump(tester,
          detail: _detail(over: {
            'status': 'submitted',
            'number': 'FRM/26-27/0001',
          }));
      expect(find.text('plan.pdf'), findsOneWidget);
      expect(find.text('Add another'), findsNothing);
      expect(find.bySemanticsLabel('Remove plan.pdf'), findsNothing);
    });
  });
}
