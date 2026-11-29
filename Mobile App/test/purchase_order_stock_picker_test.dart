import 'package:cpms_mobile/providers/purchase_order_provider.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_order_stock_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('multiple rooms offer stock and cap packet selections', (tester) async {
    List<PurchaseOrderStockAllocation>? allocations;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              allocations = await Navigator.of(context).push(
                MaterialPageRoute<List<PurchaseOrderStockAllocation>>(
                  builder: (_) => const PurchaseOrderStockPicker(
                    rooms: [
                      (id: 'dry', name: 'Dry Store', packets: 20),
                      (id: 'cold', name: 'Cold Store', packets: 5),
                    ],
                    packetsPerCarton: 10,
                    orderedPackets: 100,
                    initial: [],
                  ),
                ),
              );
            },
            child: const Text('Add Item to Order'),
          ),
        ),
      ),
    ));

    await tester.tap(find.text('Add Item to Order'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dry Store has 20 packets available'), findsOneWidget);
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();

    final packetFields = find.byType(TextField);
    expect(packetFields, findsNWidgets(2));
    await tester.enterText(packetFields.at(0), '30');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(packetFields.at(0)).controller!.text, '20');
    expect(find.text('Production remaining: 80 packets across 8 cartons'), findsOneWidget);
    await tester.tap(find.byTooltip('Use one more packet from Cold Store'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(packetFields.at(1)).controller!.text, '1');

    await tester.tap(find.text('Use selected stock'));
    await tester.pumpAndSettle();
    expect(allocations!.map((entry) => entry.toJson()), [
      {'store_room_id': 'dry', 'packets': 20},
      {'store_room_id': 'cold', 'packets': 1},
    ]);
  });
}
