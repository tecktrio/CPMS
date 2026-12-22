import 'dart:async';

import 'package:cpms_mobile/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/providers/inventory_provider.dart';
import 'package:cpms_mobile/providers/qc_daily_report_provider.dart';
import 'package:cpms_mobile/screens/qc/qc_today_forms_screen.dart';
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _DelayedClient extends ApiClient {
  final requests = <Completer<dynamic>>[];
  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) {
    final request = Completer<dynamic>();
    requests.add(request);
    return request.future;
  }
}

class _SavedSessionClient extends ApiClient {
  final permissions = Completer<dynamic>();
  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    if (endpoint == '/auth/me') return {'user_id': '1', 'full_name': 'Alex'};
    if (endpoint == '/tenants')
      return [
        {'tenant_id': 'a', 'company_name': 'Market'},
      ];
    if (endpoint.contains('permissions')) return permissions.future;
    return [];
  }
}

void main() {
  testWidgets('Dashboard navigation works while permissions are pending', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'cpms_auth_token': 'test',
      'cpms_active_tenant': 'a',
    });
    final api = _SavedSessionClient()..setAuthToken('test');
    await tester.pumpWidget(CpmsMobileApp(apiClient: api));
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(SkeletonRows), findsWidgets);
    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(find.text('PERSONAL DETAILS'), findsOneWidget);
    api.permissions.complete({'permissions': []});
    await tester.pumpAndSettle();
    expect(find.text('PERSONAL DETAILS'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('Overlapping item and room reads finish independently', () async {
    final api = _DelayedClient();
    final inventory = InventoryProvider(apiClient: api);
    addTearDown(inventory.dispose);
    final items = inventory.loadItems();
    final rooms = inventory.loadStoreRooms();
    expect(inventory.isLoadingItems, isTrue);
    expect(inventory.isLoadingStoreRooms, isTrue);
    api.requests[0].complete([
      {'item_id': 'a', 'item_name': 'Rice'},
    ]);
    await items;
    expect(inventory.items.single.itemName, 'Rice');
    expect(inventory.isLoadingItems, isFalse);
    expect(inventory.isLoadingStoreRooms, isTrue);
    final refresh = inventory.loadItems();
    expect(inventory.isLoadingItems, isFalse);
    api.requests[1].completeError(ApiException('Unavailable'));
    api.requests[2].complete([
      {'item_id': 'a', 'item_name': 'Rice'},
    ]);
    await Future.wait([rooms, refresh]);
    expect(inventory.isLoadingStoreRooms, isFalse);
    expect(inventory.storeRoomsError, contains('Unavailable'));
  });

  testWidgets('QC titles and navigation stay usable during independent reads', (
    tester,
  ) async {
    final api = _DelayedClient();
    final reports = QcDailyReportProvider(apiClient: api);
    addTearDown(reports.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: reports,
        child: const MaterialApp(home: QcTodayFormsScreen()),
      ),
    );
    await tester.pump();
    expect(find.text('Daily QC Completion'), findsOneWidget);
    expect(find.byType(CpmsSkeleton), findsWidgets);
    expect(find.text('Not Started'), findsNothing);
    final range = reports.loadDailyReportsRange('2026-01-01', '2026-01-02');
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pump();
    api.requests[0].complete([]);
    api.requests[1].complete([]);
    await range;
    await tester.pump();
    expect(reports.isLoadingRange, isFalse);
    expect(reports.isLoadingDay, isTrue);
    expect(find.byType(CpmsSkeleton), findsWidgets);
    api.requests[2].complete([]);
    await tester.pumpAndSettle();
    expect(find.byType(CpmsSkeleton), findsNothing);
    expect(find.text('Not Started'), findsWidgets);
  });

  testWidgets('Reduced motion displays static skeletons', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(body: SkeletonRows()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CpmsSkeleton), findsOneWidget);
  });
}
