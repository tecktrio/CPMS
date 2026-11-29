import 'dart:async';

import 'package:cpms_mobile/core/constants/api_constants.dart';
import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/providers/inventory_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ServerClient extends ApiClient {
  var read = Completer<dynamic>();
  var write = Completer<dynamic>();
  final requests = <String>[];

  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) {
    requests.add('GET $endpoint');
    return read.future;
  }

  @override
  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) {
    requests.add('POST $endpoint');
    return write.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const endpoint = '/purchase-orders';

  test(
    'legacy saved pages are ignored and current data comes from GET',
    () async {
      SharedPreferences.setMockInitialValues({
        'cpms_page_v1/${Uri.encodeComponent(ApiConstants.baseUrl)}/packer/one/%2Fpurchase-orders': '["old order"]',
      });
      final client = _ServerClient()
        ..setAuthToken('header.eyJzdWIiOiJwYWNrZXIifQ.signature')
        ..setActiveTenantId('one');
      final visible = <Object?>[];
      final load = client.loadPage(endpoint, onData: visible.add);
      expect(visible, isEmpty);
      client.read.complete(['current order']);
      await load;
      expect(visible, [
        ['current order'],
      ]);
      expect(client.requests, ['GET $endpoint']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), hasLength(1));
    },
  );

  test(
    'refresh clears unavailable results and recovers from the server',
    () async {
      final client = _ServerClient();
      var visible = <String>[];
      final load = client.loadPage(
        endpoint,
        refreshGroup: 'orders',
        onData: (data) => visible = List<String>.from(data as List),
        onReadError: (_) => visible = [],
      );
      client.read.complete(['current']);
      await load;
      expect(visible, ['current']);

      client.read = Completer<dynamic>();
      final refresh = client.refreshLoadedPages();
      client.read.completeError(ApiException('Offline'));
      await refresh;
      expect(visible, isEmpty);

      client.read = Completer<dynamic>()..complete(['current']);
      await client.refreshLoadedPages();
      expect(visible, ['current']);
    },
  );

  test('an in-flight response is ignored after a tenant switch', () async {
    final client = _ServerClient()..setActiveTenantId('one');
    final visible = <Object?>[];
    final load = client.loadPage(endpoint, onData: visible.add);
    client.setActiveTenantId('two');
    client.read.complete(['private order']);
    await load;
    expect(visible, isEmpty);
  });

  test(
    'inventory waits for the server write before reading the list',
    () async {
      final client = _ServerClient();
      final inventory = InventoryProvider(apiClient: client);
      addTearDown(inventory.dispose);
      final save = inventory.createStoreRoom(roomName: 'Server room');
      expect(client.requests, ['POST /store-rooms']);
      expect(inventory.storeRooms, isEmpty);

      client.write.complete(null);
      client.read.complete([
        {'store_room_id': 'server-id', 'room_name': 'Server room'},
      ]);
      expect(await save, isTrue);
      expect(client.requests, ['POST /store-rooms', 'GET /store-rooms']);
      expect(inventory.storeRooms.single.storeRoomId, 'server-id');
    },
  );

  test(
    'rejected inventory writes surface the error without adding a room',
    () async {
      final client = _ServerClient();
      final inventory = InventoryProvider(apiClient: client);
      addTearDown(inventory.dispose);
      final save = inventory.createStoreRoom(roomName: 'Rejected');
      client.write.completeError(ApiException('Rejected', statusCode: 403));
      expect(await save, isFalse);
      expect(inventory.errorMessage, 'Rejected');
      expect(inventory.storeRooms, isEmpty);
      expect(client.requests, ['POST /store-rooms']);
    },
  );
}
