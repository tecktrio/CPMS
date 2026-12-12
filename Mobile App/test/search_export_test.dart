import 'dart:convert';

import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/providers/purchase_order_provider.dart';
import 'package:cpms_mobile/screens/purchase_orders/manage_customers_modal.dart';
import 'package:cpms_mobile/services/data_export_service.dart';
import 'package:cpms_mobile/widgets/cpms_export_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('Table CSV preserves numbers and exports formulas as text', () {
    final csv = utf8.decode(
      DataExportService.generateTableCsv(
        ['Label', 'Temperature'],
        [
          ['=SUM(A1:A2)', '-18'],
        ],
      ),
    );
    expect(csv, contains('''"'=SUM(A1:A2)","-18"'''));
  });

  testWidgets('Customer export uses the same records as the search filter', (
    tester,
  ) async {
    final provider = _CustomerProvider();
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<PurchaseOrderProvider>.value(
        value: provider,
        child: const MaterialApp(home: ManageCustomersModal()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'North');
    await tester.pumpAndSettle();
    expect(find.text('Harbor Foods'), findsOneWidget);

    await tester.tap(find.byTooltip('Filter customer search · All fields'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'Name'));
    await tester.pumpAndSettle();
    expect(find.text('North Foods'), findsOneWidget);
    expect(find.text('Harbor Foods'), findsNothing);

    final export = tester.widget<CpmsExportButton>(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(CpmsExportButton),
      ),
    );
    expect(export.rows, [
      ['North Foods', 'Market Lane', 'Sales'],
    ]);
    final csv = utf8.decode(
      DataExportService.generateTableCsv(export.headers, export.rows),
    );
    expect(csv, contains('"North Foods","Market Lane","Sales"'));
    expect(csv, isNot(contains('Harbor Foods')));

    await tester.tap(find.byTooltip('Export Customers'));
    await tester.pumpAndSettle();
    expect(find.text('Download PDF'), findsOneWidget);
    expect(find.text('Download CSV (Excel)'), findsOneWidget);
  });
}

class _CustomerProvider extends PurchaseOrderProvider {
  _CustomerProvider() : super(apiClient: ApiClient());

  @override
  List<CustomerModel> get customers => [
    CustomerModel(
      tenantId: 'test',
      customerId: 'north',
      customerName: 'North Foods',
      address: 'Market Lane',
      contactDetails: 'Sales',
    ),
    CustomerModel(
      tenantId: 'test',
      customerId: 'harbor',
      customerName: 'Harbor Foods',
      address: 'North Street',
    ),
  ];

  @override
  Future<void> loadCustomers() async {}
}
