import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/providers/inventory_provider.dart';
import 'package:cpms_mobile/providers/tenant_provider.dart';
import 'package:cpms_mobile/screens/store_rooms/store_room_item_detail_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _AdminTenant extends TenantProvider {
  _AdminTenant({required super.apiClient});

  @override
  bool get isTenantAdmin => true;
}

class _StoreRoomClient extends ApiClient {
  final deletions = <String>[];
  bool rejectRemoval = true;
  bool removed = false;

  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    return switch (endpoint) {
      '/store-rooms' => [
        {
          'store_room_id': 'room',
          'room_name': 'Dry Store',
          'items': [
            if (!removed) {'item_id': 'item', 'quantity': 3},
          ],
        },
      ],
      '/items' => [
        {'item_id': 'item', 'item_name': 'Rice'},
      ],
      _ => throw StateError('Unexpected read: $endpoint'),
    };
  }

  @override
  Future<dynamic> delete(String endpoint, {Map<String, String>? headers}) async {
    deletions.add(endpoint);
    if (rejectRemoval) throw ApiException('Removal rejected');
    removed = true;
  }
}

void main() {
  testWidgets('visible Remove action confirms and removes only the room assignment', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final api = _StoreRoomClient();
    final inventory = InventoryProvider(apiClient: api);
    addTearDown(inventory.dispose);
    await inventory.loadStoreRooms();
    await inventory.loadItems();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<InventoryProvider>.value(value: inventory),
          ChangeNotifierProvider<TenantProvider>(
            create: (_) => _AdminTenant(apiClient: api),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const StoreRoomItemDetailScreen(
                      storeRoomId: 'room',
                      itemId: 'item',
                    ),
                  ),
                ),
                child: const Text('Open item'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open item'));
    await tester.pumpAndSettle();

    Future<void> openConfirmation() async {
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(find.text('Remove from Store Room?'), findsOneWidget);
    }

    await openConfirmation();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(api.deletions, isEmpty);

    await openConfirmation();
    await tester.tap(find.text('Remove Item'));
    await tester.pumpAndSettle();
    expect(find.text('Removal rejected'), findsOneWidget);
    expect(inventory.storeRooms.single.items.single.itemId, 'item');

    api.rejectRemoval = false;
    await openConfirmation();
    await tester.tap(find.text('Remove Item'));
    await tester.pumpAndSettle();
    expect(find.text('Open item'), findsOneWidget);
    expect(api.deletions, List.filled(2, '/store-rooms/room/items/item'));
    expect(inventory.storeRooms.single.items, isEmpty);
    expect(inventory.items.single.itemId, 'item');
  });
}
