// Custom **Date & Time** fields (e.g. the org's "Site visited on").
//
// `ViewColumn` used to fold a custom `datetime` into `date` (copying the
// webapp's control map). That one line made the field date-only on every
// lead/customer detail row and list card, gave Add/Edit Lead/Customer/Task a
// date-only picker whose `YYYY-MM-DD` then failed the form's own "Must be a
// date and time" check, and — on an edit — overwrote the stored time with
// midnight. Shapes below are the live backend's.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clozrapp/features/crm/application/customer_detail_rules.dart';
import 'package:clozrapp/features/crm/application/leads_columns.dart';
import 'package:clozrapp/features/crm/application/record_rows.dart';
import 'package:clozrapp/features/crm/application/schema_columns.dart';
import 'package:clozrapp/features/crm/domain/entities/lead.dart';
import 'package:clozrapp/features/crm/domain/entities/view_schema.dart';
import 'package:clozrapp/features/crm/infrastructure/data_sources/remote/audit_log_remote_ds.dart';
import 'package:clozrapp/features/crm/presentation/components/lead_schema_form.dart';

/// `GET /crm/leads/schema/` → `all_fields.columns[…]` for the field.
const _siteVisitedColumn = {
  'name': 'custom_fields.site_visited_on',
  'label': 'Site visited on',
  'order': 73,
  'visible': true,
  'in_fields': true,
  'field_info': {
    'name': 'custom_fields.site_visited_on',
    'label': 'Site visited on',
    'type': 'datetime',
    'is_custom': true,
    'is_required': false,
    'editable': true,
  },
};

ViewColumn _column() => ViewColumn.fromJson(_siteVisitedColumn)!;

ViewSchema _schema() => ViewSchema.fromResponse({
      'all_fields': {
        'columns': [_siteVisitedColumn]
      },
    });

Lead _lead(Object? value) => Lead(
      id: 'L1',
      name: 'test',
      initials: 'TE',
      company: '',
      project: '',
      value: '₹0',
      valueNum: 0,
      status: 'new',
      statusDays: 0,
      score: 0,
      source: '',
      owner: '',
      team: const [],
      phone: '',
      email: '',
      website: '',
      industry: '',
      location: '',
      createdOn: '',
      time: '',
      lastFu: '',
      notif: 0,
      customFields: {'site_visited_on': value},
    );

void main() {
  group('the column keeps its Date & Time type', () {
    test('custom datetime is no longer folded into date', () {
      final c = _column();
      expect(c.isCustom, isTrue);
      expect(c.type, 'datetime');
      expect(c.customType, 'datetime');
      // A plain custom date is untouched.
      final date = ViewColumn.fromJson({
        ..._siteVisitedColumn,
        'field_info': {
          ...(_siteVisitedColumn['field_info'] as Map),
          'type': 'date',
        },
      })!;
      expect(date.type, 'date');
    });
  });

  group('display keeps the time', () {
    test('lead detail row', () {
      expect(recordValueText('2026-12-01T05:30:00', _column().type),
          '01/12/2026, 05:30');
    });

    test('lead list / card text', () {
      expect(leadColumnText(_lead('2026-12-01T17:45:00'), _column()),
          '01/12/2026, 17:45');
      expect(leadColumnText(_lead(null), _column()), isNull);
    });

    test('generic raw-row cards (customers, tasks, products)', () {
      expect(
          rawColumnText({
            'custom_fields.site_visited_on': '2026-12-01T05:30:00',
          }, _column()),
          '01/12/2026, 05:30');
      // Other timestamps are still shortened to their date, as before.
      final created = ViewColumn.fromJson({
        'name': 'created_at',
        'label': 'Created',
        'order': 1,
        'visible': true,
        'field_info': {'name': 'created_at', 'type': 'datetime'},
      })!;
      expect(rawColumnText({'created_at': 'x'}, created), 'x');
    });

    test('customer detail row shows the time and edits as datetime', () {
      final fields = buildCustomerInfoFields(
        row: {
          'custom_fields': {'site_visited_on': '2026-12-01T05:30:00'},
        },
        columns: [_column()],
        editable: true,
      ).info;
      final f = fields.singleWhere((f) => f.label == 'Site visited on');
      expect(f.value, '01/12/2026, 05:30');
      expect(f.kind, InfoEditKind.datetime);
      expect(f.editValue, '2026-12-01T05:30:00');
    });

    test('a date-only value in a datetime field still reads as a date', () {
      final f = buildCustomerInfoFields(
        row: {
          'custom_fields': {'site_visited_on': '2026-12-01'},
        },
        columns: [_column()],
        editable: true,
      ).info.singleWhere((f) => f.label == 'Site visited on');
      expect(f.value, '01/12/2026');
    });

    test('customer write sends the date and time under custom_fields', () {
      final f = buildCustomerInfoFields(
        row: {
          'custom_fields': {'site_visited_on': '2026-12-01T05:30:00'},
        },
        columns: [_column()],
        editable: true,
      ).info.singleWhere((f) => f.label == 'Site visited on');
      expect(customerFieldPatch(f, '2026-12-03T17:45'), {
        'custom_fields': {'site_visited_on': '2026-12-03T17:45'},
      });
      expect(customerFieldPatch(f, ''), {
        'custom_fields': {'site_visited_on': null},
      });
    });
  });

  group('activity log', () {
    test('a custom_fields change reads per field, not as JSON', () {
      final line = AuditLogRemoteDataSource.formatAuditDiff({
        'diff': [
          {
            'new': '{"site_visited_on": "2026-12-01T05:30:00"}',
            'old': '{"site_visited_on": "2026-12-01T00:30:00"}',
            'field': 'custom_fields',
            'label': 'Custom fields',
          }
        ],
      });
      expect(line, 'Site visited on: 01/12/2026, 00:30 → 01/12/2026, 05:30');
    });

    test('a newly set custom field and an unchanged one', () {
      final line = AuditLogRemoteDataSource.formatAuditDiff({
        'diff': [
          {
            'new': '{"site_visited_on": "2026-12-01T10:00:00", "zone": "A"}',
            'old': '{"zone": "A"}',
            'field': 'custom_fields',
            'label': 'Custom fields',
          }
        ],
      });
      expect(line, 'Site visited on: — → 01/12/2026, 10:00');
    });

    test('an ordinary related-record change still reads by name', () {
      final line = AuditLogRemoteDataSource.formatAuditDiff({
        'diff': [
          {
            'old': {'name': 'Asha'},
            'new': {'name': 'Ravi'},
            'field': 'owner',
            'label': 'Owner',
          }
        ],
      });
      expect(line, 'Owner: Asha → Ravi');
    });
  });

  group('Add / Edit form (LeadSchemaForm)', () {
    setUp(() {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1170, 2532);
      view.devicePixelRatio = 3;
    });
    tearDown(() {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.resetPhysicalSize();
      view.resetDevicePixelRatio();
    });

    Future<(LeadSchemaFormState, List<int>)> pump(WidgetTester tester,
        {Map<String, dynamic>? row}) async {
      final key = GlobalKey<LeadSchemaFormState>();
      final changes = <int>[];
      await tester.pumpWidget(ProviderScope(
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, __) => MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: LeadSchemaForm(
                  key: key,
                  schema: _schema(),
                  row: row,
                  diffAgainstRow: row != null,
                  // As Add/Edit Lead, Customer and Task pass it.
                  includeCustomFields: true,
                  onValueChanged: () => changes.add(1),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return (key.currentState!, changes);
    }

    Future<void> pickDay(WidgetTester tester, String day) async {
      await tester.tap(find.text(day));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    testWidgets('picking a date then a time stores both, and validates',
        (tester) async {
      final (state, changes) = await pump(tester);
      await tester.tap(find.text('Select site visited on…'),
          warnIfMissed: false);
      await tester.pumpAndSettle();
      await pickDay(tester, '15');
      // The time picker now follows the date picker.
      expect(find.byType(TimePickerDialog), findsOneWidget);
      // Type 17:45 in the picker's input mode.
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      final boxes = find.descendant(
          of: find.byType(TimePickerDialog), matching: find.byType(TextField));
      await tester.enterText(boxes.at(0), '5');
      await tester.enterText(boxes.at(1), '45');
      final pm = find.text('PM');
      if (pm.evaluate().isNotEmpty) await tester.tap(pm);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final ym =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-15T17:45:00';
      expect(state.payload['custom_fields'], {'site_visited_on': ym});
      expect(state.validate(), isEmpty);
      expect(changes, isNotEmpty);
      expect(find.textContaining('15/'), findsOneWidget);
      expect(find.textContaining('17:45'), findsOneWidget);
    });

    testWidgets('edit: re-picking only the day keeps the stored time',
        (tester) async {
      final (state, _) = await pump(tester, row: {
        'custom_fields': {'site_visited_on': '2026-12-01T05:30:00'},
      });
      // Seeded with date AND time.
      expect(find.text('01/12/2026 · 05:30'), findsOneWidget);
      expect(state.payload, isEmpty);

      await tester.tap(find.text('01/12/2026 · 05:30'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await pickDay(tester, '3');
      // Dismiss the time picker without choosing.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(state.payload['custom_fields'],
          {'site_visited_on': '2026-12-03T05:30:00'});
      expect(state.validate(), isEmpty);
    });
  });
}
