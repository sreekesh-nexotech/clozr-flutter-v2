import 'package:clozrapp/core/network/api_service.dart';
import 'package:clozrapp/core/network/app_error.dart';
import 'package:clozrapp/features/document_scan/application/doc_scan_providers.dart';
import 'package:clozrapp/features/document_scan/application/scan_prefill.dart';
import 'package:clozrapp/features/document_scan/domain/doc_scan.dart';
import 'package:clozrapp/features/document_scan/infrastructure/doc_scan_remote_ds.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockApi extends Mock implements ApiService {}

/// A data source whose answers are scripted, so the runner's upload-then-poll
/// loop can be driven without a network.
class _FakeRemote extends DocScanRemoteDataSource {
  _FakeRemote({this.startError, required this.polls}) : super(_MockApi());

  final AppError? startError;

  /// One entry per poll: a [ScanResult] to answer or an [AppError] to throw.
  final List<Object> polls;
  int pollCount = 0;
  bool? sentForUpdate;
  String? sentLeadId;

  @override
  Future<String> startScan({
    required String templateKey,
    required ScanFile front,
    ScanFile? back,
    String password = '',
    required bool forUpdate,
    String? leadId,
  }) async {
    sentForUpdate = forUpdate;
    sentLeadId = leadId;
    if (startError != null) throw startError!;
    return 'scan-1';
  }

  @override
  Future<ScanResult> fetchScan(String scanId) async {
    final next = polls[pollCount++];
    if (next is AppError) throw next;
    return next as ScanResult;
  }
}

const _front = ScanFile(path: '/tmp/pan.jpg', name: 'pan.jpg', size: 2048);

ScannedField _f(String target, String value,
        {String? label, bool low = false}) =>
    ScannedField(
        target: target,
        label: label ?? target,
        value: value,
        lowConfidence: low);

void main() {
  group('ScanResult.fromJson', () {
    test('reads a finished scan', () {
      final r = ScanResult.fromJson({
        'scan_id': 'abc',
        'status': 'done',
        'template': {'key': 'pan', 'name': 'PAN card', 'version': 3},
        'fields': [
          {
            'source_field': 'first_name',
            'label': 'First name',
            'target': 'first_name',
            'target_label': 'First name',
            'value': 'Priya',
            'confidence': 0.91,
            'low_confidence': false,
          },
          {
            'source_field': 'pin',
            'label': 'PIN',
            'target': 'billing_pincode',
            'value': 682001, // a number on the wire
            'low_confidence': true,
          },
          // No value and no target: both dropped.
          {'target': 'email', 'value': ''},
          {'target': '', 'value': 'x'},
        ],
        'unmapped': ["Father's name"],
        'not_found': ['Date of birth'],
        'warnings': ['Check the values carefully.'],
      })!;
      expect(r.status, ScanStatus.done);
      expect(r.templateKey, 'pan');
      expect(r.templateName, 'PAN card');
      expect(r.fields.map((f) => f.target), ['first_name', 'billing_pincode']);
      expect(r.fields[1].value, '682001');
      expect(r.fields[1].label, 'PIN'); // falls back to the document label
      expect(r.fields[1].lowConfidence, isTrue);
      expect(r.unmapped, ["Father's name"]);
      expect(r.notFound, ['Date of birth']);
      expect(r.warnings, ['Check the values carefully.']);
    });

    test('reads a failed scan and rejects an unknown shape', () {
      final failed = ScanResult.fromJson(
          {'status': 'failed', 'error': 'The document could not be read.'})!;
      expect(failed.status, ScanStatus.failed);
      expect(failed.error, 'The document could not be read.');
      expect(ScanResult.fromJson({'status': 'weird'}), isNull);
      expect(ScanResult.fromJson('nope'), isNull);
    });
  });

  test('DocTemplate.fromJson reads pages and skips a keyless row', () {
    final t = DocTemplate.fromJson({
      'key': 'aadhaar',
      'name': 'Aadhaar card',
      'description': 'Front and back',
      'pages': ['front', 'back'],
    })!;
    expect(t.needsBack, isTrue);
    expect(DocTemplate.fromJson({'key': 'pan', 'name': 'PAN'})!.needsBack,
        isFalse);
    expect(DocTemplate.fromJson({'name': 'No key'}), isNull);
  });

  test('scanFileProblem enforces type and the 10 MB limit', () {
    expect(scanFileProblem('pan.JPG', 1000), '');
    expect(scanFileProblem('bill.pdf', 1000), '');
    expect(scanFileProblem('notes.docx', 1000), isNotEmpty);
    expect(scanFileProblem('pan.png', 0), 'This file is empty.');
    expect(scanFileProblem('pan.png', kScanMaxBytes + 1),
        'The file is larger than 10 MB.');
  });

  group('toAddFormPrefill', () {
    final fields = [
      _f('first_name', 'Priya'),
      _f('last_name', 'Nair', low: true),
      _f('mobile_no', '9847000000'),
      _f('billing_pincode', '682001'),
      _f('billing_city', 'Kochi'),
      _f('phone', '9847011111'),
      _f('custom_fields.date_of_birth', '1990-04-12'),
      _f('custom_fields.ward', '12', low: true),
    ];

    test('folds first and last name into the single Lead Name input', () {
      final p = toAddFormPrefill(fields, {
        'lead_name',
        'mobile_no',
        'billing_pincode',
        'custom_fields.date_of_birth',
      });
      expect(p.values, {
        'lead_name': 'Priya Nair',
        'mobile_no': '9847000000',
        'billing_pincode': '682001',
        'custom_fields.date_of_birth': '1990-04-12',
      });
      // Not on the form: still saved. A phone gets its dial code.
      expect(
          p.extraStandard, {'billing_city': 'Kochi', 'phone': '+919847011111'});
      expect(p.extraCustom, {'ward': '12'});
      expect(p.lowConfidence, {'lead_name', 'custom_fields.ward'});
    });

    test('falls back to the whole name when there are no parts', () {
      final p =
          toAddFormPrefill([_f('lead_name', 'Priya Nair')], {'lead_name'});
      expect(p.values, {'lead_name': 'Priya Nair'});
    });

    test('keeps name parts as extras when the form has no Lead Name input', () {
      final p = toAddFormPrefill(fields, {'mobile_no'});
      expect(p.values, {'mobile_no': '9847000000'});
      expect(p.extraStandard['first_name'], 'Priya');
      expect(p.extraStandard['last_name'], 'Nair');
    });

    test('summary lists filled inputs, then values the form does not show', () {
      final p = toAddFormPrefill(fields, {'lead_name', 'mobile_no'});
      final items = scanSummaryItems(fields, p, {'lead_name', 'mobile_no'},
          (name) => name == 'lead_name' ? 'Lead Name' : 'Contact phone');
      expect(items.where((i) => i.shown).map((i) => i.label),
          ['Lead Name', 'Contact phone']);
      expect(items.firstWhere((i) => i.label == 'Lead Name').low, isTrue);
      final hidden = items.where((i) => !i.shown).toList();
      expect(hidden.map((i) => i.label), [
        'billing_pincode',
        'billing_city',
        'phone',
        'custom_fields.date_of_birth',
        'custom_fields.ward',
      ]);
      expect(hidden.last.low, isTrue);
    });
  });

  group('update from a scan', () {
    final row = <String, dynamic>{
      'first_name': 'Priya',
      'last_name': '',
      'mobile_no': '+91 98470 00000',
      'billing_city': 'Ernakulam',
      'billing_pincode': null,
      'updated_at': '2026-12-02T10:00:00Z',
      'custom_fields': {'ward': '7', 'site': 'North'},
    };
    final fields = [
      _f('first_name', 'priya'), // same, ignoring case
      _f('last_name', 'Nair'), // lead has none
      _f('mobile_no', '9847000000'), // same number, different shape
      _f('billing_city', 'Kochi'), // differs, read clearly
      _f('billing_pincode', '682001', low: true), // empty on the lead
      _f('custom_fields.ward', '12', low: true), // differs, hard to read
      _f('phone', '9847011111'),
    ];

    test('leaves out matching values and pre-ticks the safe ones', () {
      final rows = toDiffRows(fields, row);
      expect(rows.map((r) => r.target), [
        'last_name',
        'billing_city',
        'billing_pincode',
        'custom_fields.ward',
        'phone',
      ]);
      final ticked = {
        for (final r in rows)
          if (r.defaultChecked) r.target,
      };
      // Empty-on-the-lead rows are ticked even when hard to read; a
      // hard-to-read value that would replace something is not.
      expect(ticked, {'last_name', 'billing_city', 'billing_pincode', 'phone'});
      expect(rows.firstWhere((r) => r.target == 'custom_fields.ward').current,
          '7');
    });

    test('a field the record does not carry is unknown, not empty', () {
      // The org's layout hides the address and the name parts: the record has
      // only the one Lead Name.
      final narrow = <String, dynamic>{
        'lead_name': 'Priya Nair',
        'email': null,
        'custom_fields': {'site': 'North'},
      };
      final rows = toDiffRows([
        _f('first_name', 'PRIYA'), // matches the name's first word
        _f('last_name', 'Menon'), // differs from the rest of the name
        _f('email', 'priya@example.com'), // carried, empty
        _f('billing_city', 'Kochi'), // not carried
        _f('billing_pincode', '682001', low: true), // not carried, hard to read
        _f('custom_fields.ward', '12'), // custom field not carried
      ], narrow);
      expect(rows.map((r) => r.target), [
        'last_name',
        'email',
        'billing_city',
        'billing_pincode',
        'custom_fields.ward',
      ]);
      final byTarget = {for (final r in rows) r.target: r};
      expect(byTarget['last_name']!.known, isTrue);
      expect(byTarget['last_name']!.current, 'Nair');
      expect(byTarget['email']!.known, isTrue);
      expect(byTarget['billing_city']!.known, isFalse);
      expect(byTarget['billing_city']!.defaultChecked, isTrue);
      // Never pre-ticked: a hard-to-read value over one that cannot be seen.
      expect(byTarget['billing_pincode']!.known, isFalse);
      expect(byTarget['billing_pincode']!.defaultChecked, isFalse);
      expect(byTarget['custom_fields.ward']!.known, isFalse);
    });

    test('builds one PATCH from the ticked rows', () {
      final rows = toDiffRows(fields, row);
      final patch = toUpdatePatch(
        rows,
        {'billing_city', 'custom_fields.ward', 'phone'},
        row,
        templateKey: 'pan',
        consent: true,
      );
      expect(patch, {
        'billing_city': 'Kochi',
        'phone': '+919847011111',
        // Stored custom values the scan did not touch are kept.
        'custom_fields': {'ward': '12', 'site': 'North'},
        'scan_source': 'pan',
        'scan_consent': true,
      });
    });

    test(
        'sends no consent key when the box was not ticked, nothing when '
        'no row is ticked', () {
      final rows = toDiffRows(fields, row);
      final patch = toUpdatePatch(rows, {'billing_city'}, row,
          templateKey: 'pan', consent: false);
      expect(patch, {'billing_city': 'Kochi', 'scan_source': 'pan'});
      expect(toUpdatePatch(rows, {}, row, templateKey: 'pan', consent: true),
          isEmpty);
    });
  });

  group('runDocumentScan', () {
    const done = ScanResult(status: ScanStatus.done, templateKey: 'pan');
    const running = ScanResult(status: ScanStatus.running);

    Future<ScanResult> run(_FakeRemote remote,
            {List<ScanPhase>? phases,
            bool Function()? isCancelled,
            Duration timeout = const Duration(seconds: 5),
            bool forUpdate = false,
            String? leadId}) =>
        runDocumentScan(
          remote,
          templateKey: 'pan',
          front: _front,
          forUpdate: forUpdate,
          leadId: leadId,
          onPhase: phases?.add,
          isCancelled: isCancelled,
          pollInterval: Duration.zero,
          timeout: timeout,
        );

    test('uploads, then polls until the read is done', () async {
      final remote = _FakeRemote(polls: [running, running, done]);
      final phases = <ScanPhase>[];
      final result =
          await run(remote, phases: phases, forUpdate: true, leadId: 'L1');
      expect(result.status, ScanStatus.done);
      expect(remote.pollCount, 3);
      expect(phases, [ScanPhase.uploading, ScanPhase.reading]);
      expect(remote.sentForUpdate, isTrue);
      expect(remote.sentLeadId, 'L1');
    });

    test('reports a refused upload in the server\'s words', () async {
      final remote = _FakeRemote(
        startError: const AppError(
            type: AppErrorType.validation,
            message: 'template_key: This document type is not turned on.',
            statusCode: 400,
            fieldErrors: {
              'template_key': ['This document type is not turned on.']
            }),
        polls: const [],
      );
      await expectLater(
          run(remote),
          throwsA(isA<ScanFailure>().having((e) => e.message, 'message',
              'This document type is not turned on.')));
    });

    test('reports a failed read, with a default when the server gives none',
        () async {
      await expectLater(
          run(_FakeRemote(polls: const [
            ScanResult(status: ScanStatus.failed, error: 'Too blurry.')
          ])),
          throwsA(isA<ScanFailure>()
              .having((e) => e.message, 'message', 'Too blurry.')));
      await expectLater(
          run(_FakeRemote(
              polls: const [ScanResult(status: ScanStatus.failed)])),
          throwsA(isA<ScanFailure>()
              .having((e) => e.message, 'message', kScanUnreadable)));
    });

    test('gives up when the read takes too long', () async {
      final remote = _FakeRemote(polls: List.filled(50, running));
      await expectLater(
          run(remote, timeout: Duration.zero),
          throwsA(isA<ScanFailure>().having(
              (e) => e.message, 'message', contains('taking too long'))));
    });

    test('stops quietly once the sheet has gone', () async {
      var closed = false;
      final remote = _FakeRemote(polls: [running, running, done]);
      final future = run(remote, isCancelled: () => closed);
      closed = true;
      await expectLater(future, throwsA(isA<ScanCancelled>()));
      expect(remote.pollCount, 0);
    });
  });
}
