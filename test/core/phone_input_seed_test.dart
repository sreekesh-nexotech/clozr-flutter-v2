import 'package:clozrapp/core/models/country_code.dart';
import 'package:clozrapp/core/network/providers/country_codes_provider.dart';
import 'package:clozrapp/core/widgets/phone_controller.dart';
import 'package:clozrapp/core/widgets/phone_input_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

const _countries = [
  CountryCode(id: '1', iso2: 'IN', name: 'India', dialCode: '+91', flag: ''),
  CountryCode(id: '2', iso2: 'AE', name: 'UAE', dialCode: '+971', flag: ''),
];

/// Stands in for LeadSchemaForm: rebuilds itself from the field's onChanged,
/// which is what threw "setState() called during build" (UAT-1C) when the
/// field seeded its controller from inside its own build.
class _Form extends StatefulWidget {
  const _Form(this.controller);
  final PhoneController controller;
  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  int changes = 0;
  @override
  Widget build(BuildContext context) => PhoneInputField(
        label: 'Phone',
        controller: widget.controller,
        onChanged: () => setState(() => changes++),
      );
}

void main() {
  testWidgets('seeding a stored number does not setState a parent mid-build',
      (tester) async {
    final controller = PhoneController(initialE164: '+971501234567');
    addTearDown(controller.dispose);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        countryCodesProvider.overrideWith((ref) async => _countries),
      ],
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, __) => MaterialApp(
          home: Scaffold(body: _Form(controller)),
        ),
      ),
    ));
    // Catalog resolves → field rebuilds with countries → seed is scheduled.
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(controller.isSeeded, isTrue);
    expect(controller.iso2, 'AE');
    expect(controller.digits.text, '501234567');
  });
}
