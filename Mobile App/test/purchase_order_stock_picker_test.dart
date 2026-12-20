import 'package:cpms_mobile/widgets/cpms_skeleton.dart';
import 'dart:async';

import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/providers/inventory_provider.dart';
import 'package:cpms_mobile/providers/tenant_provider.dart';
import 'package:cpms_mobile/screens/purchase_orders/create_purchase_order_screen.dart';
import 'package:provider/provider.dart';
import 'package:cpms_mobile/providers/purchase_order_provider.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_order_stock_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _StockClient extends ApiClient {
  final rooms = Completer<dynamic>();

  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    return switch (endpoint) {
      '/store-rooms' => rooms.future,
      '/items' => [{'item_id': 'test-id', 'item_name': 'test'}],
      _ => [],
    };
  }
}

void main() {
  testWidgets('Editing a PO uses the add form and keeps existing values', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = _StockClient()..rooms.complete([]);
    var closed = false;
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TenantProvider(apiClient: api)),
        ChangeNotifierProvider(create: (_) => InventoryProvider(apiClient: api)),
        ChangeNotifierProvider(create: (_) => PurchaseOrderProvider(apiClient: api)),
      ],
      child: MaterialApp(
        home: CreatePurchaseOrderScreen(
          existingPo: PurchaseOrderModel.fromJson({
            'po_id': 'po-123',
            'status': 'CONFIRMED',
            'po_number': 'PO-123',
            'customer_name': 'Existing customer',
            'items': [
              {
                'item_id': 'test-id', 'item_name': 'Existing item', 'cartons': 2, 'packet_per_carton': 10,
                'carton_splits': [{'cartons': 2, 'packets_per_carton': 10}],
              },
            ],
          }),
          onClose: () => closed = true,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Edit Purchase Order'), findsOneWidget);
    expect(find.text('PO-123'), findsOneWidget);
    expect(find.text('Existing customer'), findsOneWidget);
    expect(find.text('ORDER ITEMS & CARTONS'), findsOneWidget);
    expect(find.text('Existing item'), findsOneWidget);
    expect(find.text('REQUIRED'), findsOneWidget);
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    expect(closed, isTrue);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Item'));
    await tester.pumpAndSettle();
    final packets = find.byKey(const ValueKey('Packets per carton'));
    final cartons = find.byKey(const ValueKey('Cartons in group'));
    await tester.enterText(packets, '12');
    await tester.pump();
    await tester.enterText(cartons, '3');
    await tester.pumpAndSettle();
    expect(find.text('36 Packets'), findsOneWidget);
  });

  testWidgets('PO search shows live stock by room after the read completes', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = _StockClient();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TenantProvider(apiClient: api)),
        ChangeNotifierProvider(create: (_) => InventoryProvider(apiClient: api)),
        ChangeNotifierProvider(create: (_) => PurchaseOrderProvider(apiClient: api)),
      ],
      child: const MaterialApp(home: CreatePurchaseOrderScreen()),
    ));
    await tester.pumpAndSettle();
    final search = find.byWidgetPredicate((widget) =>
        widget is TextField &&
        widget.decoration?.hintText == 'Search item title or specification to add...');
    await tester.ensureVisible(search);
    await tester.enterText(search, 'test');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byWidgetPredicate((w) => w is CpmsSkeleton && w.label == 'Loading store room stock'), findsOneWidget);
    expect(find.text('No stock in store rooms (0)'), findsNothing);

    api.rooms.complete([
      {
        'store_room_id': 'cold',
        'room_name': 'Cold room 1',
        'items': [
          {'item_id': 'test-id', 'quantity': 5},
          {'item_id': 'test-id', 'quantity': 6},
        ],
      },
      {
        'store_room_id': 'dry',
        'room_name': 'Dry room',
        'items': [{'item_id': 'test-id', 'quantity': 3}],
      },
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Cold room 1: 11 packets'), findsOneWidget);
    expect(find.text('Dry room: 3 packets'), findsOneWidget);

    await tester.tap(find.widgetWithText(InkWell, 'test').last);
    await tester.pumpAndSettle();
    final packets = find.byKey(const ValueKey('Packets per carton'));
    final cartons = find.byKey(const ValueKey('Cartons in group'));
    final addGroup = find.text('Add carton group');
    await tester.ensureVisible(addGroup);
    await tester.tap(addGroup);
    await tester.pumpAndSettle();
    await tester.enterText(cartons.at(0), '2');
    await tester.pump();
    await tester.enterText(packets.at(0), '8');
    await tester.pumpAndSettle();
    await tester.ensureVisible(addGroup);
    await tester.tap(addGroup);
    await tester.pumpAndSettle();
    await tester.enterText(cartons.at(1), '2');
    await tester.pump();
    await tester.enterText(packets.at(1), '13');
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('10 (standard)'), findsNothing);
    expect(find.text('CARTONS *'), findsNothing);
    final add = find.text('Add to Table');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('14 packets of this item are available in 2 store rooms.'), findsOneWidget);
    expect(find.text('Do you want to use this stock for this PO?'), findsOneWidget);
    expect(find.text('Available packets'), findsOneWidget);
    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();

    expect(find.text('REQUIRED'), findsOneWidget);
    expect(find.text('FROM STOCK'), findsOneWidget);
    expect(find.text('REMAINING'), findsOneWidget);
    expect(find.text('0 pkts'), findsNWidgets(2));
    expect(find.text('42 pkts'), findsNWidgets(4));
    expect(find.text('8'), findsOneWidget);
    expect(find.text('13'), findsOneWidget);
    expect(find.text('Low Stock Warning'), findsNothing);
  });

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
    expect(find.text('25 packets of this item are available in 2 store rooms.'), findsOneWidget);
    expect(find.text('Dry Store'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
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
