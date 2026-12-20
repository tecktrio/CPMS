import 'package:cpms_mobile/screens/production/production_status_dialogs.dart';
import 'package:cpms_mobile/widgets/export_options_dialog.dart';

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:cpms_mobile/models/qc_daily_form_definitions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cpms_mobile/providers/auth_provider.dart';
import 'package:cpms_mobile/providers/department_provider.dart';
import 'package:cpms_mobile/providers/emergency_contacts_provider.dart';
import 'package:cpms_mobile/providers/inventory_provider.dart';
import 'package:cpms_mobile/providers/production_provider.dart';
import 'package:cpms_mobile/providers/purchase_order_provider.dart';
import 'package:cpms_mobile/providers/qc_daily_report_provider.dart';
import 'package:cpms_mobile/providers/tenant_provider.dart';
import 'package:cpms_mobile/screens/auth/forgot_password_screen.dart';
import 'package:cpms_mobile/screens/auth/otp_verification_screen.dart';
import 'package:cpms_mobile/screens/auth/sign_in_screen.dart';
import 'package:cpms_mobile/screens/auth/sign_up_screen.dart';
import 'package:cpms_mobile/screens/dashboard/dashboard_screen.dart';
import 'package:cpms_mobile/screens/dashboard/department_alerts_page.dart';
import 'package:cpms_mobile/screens/dashboard/department_workspace.dart';
import 'package:cpms_mobile/screens/dashboard/full_screen_signage_screen.dart';
import 'package:cpms_mobile/screens/dashboard/manage_emergency_contacts_modal.dart';
import 'package:cpms_mobile/screens/departments/add_tenant_user_dialog.dart';
import 'package:cpms_mobile/screens/departments/add_tenant_user_screen.dart';
import 'package:cpms_mobile/screens/departments/available_staff_picker.dart';
import 'package:cpms_mobile/screens/departments/create_department_dialog.dart';
import 'package:cpms_mobile/screens/departments/create_department_screen.dart';
import 'package:cpms_mobile/screens/departments/departments_hub_screen.dart';
import 'package:cpms_mobile/screens/departments/departments_list_screen.dart';
import 'package:cpms_mobile/screens/departments/edit_department_screen.dart';
import 'package:cpms_mobile/screens/departments/tenant_user_detail_screen.dart';
import 'package:cpms_mobile/screens/departments/update_user_departments_screen.dart';
import 'package:cpms_mobile/screens/items/create_item_dialog.dart';
import 'package:cpms_mobile/screens/items/create_item_screen.dart';
import 'package:cpms_mobile/screens/items/edit_item_screen.dart';
import 'package:cpms_mobile/screens/items/item_detail_screen.dart';
import 'package:cpms_mobile/screens/items/items_hub_screen.dart';
import 'package:cpms_mobile/screens/items/items_list_screen.dart';
import 'package:cpms_mobile/screens/items/manage_item_categories_modal.dart';
import 'package:cpms_mobile/screens/items/manage_packaging_materials_modal.dart';
import 'package:cpms_mobile/screens/production/order_account_detail_screen.dart';
import 'package:cpms_mobile/screens/production/order_work_screen.dart';
import 'package:cpms_mobile/screens/production/production_hub_screen.dart';
import 'package:cpms_mobile/screens/purchase_orders/carton_breakdown_table.dart';
import 'package:cpms_mobile/screens/purchase_orders/carton_split_table.dart';
import 'package:cpms_mobile/screens/purchase_orders/create_purchase_order_screen.dart';
import 'package:cpms_mobile/screens/purchase_orders/manage_customers_modal.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_order_detail_screen.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_order_export_screen.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_order_stock_picker.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_orders_list_screen.dart';
import 'package:cpms_mobile/screens/qc/qc_daily_form_screen.dart';
import 'package:cpms_mobile/screens/qc/qc_daily_reports_list_screen.dart';
import 'package:cpms_mobile/screens/qc/qc_today_forms_screen.dart';
import 'package:cpms_mobile/screens/splash/splash_screen.dart';
import 'package:cpms_mobile/screens/store_rooms/create_store_room_dialog.dart';
import 'package:cpms_mobile/screens/store_rooms/create_store_room_screen.dart';
import 'package:cpms_mobile/screens/store_rooms/store_room_detail_screen.dart';
import 'package:cpms_mobile/screens/store_rooms/store_room_item_detail_screen.dart';
import 'package:cpms_mobile/screens/store_rooms/store_rooms_hub_screen.dart';
import 'package:cpms_mobile/screens/store_rooms/store_rooms_list_screen.dart';
import 'package:cpms_mobile/screens/tenant/tenant_selector_screen.dart';
import 'package:cpms_mobile/widgets/success_screen.dart';

class _ThemeClient extends ApiClient {
  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    if (endpoint.startsWith('/order-work/accounts/')) {
      return {'order': _po, 'names': <String, dynamic>{}};
    }
    if (endpoint == '/order-work/staff') {
      return {
        'supervisors': [
          {'user_id': '1', 'name': 'Alex Lee'},
        ],
      };
    }
    if (endpoint.startsWith('/order-work')) return [_po];
    return [];
  }
}

const _po = {
  'tenant_id': 'test',
  'editable': true,
  'po_id': '1',
  'po_number': 'PO-101',
  'customer_name': 'Market',
  'po_date': '2026-12-01',
  'status': 'CONFIRMED',
  'items': [
    {
      'item_id': '1',
      'item_name': 'Rice',
      'cartons': 10,
      'total_packets': 100,
      'packets_per_carton': 10,
    },
  ],
};

class _ThemeTenant extends TenantProvider {
  _ThemeTenant({required super.apiClient});
  @override
  bool get hasLoadedPermissions => true;
  @override
  bool hasPermission(String permissionId) => true;
  @override
  String get selectedDepartmentName => 'Production Manager';
  @override
  TenantOption get activeTenant =>
      TenantOption(tenantId: 'test', companyName: 'Market', isAdmin: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final sdk = Platform.environment['FLUTTER_ROOT']!;
    for (final name in ['Roboto', 'MaterialIcons']) {
      final loader = FontLoader(name);
      for (final file
          in name == 'Roboto'
              ? ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']
              : ['MaterialIcons-Regular.otf']) {
        loader.addFont(
          File('$sdk/bin/cache/artifacts/material_fonts/$file')
              .readAsBytes()
              .then((data) => ByteData.sublistView(data)),
        );
      }
      await loader.load();
    }
  });
  final room = StoreRoomModel.fromJson({
    'store_room_id': '1',
    'name': 'Main room',
  });
  final item = ItemModel.fromJson({'item_id': '1', 'item_name': 'Rice'});
  final po = PurchaseOrderModel.fromJson(_po);
  const groups = [PurchaseOrderCartonGroup(10, 10)];
  for (final width in [390, 1200]) {
    late InventoryProvider inventory;
    final actions = <String, void Function(BuildContext)>{
      'Assign supervisors': (c) =>
          ProductionStatusDialogs.showAssignSupervisorsDialog(
            c,
            po,
            po.items.first,
          ),
      'Inspection': (c) =>
          ProductionStatusDialogs.showQcInspectionDialog(c, po, po.items.first),
      'Packing': (c) =>
          ProductionStatusDialogs.showPackingDialog(c, po, po.items.first),
      'Shipping': (c) =>
          ProductionStatusDialogs.showShippingDialog(c, po, po.items.first),
      'Update status': (c) =>
          ProductionStatusDialogs.showStatusChangeModal(c, po),
      'Export options': (c) => ExportOptionsDialog.show(
        c,
        title: 'Export',
        subtitle: 'Orders',
        baseFileName: 'orders',
        onGeneratePdf: () async => Uint8List(0),
        onGenerateCsv: () async => Uint8List(0),
      ),
    };
    final screens = <String, Widget Function()>{
      'ForgotPasswordScreen': () => ForgotPasswordScreen(),
      'OtpVerificationScreen': () => OtpVerificationScreen(userName: 'alex'),
      'SignInScreen': () => SignInScreen(),
      'SignUpScreen': () => SignUpScreen(),
      'DashboardScreen': () => DashboardScreen(),
      'DepartmentAlertsPage': () => DepartmentAlertsPage(
        workspace: DepartmentWorkspace.productionManager,
        inventory: inventory,
        canOpenItems: true,
        canOpenStoreRooms: true,
        onRefresh: () async {},
      ),
      'FullScreenSignageScreen': () => FullScreenSignageScreen(),
      'ManageEmergencyContactsModal': () => ManageEmergencyContactsModal(),
      'AddTenantUserDialog': () => AddTenantUserDialog(),
      'AddTenantUserScreen': () => AddTenantUserScreen(),
      'AvailableStaffPicker': () =>
          AvailableStaffPicker(selected: null, onSelected: (_) {}),
      'CreateDepartmentDialog': () => CreateDepartmentDialog(),
      'CreateDepartmentScreen': () => CreateDepartmentScreen(),
      'DepartmentsHubScreen': () => DepartmentsHubScreen(),
      'DepartmentsListScreen': () => DepartmentsListScreen(),
      'EditDepartmentScreen': () => EditDepartmentScreen(),
      'TenantUserDetailScreen': () =>
          TenantUserDetailScreen(userId: '1', canUpdate: true, canDelete: true),
      'UpdateUserDepartmentsScreen': () => UpdateUserDepartmentsScreen(),
      'CreateItemDialog': () => CreateItemDialog(),
      'CreateItemScreen': () => CreateItemScreen(),
      'EditItemScreen': () => EditItemScreen(item: item),
      'ItemDetailScreen': () => ItemDetailScreen(item: item),
      'ItemsHubScreen': () => ItemsHubScreen(),
      'ItemsListScreen': () => ItemsListScreen(),
      'ManageItemCategoriesModal': () => ManageItemCategoriesModal(),
      'ManagePackagingMaterialsModal': () => ManagePackagingMaterialsModal(),
      'OrderAccountDetailScreen': () => OrderAccountDetailScreen(poId: '1'),
      'ProductionHubScreen': () => ProductionHubScreen(),
      'CartonBreakdownTable': () => CartonBreakdownTable(groups: groups),
      'CartonSplitTable': () => CartonSplitTable(
        defaultPackets: 10,
        splits: groups,
        onChanged: (_) {},
      ),
      'CreatePurchaseOrderScreen': () => CreatePurchaseOrderScreen(),
      'ManageCustomersModal': () => ManageCustomersModal(),
      'PurchaseOrderDetailScreen': () => PurchaseOrderDetailScreen(poId: '1'),
      'PurchaseOrderExportScreen': () => PurchaseOrderExportScreen(po: po),
      'PurchaseOrderStockPicker': () => PurchaseOrderStockPicker(
        rooms: [(id: '1', name: 'Main room', packets: 100)],
        packetsPerCarton: 10,
        orderedPackets: 100,
        initial: [],
      ),
      'PurchaseOrdersListScreen': () => PurchaseOrdersListScreen(),
      for (final form in qcDailyForms)
        'QcDailyFormScreen ${form.id}': () =>
            QcDailyFormScreen(form: form, reportDate: '2026-12-13'),
      'QcDailyReportsListScreen': () => QcDailyReportsListScreen(),
      'QcTodayFormsScreen': () => QcTodayFormsScreen(),
      'SplashScreen': () => SplashScreen(),
      'CreateStoreRoomDialog': () => CreateStoreRoomDialog(),
      'CreateStoreRoomScreen': () => CreateStoreRoomScreen(),
      'StoreRoomDetailScreen': () => StoreRoomDetailScreen(room: room),
      'StoreRoomItemDetailScreen': () =>
          StoreRoomItemDetailScreen(storeRoomId: '1', itemId: '1'),
      'StoreRoomsHubScreen': () => StoreRoomsHubScreen(),
      'StoreRoomsListScreen': () => StoreRoomsListScreen(),
      'TenantSelectorScreen': () => TenantSelectorScreen(),
      for (final action in actions.keys)
        action: () => SizedBox(key: ValueKey(action)),
      'Add Contact': () => ManageEmergencyContactsModal(),
      'Add Item': () => StoreRoomDetailScreen(room: room),
      'Supervisor editor': () =>
          OrderWorkScreen(workspace: DepartmentWorkspace.productionManager),
      'Embedded orders': () => OrderWorkScreen(
        workspace: DepartmentWorkspace.packing,
        embedded: true,
      ),
      'Settings': () => DashboardScreen(initialNavIndex: 3),
      'Success': () => SuccessScreen(title: 'Saved', message: 'Changes saved'),
      for (final role in DepartmentWorkspace.values)
        'Home ${role.name}': () => DepartmentWorkspaceView(
          workspace: role,
          onRefresh: () async {},
          userName: 'Alex',
        ),
      for (final role in [
        DepartmentWorkspace.productionManager,
        DepartmentWorkspace.supervisor,
        DepartmentWorkspace.quality,
        DepartmentWorkspace.packing,
        DepartmentWorkspace.export,
        DepartmentWorkspace.accounts,
      ])
        'Orders ${role.name}': () => OrderWorkScreen(workspace: role),
    };
    for (final entry in screens.entries) {
      testWidgets('$width ${entry.key}', (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width.toDouble(), 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final client = _ThemeClient();
        inventory = InventoryProvider(apiClient: client);
        final orders = PurchaseOrderProvider(apiClient: client)
          ..purchaseOrders.add(po);
        final departments = DepartmentProvider(apiClient: client)
          ..tenantUsers.add(
            TenantUserModel(
              userId: '1',
              fullName: 'Alex Lee',
              emailAddress: 'alex@example.com',
              departmentIds: [],
              accountStatus: 'ACTIVE',
            ),
          );
        final page = entry.value();
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              Provider<ApiClient>.value(value: client),
              ChangeNotifierProvider(
                create: (_) => AuthProvider(apiClient: client),
              ),
              ChangeNotifierProvider<TenantProvider>(
                create: (_) => _ThemeTenant(apiClient: client),
              ),
              ChangeNotifierProvider(create: (_) => inventory),
              ChangeNotifierProvider(create: (_) => departments),
              ChangeNotifierProvider(create: (_) => orders),
              ChangeNotifierProvider(
                create: (_) => ProductionProvider(apiClient: client),
              ),
              ChangeNotifierProvider(
                create: (_) => QcDailyReportProvider(apiClient: client),
              ),
              ChangeNotifierProvider(
                create: (_) => EmergencyContactsProvider(apiClient: client),
              ),
            ],
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              home: Scaffold(body: page),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        if (page is ItemDetailScreen || page is StoreRoomItemDetailScreen) {
          final card = tester.getRect(find.byKey(const ValueKey('item-overview')));
          final expectedMargin = width > AppTheme.pageMaxWidth
              ? (width - AppTheme.pageMaxWidth) / 2 + AppTheme.pageHorizontalPadding
              : AppTheme.pageHorizontalPadding;
          expect(card.left, expectedMargin);
          expect(width - card.right, expectedMargin);
        }
        final theme = Theme.of(tester.element(find.byWidget(page)));
        expect(theme.colorScheme.primary, Colors.black);
        expect(theme.scaffoldBackgroundColor, Colors.white);
        expect(theme.inputDecorationTheme.fillColor, AppTheme.softSurface);

        Future<void> open(String label) async {
          final control = find.text(label).first;
          await tester.ensureVisible(control);
          await tester.tap(control);
          await tester.pumpAndSettle();
        }

        if (entry.key == 'Add Contact' || entry.key == 'Add Item') {
          await open(entry.key);
          expect(find.byWidget(page), findsNothing);
        }
        if (entry.key == 'Supervisor editor') {
          await open('PO-101');
          await open('Rice');
          await open('Configure');
          await open('+ Split Quantity / Add Line');
          expect(
            find.text('Select an assignee for Supervisor'),
            findsOneWidget,
          );
        }
        final action = actions[entry.key];
        if (action != null) {
          action(tester.element(find.byWidget(page)));
          await tester.pumpAndSettle();
          expect(find.byWidget(page), findsNothing);
        }
        // Local overrides should not bring back the previous navigation palette.
        for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
          expect(text.text.style?.color, isNot(AppTheme.brandGreen));
        }
        for (final material in tester.widgetList<Material>(
          find.byType(Material),
        )) {
          expect(material.color, isNot(AppTheme.brandGreen));
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }
}
