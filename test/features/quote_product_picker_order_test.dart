// The quote builder's product picker lists the catalog A–Z by name, as the
// web builder does (`GET /crm/products/options/` orders by `product_name`,
// `product_id`).
//
// It used to keep the catalog's newest-first order, so on Solar Master's
// catalog the early "On-grid 3 kW Economy" package sat at #47 of 59, twenty
// rows below the rest of the On-grid packages — the client reported it as
// "missing from the dropdown". Names below are that catalog, in the order
// `GET /crm/products/` returns them.
import 'package:flutter_test/flutter_test.dart';

import 'package:clozrapp/features/crm/application/quote_builder/quote_lines.dart';
import 'package:clozrapp/features/crm/domain/entities/product.dart';

Product _p(String id, String name) => Product(
      id: id,
      name: name,
      kind: 'package',
      cat: '',
      hsn: '',
      unit: '',
      price: '',
      gst: 0,
      gstAmt: '',
      gross: '',
      deals: 0,
      revenue: '',
      revNum: 0,
      avg: '',
      active: true,
    );

void main() {
  // Newest first, as the list endpoint answers.
  final catalog = [
    _p('a1', 'SolarEdge 8 kW Premium Non-DCR'),
    _p('a2', 'On-grid 5 kW Economy'),
    _p('a3', 'On-grid 3 kW Economy Non-DCR'),
    _p('a4', 'Hybrid 3.3 kW Premium'),
    _p('a5', 'Micro Inverter 5 kW Premium'),
    _p('a6', 'On-grid 3 kW Economy'),
    _p('a7', 'Solar Panel — Renew / Adani 545 Wp DCR'),
  ];

  test('lists A–Z by name, like the web picker', () {
    expect(sortedForPicker(catalog).map((p) => p.name), [
      'Hybrid 3.3 kW Premium',
      'Micro Inverter 5 kW Premium',
      'On-grid 3 kW Economy',
      'On-grid 3 kW Economy Non-DCR',
      'On-grid 5 kW Economy',
      'Solar Panel — Renew / Adani 545 Wp DCR',
      'SolarEdge 8 kW Premium Non-DCR',
    ]);
  });

  test('"On-grid 3 kW Economy" sits with the rest of its family', () {
    final names = sortedForPicker(catalog).map((p) => p.name).toList();
    final i = names.indexOf('On-grid 3 kW Economy');
    expect(names[i + 1], 'On-grid 3 kW Economy Non-DCR');
  });

  test('case-insensitive, ties broken by id, input left untouched', () {
    final mixed = [
      _p('z', 'beta'),
      _p('b', 'Alpha'),
      _p('a', 'alpha'),
    ];
    expect(sortedForPicker(mixed).map((p) => p.id), ['a', 'b', 'z']);
    expect(mixed.map((p) => p.id), ['z', 'b', 'a']);
  });
}
