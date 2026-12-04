import 'package:clozrapp/app/router/routes.dart';
import 'package:clozrapp/features/auth/domain/entities/module_access.dart';
import 'package:clozrapp/features/shell/domain/nav_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

/// Field Pulse sits under CRM and, as on the webapp, needs a `field_tracking`
/// grant (the drawer also drops it when `me/status/` says "not tracked").
ModuleAccess _role(Map<String, Map<String, bool>> modules) =>
    ModuleAccess.fromJson({
      'full_access': false,
      'roles': ['Field Sales'],
      'modules': {
        for (final m in modules.entries)
          m.key: {
            'label': m.key,
            'can_read': false,
            'can_create': false,
            ...m.value,
          },
      },
    });

void main() {
  final crm = navCatalog.firstWhere((e) => e.key == 'crm');
  final pulse = crm.children.firstWhere((c) => c.label == 'Field Pulse');
  Iterable<String> rows(ModuleAccess a) =>
      crm.children.where((c) => a.canAny(c.modules)).map((c) => c.label);

  test('Field Pulse opens the Field Pulse entry and is gated on field_tracking', () {
    expect(pulse.path, Routes.fieldPulse);
    expect(pulse.modules, [fieldTrackingModuleKey]);
  });

  test('a tracked member (create-only grant) sees it', () {
    final a = _role({
      'lead': {'can_read': true},
      'field_tracking': {'can_create': true},
    });
    expect(rows(a), contains('Field Pulse'));
  });

  test('a role without field_tracking does not', () {
    final a = _role({
      'lead': {'can_read': true},
      'customer': {'can_read': true},
    });
    expect(rows(a), isNot(contains('Field Pulse')));
    expect(rows(a), contains('Customers'));
  });
}
