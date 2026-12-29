import 'package:cpms_mobile/widgets/order_split_view.dart';
import 'package:cpms_mobile/screens/departments/departments_list_screen.dart';
import 'package:cpms_mobile/screens/items/items_list_screen.dart';
import 'package:cpms_mobile/screens/departments/update_user_departments_screen.dart';
import 'package:cpms_mobile/widgets/cpms_form_page.dart';
import 'package:cpms_mobile/widgets/po_search_controls.dart';
import 'package:cpms_mobile/widgets/cpms_bottom_nav_bar.dart';

import 'dart:async';

import 'package:cpms_mobile/providers/department_provider.dart';
import 'package:cpms_mobile/providers/emergency_contacts_provider.dart';
import 'package:cpms_mobile/screens/dashboard/dashboard_screen.dart';
import 'package:cpms_mobile/providers/production_provider.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_order_detail_screen.dart';
import 'package:cpms_mobile/screens/purchase_orders/create_purchase_order_screen.dart';
import 'package:cpms_mobile/providers/auth_provider.dart';
import 'package:cpms_mobile/providers/inventory_provider.dart';
import 'package:cpms_mobile/core/constants/permissions.dart';
import 'package:cpms_mobile/core/network/api_client.dart';
import 'package:cpms_mobile/providers/purchase_order_provider.dart';
import 'package:cpms_mobile/screens/production/order_work_screen.dart';
import 'package:cpms_mobile/providers/tenant_provider.dart';
import 'package:cpms_mobile/screens/dashboard/department_workspace.dart';
import 'package:cpms_mobile/screens/production/production_hub_screen.dart';
import 'package:cpms_mobile/screens/purchase_orders/purchase_orders_list_screen.dart';
import 'package:cpms_mobile/screens/store_rooms/store_rooms_list_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Administrator staff gets one workspace and department permissions', () async {
    SharedPreferences.setMockInitialValues({});
    final tenant = TenantProvider(apiClient: _DirectoryClient());
    addTearDown(tenant.dispose);

    await tenant.selectTenant(TenantOption(
      tenantId: 'test-tenant',
      companyName: 'Test Organization',
      isAdmin: false,
      departmentIds: ['administrator'],
    ));

    expect(tenant.isTenantAdmin, isFalse);
    expect(tenant.userDepartmentCount, 1);
    expect(DepartmentWorkspace.resolve(tenant), DepartmentWorkspace.administrator);
    expect(tenant.hasPermission(AppPermissions.userRead), isTrue);
    expect(tenant.hasPermission(AppPermissions.productionUpdate), isFalse);
  });

  test('permission refresh preserves the department directory', () async {
    SharedPreferences.setMockInitialValues({});
    final client = _DirectoryClient();
    final tenant = TenantProvider(apiClient: client);
    addTearDown(tenant.dispose);
    await tenant.selectTenant(TenantOption(
      tenantId: 'test-tenant',
      companyName: 'Test Organization',
      isAdmin: false,
      departmentIds: ['administrator'],
    ));

    await tenant.loadTenantDepartments();
    await tenant.loadTenantPermissions();

    expect(tenant.tenantDepartments.map((d) => d.departmentName), [
      'Packing',
      'Sales',
    ]);
    expect(tenant.selectedDepartmentName, 'Administrator');
    expect(tenant.hasPermission(AppPermissions.userRead), isTrue);

    client.departmentReadFails = true;
    await tenant.loadTenantDepartments();

    expect(tenant.tenantDepartments, isEmpty);
    expect(tenant.departmentsError, 'Directory unavailable');
    expect(tenant.selectedDepartmentName, 'Administrator');
  });

  test('assignment search excludes users already in an organization', () async {
    final department = DepartmentProvider(apiClient: _DirectoryClient());
    addTearDown(department.dispose);

    final results = await department.searchGlobalUsers('user');

    expect(results.map((user) => user.userName), ['available-user']);
  });

  testWidgets('Add Staff requires selecting an available account', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final client = _DirectoryClient();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TenantProvider>(
            create: (_) => _WorkspaceTenant(client, 'Administrator', {}),
          ),
          ChangeNotifierProvider<DepartmentProvider>(
            create: (_) => DepartmentProvider(apiClient: client),
          ),
        ],
        child: MaterialApp(
          home: UpdateUserDepartmentsScreen(
            department: DepartmentModel(
              departmentId: 'packing',
              tenantId: 'test-tenant',
              departmentName: 'Packing',
              description: '',
              permissionIds: [],
              isActive: true,
            ),
            embedded: true,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();
    final button = find.widgetWithText(ElevatedButton, 'Add Staff Member');
    final account = find.widgetWithText(CheckboxListTile, '@new-packer');
    expect(account, findsOneWidget);
    expect(find.text('packer@example.com'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'unknown@example.com');
    await tester.pumpAndSettle();
    expect(find.text('No available registered users found.'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
    expect(client.addedUser, isNull);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();
    expect(account, findsOneWidget);
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
    await tester.tap(account);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(account).value, isTrue);
    expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(client.addedUser, {
      'user_id': 'new-packer',
      'department_ids': ['packing'],
    });
  });

  testWidgets('Users are listed and added within the selected department', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 850);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    SharedPreferences.setMockInitialValues({});
    final client = _DirectoryClient();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TenantProvider>(
            create: (_) => _WorkspaceTenant(client, 'Administrator', {}),
          ),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _SettingsAuth(apiClient: client),
          ),
          ChangeNotifierProvider(
            create: (_) => DepartmentProvider(apiClient: client),
          ),
        ],
        child: const MaterialApp(home: DepartmentsListScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Packing'), findsOneWidget);
    expect(find.text('Sales'), findsOneWidget);
    expect(find.text('Packing User'), findsNothing);
    expect(find.text('Add user'), findsNothing);

    await tester.tap(find.text('Packing'));
    await tester.pumpAndSettle();
    expect(find.text('Packing User'), findsOneWidget);
    expect(find.text('Sales User'), findsNothing);
    expect(
      tester.getCenter(find.text('Add user')).dx,
      greaterThan(tester.getCenter(find.byType(TextField)).dx),
    );

    await tester.tap(find.text('Add user'));
    await tester.pumpAndSettle();
    expect(find.text('FIXED SYSTEM DEPARTMENT'), findsNothing);
    await tester.tap(find.widgetWithText(CheckboxListTile, '@new-packer'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Add Staff Member'));
    await tester.pumpAndSettle();
    expect(client.addedUser, {
      'user_id': 'new-packer',
      'department_ids': ['packing'],
    });
    expect(find.text('Packing User'), findsOneWidget);
    expect(find.text('New Packer'), findsOneWidget);
    expect(find.text('Sales User'), findsNothing);
  });


  testWidgets('Production Manager can open item and store room management', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final client = _WorkClient();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TenantProvider>(
            create: (_) => _WorkspaceTenant(client, 'Production Manager', {
              AppPermissions.productionRead,
              AppPermissions.poRead,
              AppPermissions.poCreate,
              AppPermissions.itemRead,
              AppPermissions.itemCreate,
              AppPermissions.storeroomRead,
              AppPermissions.storeroomCreate,
            }),
          ),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _SettingsAuth(apiClient: client),
          ),
          ChangeNotifierProvider<PurchaseOrderProvider>(
            create: (_) => PurchaseOrderProvider(apiClient: client),
          ),
          ChangeNotifierProvider<InventoryProvider>(
            create: (_) => InventoryProvider(apiClient: client),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DepartmentWorkspaceView(
              workspace: DepartmentWorkspace.productionManager,
              onRefresh: () async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open Production Workspace'), findsNothing);
    expect(find.text('QC Daily Reports'), findsOneWidget);
    expect(find.byType(OrderWorkScreen), findsNothing);
    await tester.ensureVisible(find.text('Manage Production Line'));
    await tester.tap(find.text('Manage Production Line'));
    await tester.pumpAndSettle();
    final planning = find.byType(OrderWorkScreen);
    expect(planning, findsOneWidget);
    Navigator.of(tester.element(planning)).pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Manage purchase orders'));
    await tester.tap(find.text('Manage purchase orders'));
    await tester.pumpAndSettle();
    final purchaseOrders = find.byType(PurchaseOrdersListScreen);
    expect(purchaseOrders, findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    Navigator.of(tester.element(purchaseOrders)).pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Manage items'));
    await tester.tap(find.text('Manage items'));
    await tester.pumpAndSettle();
    final items = find.byType(ItemsListScreen);
    expect(items, findsOneWidget);
    Navigator.of(tester.element(items)).pop();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Manage store rooms'));
    await tester.tap(find.text('Manage store rooms'));
    await tester.pumpAndSettle();
    expect(find.byType(StoreRoomsListScreen), findsOneWidget);
    expect(find.text('Create store room'), findsOneWidget);
  });

  testWidgets('Export dashboard shows purchase orders and rate management below the workspace', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final client = _WorkClient();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: client),
          ChangeNotifierProvider<TenantProvider>(
            create: (_) => _WorkspaceTenant(client, 'Export', {
              AppPermissions.exportRead,
              AppPermissions.exportUpdate,
              AppPermissions.poRead,
              AppPermissions.poCreate,
              AppPermissions.poUpdate,
            }),
          ),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _SettingsAuth(apiClient: client),
          ),
          ChangeNotifierProvider<PurchaseOrderProvider>(
            create: (_) => PurchaseOrderProvider(apiClient: client),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DepartmentWorkspaceView(
              workspace: DepartmentWorkspace.export,
              onRefresh: () async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final open = find.text('Open Export Workspace');
    await tester.ensureVisible(open);
    final managePo = find.text('Manage purchase orders');
    final rateChart = find.text('Rate Chart');
    await tester.ensureVisible(rateChart);
    expect(tester.getTopLeft(managePo).dy, greaterThan(tester.getBottomLeft(open).dy));
    expect(tester.getTopLeft(rateChart).dy, greaterThan(tester.getBottomLeft(open).dy));

    await tester.tap(managePo);
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseOrdersListScreen), findsOneWidget);
    expect(find.text('PO-124'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(rateChart);
    await tester.tap(rateChart);
    await tester.pumpAndSettle();
    expect(client.lastGet, '/qc/ratechart');
    expect(find.text('Frozen peas'), findsOneWidget);
    expect(find.text('Carrots'), findsOneWidget);
    expect(find.text('No rates set'), findsOneWidget);
    await tester.tap(find.text('Frozen peas'));
    await tester.pumpAndSettle();
    expect(client.lastGet, '/countries');
    expect(find.text('India'), findsOneWidget);
    expect(find.text('United Kingdom'), findsOneWidget);
    expect(find.text('United States'), findsNothing);
    await tester.tap(find.text('Add country price'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Country'));
    await tester.pumpAndSettle();
    final picker = find.byType(AlertDialog).last;
    expect(find.descendant(of: picker, matching: find.text('India')), findsNothing);
    expect(find.descendant(of: picker, matching: find.text('United Kingdom')), findsNothing);
    await tester.tap(find.text('United States'));
    await tester.pumpAndSettle();
    expect(find.text('Price in USD'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '150');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(client.lastPut, '/qc/ratechart');
    expect(client.putBody, {
      'item_id': 'peas',
      'country': 'US',
      'price': 150.0,
      'create_only': true,
    });
    expect(find.text('United States'), findsOneWidget);
  });

  for (final department in ['Sales', 'Export', 'Production Manager']) {
    testWidgets('$department can move a PO to draft and then delete it', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 1000);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final client = _WorkClient();
      final orders = PurchaseOrderProvider(apiClient: client);
      addTearDown(orders.dispose);
      await orders.loadPurchaseOrders();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TenantProvider>(
              create: (_) => _WorkspaceTenant(client, department, {
                AppPermissions.poUpdate,
                AppPermissions.poDeleteDraft,
              }),
            ),
            ChangeNotifierProvider<PurchaseOrderProvider>.value(value: orders),
            ChangeNotifierProvider(create: (_) => DepartmentProvider(apiClient: client)),
            ChangeNotifierProvider(create: (_) => ProductionProvider(apiClient: client)),
          ],
          child: const MaterialApp(
            home: PurchaseOrderDetailScreen(poId: 'order-124', embedded: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete PO'), findsNothing);

      await tester.tap(find.text('Move to draft'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move to draft'));
      await tester.pumpAndSettle();
      expect(client.putBody, {'status': 'DRAFT'});
      expect(find.text('Move to draft'), findsNothing);
      expect(find.text('Delete PO'), findsOneWidget);

      await tester.tap(find.text('Delete PO'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(client.lastDelete, '/purchase-orders/order-124');
      expect(orders.purchaseOrders, isEmpty);
    });
  }

  testWidgets('Settings uses two columns on tablets and desktop', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    tester.view.physicalSize = const Size(1240, 1000);
    final client = _WorkClient();
    final tenant = _SettingsTenant(client);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<TenantProvider>.value(value: tenant),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _SettingsAuth(apiClient: client),
          ),
          ChangeNotifierProvider<InventoryProvider>(
            create: (_) => InventoryProvider(apiClient: client),
          ),
          ChangeNotifierProvider(
            create: (_) => DepartmentProvider(apiClient: client),
          ),
          ChangeNotifierProvider(
            create: (_) => PurchaseOrderProvider(apiClient: client),
          ),
          ChangeNotifierProvider(
            create: (_) => EmergencyContactsProvider(apiClient: client),
          ),
        ],
        child: const MaterialApp(home: DashboardScreen(initialNavIndex: 3)),
      ),
    );
    await tester.pumpAndSettle();
    final nav = find.byType(CpmsBottomNavBar);
    final settingsTab = find.descendant(
      of: nav,
      matching: find.text('Settings'),
    );
    final homeTab = find.descendant(
      of: nav,
      matching: find.text('Home'),
    );
    expect(settingsTab, findsOneWidget);
    final settingsNavSize = tester.getSize(nav);
    final notifications = find.descendant(
      of: nav,
      matching: find.text('Notifications'),
    );
    final middle = tester.getCenter(notifications).dx;
    expect(tester.getCenter(homeTab).dx, lessThan(middle));
    expect(tester.getCenter(settingsTab).dx, greaterThan(middle));
    await tester.tap(notifications);
    await tester.pumpAndSettle();
    expect(tester.widget<CpmsBottomNavBar>(nav).currentIndex, 1);
    await tester.tap(homeTab);
    await tester.pumpAndSettle();
    expect(tester.widget<CpmsBottomNavBar>(nav).currentIndex, 2);
    expect(tester.getSize(nav), settingsNavSize);
    expect(settingsTab, findsOneWidget);
    await tester.tap(settingsTab);
    await tester.pumpAndSettle();
    expect(tester.widget<CpmsBottomNavBar>(nav).currentIndex, 3);

    final personal = find.text('PERSONAL DETAILS');
    final corporate = find.text('CORPORATE CREDENTIALS');
    final upload = find.text('Upload photo');
    final name = find.text('Production User');

    for (final width in [1240.0, 768.0]) {
      tester.view.physicalSize = Size(width, 1000);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(corporate).dx,
        greaterThan(tester.getTopLeft(personal).dx),
      );
      expect(
        tester.getTopLeft(corporate).dy,
        lessThan(tester.getTopLeft(personal).dy),
      );
      final firstName = find.text('First Name');
      final lastName = find.text('Last Name');
      expect(tester.getTopLeft(firstName).dy, tester.getTopLeft(lastName).dy);
      expect(
        tester.getTopLeft(lastName).dx,
        greaterThan(tester.getTopLeft(firstName).dx),
      );
      final logout = find.text('Log Out All Sessions');
      expect(
        tester.getTopLeft(logout).dy,
        lessThan(tester.getTopLeft(corporate).dy),
      );
      expect(find.text('APP & UPDATES'), findsNothing);
      expect(find.text('CPMS Mobile'), findsOneWidget);
      expect(settingsTab, findsOneWidget);
      expect(tester.takeException(), isNull);
      if (width == 1240) {
        expect(
          tester.getTopLeft(upload).dx,
          greaterThan(tester.getTopRight(name).dx),
        );
      }
    }

    tester.view.physicalSize = const Size(390, 1500);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(corporate).dx,
      closeTo(tester.getTopLeft(personal).dx + 20, 2),
    );
    expect(
      tester.getTopLeft(corporate).dy,
      greaterThan(tester.getTopLeft(personal).dy),
    );
    expect(tester.takeException(), isNull);
  });

  final cases = [
    (
      'Administrator',
      DepartmentWorkspace.administrator,
      'Manage users and departments',
      AppPermissions.userRead,
    ),
    (
      'Sales',
      DepartmentWorkspace.sales,
      'Manage purchase orders',
      AppPermissions.poCreate,
    ),
    (
      'Store Room',
      DepartmentWorkspace.storeRoom,
      'Manage room inventory',
      AppPermissions.storeroomRead,
    ),
    (
      'Production Manager',
      DepartmentWorkspace.productionManager,
      'Manage confirmed orders',
      AppPermissions.productionRead,
    ),
    (
      'Supervisor',
      DepartmentWorkspace.supervisor,
      'My assigned items',
      AppPermissions.productionRead,
    ),
    (
      'QC',
      DepartmentWorkspace.quality,
      'My assigned inspections',
      AppPermissions.qcCheck,
    ),
    (
      'Packer',
      DepartmentWorkspace.packing,
      'Mark items packed',
      AppPermissions.packingUpdate,
    ),
    (
      'Export',
      DepartmentWorkspace.export,
      'View order readiness',
      AppPermissions.exportRead,
    ),
    (
      'Accounts',
      DepartmentWorkspace.accounts,
      'Review confirmed orders',
      AppPermissions.poRead,
    ),
  ];

  for (final (name, expectedWorkspace, action, permission) in cases) {
    testWidgets('$name receives its department workflow', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final client = _WorkClient();
      final tenant = _WorkspaceTenant(client, name, {
        AppPermissions.poRead,
        permission,
      });
      final workspace = DepartmentWorkspace.resolve(tenant);
      expect(workspace, expectedWorkspace);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TenantProvider>.value(value: tenant),
            ChangeNotifierProvider(
              create: (_) => PurchaseOrderProvider(apiClient: client),
            ),
            ChangeNotifierProvider<InventoryProvider>(
              create: (_) => InventoryProvider(apiClient: client),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DepartmentWorkspaceView(
                workspace: workspace!,
                onRefresh: () async {},
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();
      if (name == 'Administrator') {
        expect(find.text('Administration'), findsOneWidget);
        expect(find.byType(Card), findsNWidgets(3));
        expect(find.text(action), findsOneWidget);
        final tiles = find.byType(Card);
        expect(
          tester.getTopLeft(tiles.at(0)).dy,
          tester.getTopLeft(tiles.at(1)).dy,
        );
        expect(
          tester.getTopLeft(tiles.at(0)).dx,
          lessThan(tester.getTopLeft(tiles.at(1)).dx),
        );
      } else {
        final screen = switch (expectedWorkspace) {
          DepartmentWorkspace.sales => PurchaseOrdersListScreen,
          DepartmentWorkspace.storeRoom => StoreRoomsListScreen,
          _ => OrderWorkScreen,
        };
        expect(find.byType(screen), findsOneWidget);
        expect(find.widgetWithText(ListTile, action), findsNothing);
        expect(find.byIcon(Icons.arrow_back), findsNothing);
        if (screen == PurchaseOrdersListScreen) {
          expect(find.text('PO-124'), findsOneWidget);
        }
        if (screen == OrderWorkScreen) {
          expect(
            client.lastGet,
            '/order-work?department=${workspace.orderWorkRole}',
          );
          expect(find.text('PO-124'), findsOneWidget);
        }
      }
    });
  }

  for (final (name, workspace, permission) in [
    ('Sales', DepartmentWorkspace.sales, AppPermissions.poUpdate),
    ('Packer', DepartmentWorkspace.packing, AppPermissions.packingUpdate),
    (
      'Production Manager',
      DepartmentWorkspace.productionManager,
      AppPermissions.productionRead,
    ),
  ]) {
    testWidgets('$name opens the selected order alongside the list', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 850);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      SharedPreferences.setMockInitialValues({});
      final client = _WorkClient(includeSecondOrder: true)
        ..setAuthToken('header.eyJzdWIiOiJ0ZXN0LXVzZXIifQ.signature');

      final tenant = _WorkspaceTenant(client, name, {
        AppPermissions.poRead,
        permission,
      });
      Widget dashboard() => MultiProvider(
        providers: [
          ChangeNotifierProvider<TenantProvider>.value(value: tenant),
          ChangeNotifierProvider(
            create: (_) => PurchaseOrderProvider(apiClient: client),
          ),
          ChangeNotifierProvider(
            create: (_) => DepartmentProvider(apiClient: client),
          ),
          ChangeNotifierProvider(
            create: (_) => ProductionProvider(apiClient: client),
          ),
          ChangeNotifierProvider<InventoryProvider>(
            create: (_) => InventoryProvider(apiClient: client),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DepartmentWorkspaceView(
              workspace: workspace,
              onRefresh: () async {},
            ),
          ),
        ),
      );
      await tester.pumpWidget(dashboard());
      await tester.pumpAndSettle();
      final first = find.widgetWithText(ListTile, 'PO-124');
      final second = find.widgetWithText(ListTile, 'PO-125');
      if (workspace == DepartmentWorkspace.productionManager) {
        expect(tester.widget<ListTile>(first).selected, isTrue);
        expect(tester.widget<ListTile>(second).selected, isFalse);
        expect(find.text('Purchase order PO-124'), findsOneWidget);
        expect(find.text('Select a purchase order to view its details.'), findsNothing);
      } else {
        expect(find.text('Select a purchase order to view its details.'), findsOneWidget);
      }
      expect(find.byIcon(Icons.filter_list), findsOneWidget);
      final sort = find.byTooltip('Sort orders · Newest first');
      expect(sort, findsOneWidget);
      await tester.tap(sort);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<PoSort>, 'Oldest first'),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Sort orders · Oldest first'), findsOneWidget);
      expect(
        tester.getTopLeft(second).dy,
        lessThan(tester.getTopLeft(first).dy),
      );
      if (workspace == DepartmentWorkspace.productionManager) {
        expect(
          find.descendant(of: first, matching: find.text('PO #')),
          findsOneWidget,
        );
        expect(find.byTooltip('PO number: PO-124'), findsOneWidget);
        expect(find.byTooltip('PO number: PO-125'), findsOneWidget);
        final stageFilter = find.byType(PopupMenuButton<String>);
        await tester.tap(stageFilter);
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(CheckedPopupMenuItem<String>, 'Shipped'),
        );
        await tester.pumpAndSettle();
        expect(first, findsNothing);
        expect(second, findsOneWidget);
        await tester.enterText(find.byType(TextField).first, 'PO-124');
        await tester.pumpAndSettle();
        expect(second, findsNothing);
        await tester.enterText(find.byType(TextField).first, '');
        await tester.tap(stageFilter);
        await tester.pumpAndSettle();
        await tester.tap(
          find.widgetWithText(CheckedPopupMenuItem<String>, 'All stages'),
        );
        await tester.pumpAndSettle();
        expect(first, findsOneWidget);
        expect(second, findsOneWidget);
      }
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(first).selected, isTrue);
      expect(second, findsOneWidget);
      final planning = workspace == DepartmentWorkspace.productionManager;
      if (planning) {
        expect(find.text('QC inspection'), findsOneWidget);
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('1 of 2 checked'), findsOneWidget);
        expect(find.byTooltip('Additional line waiting'), findsOneWidget);
        expect(find.text('20%'), findsOneWidget);
        expect(find.text('QC Inspection Assignment'), findsNothing);
        expect(find.text('Additional line'), findsOneWidget);
        final search = find.byType(TextField).last;
        await tester.enterText(search, 'Additional');
        await tester.pumpAndSettle();
        expect(find.text('Private line'), findsNothing);
        expect(find.text('Additional line'), findsOneWidget);
        await tester.enterText(search, '');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Private line'));
        await tester.pumpAndSettle();
        expect(find.text('Additional line'), findsNothing);
        for (final title in [
          'QC Inspection',
          'Production / Supervisor Assignment',
          'Packing Assignment',
          'Export / Shipping Assignment',
        ]) {
          expect(find.text(title), findsOneWidget);
        }
        expect(find.text('Configure'), findsNWidgets(4));
        expect(
          tester.getTopLeft(find.text('Production / Supervisor Assignment')).dy,
          lessThan(tester.getTopLeft(find.text('QC Inspection')).dy),
        );
        expect(find.text('+ Split Quantity / Add Line'), findsNothing);
        await tester.tap(
          find.byTooltip('Configure Production / Supervisor Assignment'),
        );
        await tester.pumpAndSettle();
      }
      final actionLabel = switch (workspace) {
        DepartmentWorkspace.sales => 'Edit Purchase Order',
        DepartmentWorkspace.productionManager => '+ Split Quantity / Add Line',
        _ => 'Update packing',
      };
      final detailCard = find.ancestor(
        of: find.text('Private line'),
        matching: find.byType(Card),
      );
      final action = planning || workspace == DepartmentWorkspace.sales
          ? find.text(actionLabel)
          : find.descendant(of: detailCard, matching: find.text(actionLabel));
      expect(action, findsOneWidget);
      expect(
        tester.getSize(first).width,
        lessThan(tester.view.physicalSize.width / 2),
      );
      expect(
        tester.getCenter(action).dx,
        greaterThan(tester.getCenter(first).dx),
      );
      if (workspace == DepartmentWorkspace.sales) {
        expect(
          find.ancestor(of: action, matching: find.byType(AppBar)),
          findsOneWidget,
        );
        expect(find.byType(DropdownButtonFormField<String>), findsNothing);
        final confirmPo = find.widgetWithText(FilledButton, 'Confirm PO');
        expect(confirmPo, findsOneWidget);
        await tester.tap(confirmPo);
        await tester.pumpAndSettle();
        expect(client.lastPut, '/purchase-orders/order-124');
        expect(client.putBody, {'status': 'CONFIRMED'});
        expect(confirmPo, findsNothing);
        for (final label in [
          'PO Date',
          'Shipping Date',
          'Total Items',
          'Total Cartons',
          'ORDER ITEMS',
          'PACKETS',
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        expect(find.text('Production'), findsNWidgets(2));

        await tester.tap(action);
        await tester.pumpAndSettle();
        final editor = find.byType(CreatePurchaseOrderScreen);
        expect(first, findsOneWidget);
        expect(second, findsOneWidget);
        expect(tester.widget<ListTile>(first).selected, isTrue);
        expect(
          tester.getTopRight(first).dx,
          lessThanOrEqualTo(tester.getTopLeft(editor).dx),
        );
        expect(find.text('Save Changes'), findsOneWidget);
        expect(find.text('Edit Purchase Order'), findsOneWidget);
        final orderTable = find.text('SL.');
        await tester.scrollUntilVisible(
          orderTable,
          150,
          scrollable: find.descendant(
            of: editor,
            matching: find.byType(Scrollable),
          ).first,
        );
        expect(find.text('PKT / CTN BOX'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(editor, findsNothing);
        expect(action, findsOneWidget);

        await tester.tap(action);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save Changes'));
        await tester.pumpAndSettle();
        expect(client.lastPut, '/purchase-orders/order-124');
        expect((client.putBody as Map)['po_number'], 'PO-124');
        expect(editor, findsNothing);
        expect(first, findsOneWidget);
        expect(second, findsOneWidget);
        expect(action, findsOneWidget);
      } else if (!planning) {
        final item = find.text('Private line');

        expect(detailCard, findsOneWidget);
        expect(
          find.descendant(of: detailCard, matching: action),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(action).dy,
          greaterThan(tester.getBottomLeft(item).dy),
        );
      }
      if (planning) {
        expect(find.text('QC Inspection Assignment'), findsNothing);
        expect(find.text('50/100'), findsOneWidget);
        expect(find.text('ASSIGNED PACKETS'), findsOneWidget);
        expect(find.text('Assigned date'), findsOneWidget);
        expect(find.text('Nov 27, 2026'), findsOneWidget);
        expect(find.text('40%'), findsOneWidget);
        for (final label in ['Reassign supervisor', 'Unassign supervisor']) {
          final button = find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == label,
          );
          expect(button, findsOneWidget);
          expect(tester.widget<IconButton>(button).onPressed, isNull);
        }
        for (final (tooltip, title, value) in [
          (
            'View supervisor history',
            'Supervisor progress history',
            'Previous cartons',
          ),
          ('View QC history', 'QC completion history', 'Inspection passed'),
        ]) {
          if (tooltip == 'View QC history') {
            await tester.tap(find.byType(BackButton));
            await tester.pumpAndSettle();
            await tester.tap(find.byTooltip('Configure QC Inspection'));
            await tester.pumpAndSettle();
            expect(find.widgetWithText(TextButton, 'Checked'), findsOneWidget);
            expect(find.text('ASSIGNED PACKETS'), findsNothing);
          }
          final history = find.byTooltip(tooltip);
          await Scrollable.ensureVisible(
            tester.element(history),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          await tester.tap(history);
          await tester.pumpAndSettle();
          final dialog = find.byType(CpmsFormPage);
          expect(
            find.descendant(of: dialog, matching: find.text(title)),
            findsOneWidget,
          );
          expect(
            find.descendant(of: dialog, matching: find.text(value)),
            findsOneWidget,
          );
          final export = find.descendant(
            of: dialog,
            matching: find.widgetWithText(FilledButton, 'Export PDF'),
          );
          expect(tester.widget<FilledButton>(export).onPressed, isNotNull);
          await tester.tap(find.widgetWithText(TextButton, 'Close'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        expect(find.text('Private line'), findsOneWidget);
        expect(find.text('QC Inspection Assignment'), findsNothing);
        await tester.tap(find.text('Additional line'));
        await tester.pumpAndSettle();
        expect(find.text('Private line'), findsNothing);
        await tester.tap(find.byTooltip('Configure QC Inspection'));
        await tester.pumpAndSettle();
        final assignQa = find.widgetWithText(OutlinedButton, 'Assign QC');
        final staffResponse = Completer<Map<String, dynamic>>();
        client.staffResponse = staffResponse.future;
        await tester.ensureVisible(assignQa);
        final openAssignment = tester
            .widget<OutlinedButton>(assignQa)
            .onPressed!;
        openAssignment();
        openAssignment();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Loading QC assignees…'), findsOneWidget);
        expect(first, findsOneWidget);
        expect(second, findsOneWidget);
        expect(client.staffRequests, 1);
        staffResponse.complete({
          'packing': [
            {'user_id': 'packer-1', 'name': 'Packing Tester'},
          ],
          'export': [
            {'user_id': 'export-1', 'name': 'Export Tester'},
          ],
          'quality': [
            {
              'user_id': 'qa-1',
              'name': 'QC Tester',
              'email_address': 'qa@example.com',
              'phone_number': '+91 90000 00001',
            },
            {'user_id': 'qa-2', 'name': 'Backup QC'},
          ],
        });
        await tester.pumpAndSettle();
        expect(find.text('Loading QC assignees…'), findsNothing);
        expect(first, findsOneWidget);
        expect(second, findsOneWidget);
        expect(find.byType(BackButton), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
        final dialog = find.byType(CpmsFormPage);
        expect(
          find.descendant(of: dialog, matching: find.text('Additional line')),
          findsNothing,
        );
        expect(find.text('Additional line'), findsOneWidget);
        expect(find.text('Packets to assign'), findsNothing);
        final save = find.widgetWithText(FilledButton, 'Save assignment');
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        expect(find.text('qa@example.com'), findsOneWidget);
        expect(find.text('+91 90000 00001'), findsOneWidget);
        final cards = find.byType(RadioListTile<String>);
        expect(
          tester.getTopLeft(cards.first).dy,
          tester.getTopLeft(cards.last).dy,
        );
        expect(
          tester.getTopLeft(cards.first).dx,
          lessThan(tester.getTopLeft(cards.last).dx),
        );
        await tester.tap(find.text('Backup QC'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('QC Tester'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<RadioListTile<String>>(
                find.widgetWithText(RadioListTile<String>, 'QC Tester'),
              )
              .selected,
          isTrue,
        );
        expect(
          tester
              .widget<RadioListTile<String>>(
                find.widgetWithText(RadioListTile<String>, 'Backup QC'),
              )
              .selected,
          isFalse,
        );
        final calendar = find.byType(CalendarDatePicker);
        expect(calendar, findsOneWidget);
        expect(
          tester.getCenter(calendar).dx,
          closeTo(tester.getCenter(dialog).dx, 1),
        );
        expect(find.byType(AlertDialog), findsNothing);
        expect(second, findsOneWidget);
        expect(tester.widget<FilledButton>(save).onPressed, isNull);
        final calendarDay = find.descendant(
          of: calendar,
          matching: find.text('15'),
        );
        await tester.ensureVisible(calendarDay);
        await tester.tap(calendarDay);
        await tester.pumpAndSettle();

        final saveResponse = Completer<void>();
        client.saveResponse = saveResponse.future;
        await tester.ensureVisible(save);
        await tester.tap(save);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.text('Saving changes…'), findsOneWidget);
        expect(second, findsOneWidget);
        saveResponse.complete();
        await tester.pumpAndSettle();
        expect(find.text('Saving changes…'), findsNothing);
        expect(
          client.lastPatch,
          '/order-work/order-124/items/item-126/quality-assignment',
        );
        expect((client.patchBody as Map)['user_id'], 'qa-1');
        expect((client.patchBody as Map)['target_date'], isA<String>());
        expect(find.text('QC assigned'), findsOneWidget);
        final reassign = find.widgetWithText(OutlinedButton, 'Reassign QC');
        expect(reassign, findsOneWidget);
        expect(second, findsOneWidget);
        await tester.tap(reassign);
        await tester.pumpAndSettle();
        expect(second, findsOneWidget);
        expect(find.text('Save assignment'), findsOneWidget);
        final cancelAssignment = find.widgetWithText(TextButton, 'Cancel');
        await tester.ensureVisible(cancelAssignment);
        await tester.tap(cancelAssignment);
        await tester.pumpAndSettle();
        expect(reassign, findsOneWidget);
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        for (final (label, stage, person, userId, otherPerson) in [
          ('Packing', 'packing', 'Packing Tester', 'packer-1', 'Export Tester'),
          ('Export', 'export', 'Export Tester', 'export-1', 'Packing Tester'),
        ]) {
          await tester.tap(
            find.byTooltip(
              label == 'Packing'
                  ? 'Configure Packing Assignment'
                  : 'Configure Export / Shipping Assignment',
            ),
          );
          await tester.pumpAndSettle();
          final endpoint =
              '/order-work/order-124/items/item-126/assignments/$stage';
          final assign = find.widgetWithText(OutlinedButton, 'Assign $label');
          await tester.scrollUntilVisible(
            assign,
            170,
            scrollable: find
                .byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                )
                .last,
          );
          await Scrollable.ensureVisible(tester.element(assign), alignment: .5);
          await tester.pumpAndSettle();
          await tester.tap(assign);
          await tester.pumpAndSettle();
          expect(second, findsOneWidget);
          expect(find.text(otherPerson), findsNothing);
          await tester.tap(find.text(person));
          await tester.pumpAndSettle();
          final saveDepartment = find.widgetWithText(
            FilledButton,
            'Save assignment',
          );
          expect(tester.widget<FilledButton>(saveDepartment).onPressed, isNull);
          expect(calendar, findsOneWidget);
          await tester.ensureVisible(calendarDay);
          await tester.tap(calendarDay);
          await tester.pumpAndSettle();
          await tester.ensureVisible(saveDepartment);
          await tester.tap(find.text('Save assignment'));
          await tester.pumpAndSettle();
          expect(client.lastPatch, endpoint);
          expect(client.patchBody, containsPair('user_id', userId));
          expect(client.patchBody, containsPair('previous_user_id', null));
          expect((client.patchBody as Map)['target_date'], isA<String>());
          final unassign = find.widgetWithText(
            OutlinedButton,
            'Unassign $label',
          );
          await tester.scrollUntilVisible(
            unassign,
            170,
            scrollable: find
                .byWidgetPredicate(
                  (widget) =>
                      widget is Scrollable &&
                      widget.axisDirection == AxisDirection.down,
                )
                .last,
          );
          await Scrollable.ensureVisible(
            tester.element(unassign),
            alignment: .5,
          );
          await tester.pumpAndSettle();
          expect(find.text(person), findsOneWidget);
          await tester.tap(unassign);
          await tester.pumpAndSettle();
          expect(second, findsOneWidget);
          await tester.tap(
            find.widgetWithText(FilledButton, 'Unassign $label'),
          );
          await tester.pumpAndSettle();
          expect(client.lastPatch, endpoint);
          expect(client.patchBody, {
            'user_id': null,
            'previous_user_id': userId,
          });
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
        }
      }
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(second).selected, isTrue);
      expect(tester.widget<ListTile>(first).selected, isFalse);
      if (name == 'Sales') {
        final detail = tester.widget<PurchaseOrderDetailScreen>(
          find.byType(PurchaseOrderDetailScreen),
        );
        expect(detail.poId, 'order-125');
      } else {
        expect(find.text('Second item'), findsOneWidget);
        expect(find.text('Private line'), findsNothing);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(dashboard());
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(second).selected, isTrue);
    });
  }

  testWidgets('Export shows readiness without order actions or item details', (
    tester,
  ) async {
    final client = _WorkClient();
    final tenant = _WorkspaceTenant(client, 'Export', {
      AppPermissions.exportRead,
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: const MaterialApp(
          home: OrderWorkScreen(workspace: DepartmentWorkspace.export),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(client.lastGet, '/order-work?department=EXPORT');
    expect(find.text('PO-124'), findsOneWidget);
    expect(find.text('40% ready · 4 of 10 cartons packed'), findsOneWidget);
    expect(find.text('Mark packed'), findsNothing);
    expect(find.text('Private line'), findsNothing);
  });

  testWidgets('exporters can mark a packed assigned item shipped', (
    tester,
  ) async {
    final client = _WorkClient(includeExportAssignments: true);
    final tenant = _WorkspaceTenant(client, 'Export', {
      AppPermissions.exportRead,
    });
    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: const MaterialApp(
          home: OrderWorkScreen(workspace: DepartmentWorkspace.export),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Waiting for packing'), findsOneWidget);
    await tester.tap(find.text('Mark shipped'));
    await tester.pumpAndSettle();
    expect(client.lastPatch, isNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Mark shipped').last);
    await tester.pumpAndSettle();
    expect(
      client.lastPatch,
      '/purchase-orders/order-124/items/export-ready/shipping',
    );
    expect(client.patchBody, {'shipped_cartons': 4, 'item_status': 'SHIPPED'});
    expect(find.text('Item marked as shipped'), findsOneWidget);
    await tester.tap(find.text('Back to orders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('4 of 4 cartons shipped'), findsOneWidget);
    expect(find.text('Mark shipped'), findsNothing);
  });

  testWidgets(
    'supervisor must choose a cold room before completing surplus production',
    (tester) async {
      final client = _WorkClient();
      final tenant = _WorkspaceTenant(client, 'Supervisor', {
        AppPermissions.productionRead,
      });
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<TenantProvider>.value(value: tenant),
            ChangeNotifierProvider(
              create: (_) => ProductionProvider(apiClient: client),
            ),
          ],
          child: const MaterialApp(
            home: OrderWorkScreen(workspace: DepartmentWorkspace.supervisor),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('PO-124'));
      await tester.pumpAndSettle();
      expect(find.textContaining('27 of 200 packets completed'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Update production'));
      await tester.pumpAndSettle();

      final markDone = find.widgetWithText(
        FilledButton,
        'Mark production done',
      );
      final increase = find.widgetWithIcon(IconButton, Icons.add);
      final decrease = find.widgetWithIcon(IconButton, Icons.remove);
      expect(tester.widget<FilledButton>(markDone).onPressed, isNull);
      expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, '27');
      await tester.tap(increase);
      await tester.pumpAndSettle();
      expect(find.text('14% complete'), findsOneWidget);
      expect(find.text('28 of 200 packets completed'), findsOneWidget);
      expect(tester.widget<FilledButton>(markDone).onPressed, isNull);
      await tester.enterText(find.byType(TextField).last, '100');
      await tester.pumpAndSettle();
      expect(find.text('50% complete'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '200');
      await tester.pumpAndSettle();
      expect(find.text('100% complete'), findsOneWidget);
      expect(tester.widget<FilledButton>(markDone).onPressed, isNotNull);
      await tester.tap(increase);
      await tester.pumpAndSettle();
      expect(find.text('201 of 200 packets completed'), findsOneWidget);
      expect(find.text('1 extra packet'), findsOneWidget);
      expect(
        tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        ).backgroundColor,
        const Color(0xFFDC2626),
      );
      expect(tester.widget<FilledButton>(markDone).onPressed, isNull);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cold Room A').last);
      await tester.pumpAndSettle();
      await tester.ensureVisible(markDone);
      await tester.tap(markDone);
      await tester.pumpAndSettle();
      expect(client.lastPatch, '/production/assignments/assignment-1/progress');
      expect(client.patchBody, {
        'remaining_packets': 0,
        'mark_done': true,
        'surplus_packets': 1,
        'expected_assigned_packets': 200,
        'surplus_store_room_id': 'room-a',
      });
      expect(find.text('Production done'), findsOneWidget);
      expect(tester.widget<IconButton>(increase).onPressed, isNull);
      expect(tester.widget<IconButton>(decrease).onPressed, isNull);
    },
  );

  testWidgets('QC item cards show ordered packets', (tester) async {
    final client = _WorkClient();
    final tenant = _WorkspaceTenant(client, 'Quality Assurance', {});
    addTearDown(tenant.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: const MaterialApp(
          home: OrderWorkScreen(workspace: DepartmentWorkspace.quality),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('PO-124'));
    await tester.pumpAndSettle();
    expect(find.textContaining('100 ordered packets'), findsOneWidget);
    expect(find.textContaining('ordered cartons'), findsNothing);
  });

  testWidgets('Quality Assurance opens assigned QC work and saves a remark', (
    tester,
  ) async {
    final client = _WorkClient();
    final tenant = _WorkspaceTenant(client, 'Quality Assurance', {});
    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: MaterialApp(
          home: Scaffold(
            body: DepartmentWorkspaceView(
              workspace: DepartmentWorkspace.resolve(tenant)!,
              onRefresh: () async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(client.lastGet, '/order-work?department=QC');
    await tester.tap(find.text('PO-124'));
    await tester.pumpAndSettle();
    final qc = find.widgetWithText(FilledButton, 'Mark as checked');
    expect(find.byTooltip('Increase packed cartons'), findsNothing);
    expect(find.text('10 cartons'), findsNothing);
    final waiting = find.widgetWithText(FilledButton, 'Waiting for production');
    expect(tester.widget<FilledButton>(waiting).onPressed, isNull);
    expect(qc, findsNothing);
    client.qcProducedCartons = 10;
    await tester.tap(find.byTooltip('Refresh orders'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(qc).onPressed, isNotNull);
    final remark = find.widgetWithText(TextFormField, 'Remark');
    expect(remark, findsOneWidget);
    await tester.ensureVisible(qc);
    await tester.tap(qc);
    await tester.pumpAndSettle();
    expect(find.text('Enter an inspection remark.'), findsOneWidget);
    expect(client.lastPatch, isNull);
    await tester.enterText(remark, '  Inspection completed  ');
    await tester.ensureVisible(qc);
    await tester.tap(qc);
    await tester.pumpAndSettle();
    expect(
      client.lastPatch,
      '/order-work/order-124/items/item-123/quality-check',
    );
    expect(client.patchBody, {'note': 'Inspection completed'});
    expect(find.text('QC marked done'), findsOneWidget);
    await tester.tap(find.text('Back to orders'));
    await tester.pumpAndSettle();
    expect(find.text('Inspection completed'), findsOneWidget);
    expect(qc, findsNothing);
  });

  testWidgets('Planning shows completed packets before a carton is complete', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = _WorkClient(includeSecondOrder: true, planningCompletedPackets: 6);
    final tenant = _WorkspaceTenant(client, 'Production Manager', {});

    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: const MaterialApp(
          home: OrderWorkScreen(workspace: DepartmentWorkspace.productionManager),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('PO-125'), findsOneWidget);
    final order = find.text('PO-124');
    expect(find.ancestor(of: order, matching: find.byType(OrderSplitView)), findsOneWidget);
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpAndSettle();
    expect(find.byType(OrderSplitView), findsNothing);
    expect(tester.getSize(find.byType(Card).first).width, lessThan(320));
    expect(tester.widget<TextField>(find.byType(TextField)).decoration?.hintText, 'Search POs');
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '124');
    await tester.pumpAndSettle();
    expect(find.text('PO-125'), findsNothing);
    await tester.tap(order);
    await tester.pumpAndSettle();
    expect(find.byType(OrderSplitView), findsOneWidget);
    expect(find.text('Purchase order PO-124'), findsOneWidget);
    expect(order, findsOneWidget);
    expect(find.text('QC inspection'), findsOneWidget);
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpAndSettle();
    expect(find.text('Search items'), findsOneWidget);
    await tester.ensureVisible(find.text('Private line'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();
    final productionProgress = find.text('6 / 100 pkts');
    expect(productionProgress, findsOneWidget);
    expect(find.text('PO-125'), findsNothing);
    expect(find.text('Purchase orders / PO-124'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('124'), findsOneWidget);
    expect(find.text('PO-125'), findsNothing);
    await tester.tap(order);
    await tester.pumpAndSettle();
    expect(find.text('4 / 100 pkts'), findsOneWidget);
    await tester.tap(find.text('Private line'));
    await tester.pumpAndSettle();
    expect(find.text('6%'), findsOneWidget);
    expect(find.text('4%'), findsOneWidget);
    expect(find.text('PO-124 Overview'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(productionProgress, findsOneWidget);
  });

  testWidgets('Split packing saves packets per carton during production', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _WorkClient()
      ..packingQaDone = false
      ..packingProducedCartons = 0
      ..splitPacking = true;
    final tenant = _WorkspaceTenant(client, 'Packer', {AppPermissions.packingUpdate});
    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: const MaterialApp(
          home: OrderWorkScreen(workspace: DepartmentWorkspace.packing),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('PO-124'));
    await tester.pumpAndSettle();

    expect(find.text('Carton 5'), findsOneWidget);
    expect(find.text('Carton 6'), findsNothing);
    expect(find.text('0 / 8'), findsNWidgets(2));
    expect(find.text('0 / 12'), findsNWidgets(3));
    await tester.tap(find.byTooltip('Add packet to carton 3'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 12'), findsOneWidget);
    final firstCartonPlus = find.byWidgetPredicate(
      (widget) => widget is IconButton && widget.tooltip == 'Add packet to carton 1',
    );
    expect(tester.widget<IconButton>(firstCartonPlus).onPressed, isNull);
    await tester.tap(find.text('Update packing'));
    await tester.pumpAndSettle();
    expect(client.patchBody, {
      'packed_cartons': 0,
      'mark_packed': false,
      'packed_packets_by_carton': [0, 0, 1, 0, 0],
    });
  });

  testWidgets('packing card gates inline quantity controls and saves at 100%', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = _WorkClient();
    final tenant = _WorkspaceTenant(client, 'Packer', {
      AppPermissions.packingUpdate,
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<TenantProvider>.value(
        value: tenant,
        child: const MaterialApp(
          home: OrderWorkScreen(workspace: DepartmentWorkspace.packing),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('PO-124'));
    await tester.pumpAndSettle();

    client.packingQaDone = false;
    client.packingProducedCartons = 9;
    await tester.tap(find.byTooltip('Refresh orders'));
    await tester.pumpAndSettle();
    final update = find.widgetWithText(FilledButton, 'Update packing');
    expect(find.byTooltip('Waiting for production'), findsOneWidget);
    expect(tester.widget<FilledButton>(update).onPressed, isNull);

    client.packingProducedCartons = 10;
    await tester.tap(find.byTooltip('Refresh orders'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Waiting for QC'), findsOneWidget);
    expect(tester.widget<FilledButton>(update).onPressed, isNull);

    client.packingQaDone = true;
    client.savedPackedCartons = 9;
    await tester.pump(const Duration(seconds: 10));
    await tester.pump();
    await tester.pumpAndSettle();

    final markPacked = find.widgetWithText(FilledButton, 'Mark packed');
    final plus = find.widgetWithIcon(IconButton, Icons.add);
    final minus = find.widgetWithIcon(IconButton, Icons.remove);
    expect(find.byTooltip('Waiting for QC'), findsNothing);
    expect(markPacked, findsNothing);
    await tester.tap(minus);
    await tester.pumpAndSettle();
    expect(find.text('8'), findsOneWidget);
    expect(tester.widget<FilledButton>(update).onPressed, isNotNull);
    expect(client.lastPatch, isNull);

    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pumpAndSettle();
    expect(find.text('10'), findsOneWidget);
    expect(tester.widget<IconButton>(plus).onPressed, isNull);
    final saveResponse = Completer<void>();
    client.saveResponse = saveResponse.future;
    await tester.tap(find.widgetWithText(FilledButton, 'Mark packed').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('Hold on'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsWidgets);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    saveResponse.complete();
    await tester.pumpAndSettle();
    expect(find.text('Item marked as packed'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    await tester.tap(find.text('Back to orders'));
    await tester.pumpAndSettle();
    expect(find.text('PO-124'), findsOneWidget);
    expect(
      client.lastPatch,
      '/purchase-orders/order-124/items/item-123/packing',
    );
    expect(client.patchBody, {'packed_cartons': 10, 'mark_packed': true});
    expect(tester.takeException(), isNull);
  });

  test(
    'Operational queues follow carton progress and confirmed order status',
    () {
      PurchaseOrderModel order(String status, Map<String, dynamic> item) =>
          PurchaseOrderModel.fromJson({
            'status': status,
            'items': [item],
          });

      final line = {
        'cartons': 10,
        'completed_cartons': 10,
        'packed_cartons': 5,
        'shipped_cartons': 1,
      };
      expect(
        ProductionQueue.inspection.matches(order('IN_PRODUCTION', line)),
        isTrue,
      );
      final passed = {...line, 'qc_passed': true};
      expect(
        ProductionQueue.inspection.matches(order('IN_PRODUCTION', passed)),
        isFalse,
      );
      expect(
        ProductionQueue.packing.matches(order('IN_PRODUCTION', passed)),
        isTrue,
      );
      expect(
        ProductionQueue.dispatch.matches(order('IN_PRODUCTION', passed)),
        isTrue,
      );
      expect(ProductionQueue.packing.matches(order('DRAFT', passed)), isFalse);
      expect(order('DRAFT', passed).wasConfirmed, isFalse);
      expect(order('CANCELLED', passed).wasConfirmed, isFalse);
      expect(order('DELIVERED', passed).wasConfirmed, isTrue);
    },
  );
}

class _DirectoryClient extends ApiClient {
  Object? addedUser;
  bool departmentReadFails = false;

  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    if (endpoint == '/tenants/test-tenant/permissions') {
      return {
        'is_admin': false,
        'has_all_departments_access': false,
        'department_ids': ['administrator'],
        'permissions': [AppPermissions.userRead],
        'departments': [
          {
            'department_id': 'administrator',
            'department_name': 'Administrator',
            'permission_ids': [AppPermissions.userRead],
          },
        ],
      };
    }
    if (endpoint == '/users/search-global?q=user') {
      return [
        {'user_name': 'owner', 'is_in_current_tenant': true, 'is_available': false},
        {'user_name': 'assigned-user', 'is_in_other_tenant': true, 'is_available': false},
        {'user_id': 'available', 'user_name': 'available-user', 'is_available': true},
      ];
    }
    if (endpoint == '/users/search-global?q=') {
      return [
        {'user_id': 'new-packer', 'user_name': 'new-packer',
         'full_name': 'New Packer', 'email_address': 'packer@example.com',
         'phone_number': '+91 98765 43210',
         'is_available': true},
      ];
    }
    if (endpoint == '/departments') {
      if (departmentReadFails) throw ApiException('Directory unavailable');
      return [
        {'department_id': 'packing', 'department_name': 'Packing'},
        {'department_id': 'sales', 'department_name': 'Sales'},
      ];
    }
    if (endpoint == '/users') {
      return [
        {
          'user_id': 'packer',
          'full_name': 'Packing User',
          'department_ids': ['packing'],
        },
        {
          'user_id': 'salesperson',
          'full_name': 'Sales User',
          'department_ids': ['sales'],
        },
        if (addedUser != null)
          {
            'user_id': 'new-packer',
            'full_name': 'New Packer',
            'department_ids': ['packing'],
          },
      ];
    }
    return [];
  }

  @override
  Future<dynamic> post(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    if (endpoint == '/tenants/add-user') addedUser = body;
    return <String, dynamic>{};
  }
}

class _WorkspaceTenant extends TenantProvider {
  _WorkspaceTenant(ApiClient client, this.name, this.permissions)
    : super(apiClient: client);

  final String name;
  final Set<String> permissions;

  @override
  String get selectedDepartmentName => name;

  @override
  bool get isTenantAdmin => name == 'Administrator';

  @override
  TenantOption get activeTenant => TenantOption(
    tenantId: 'test-tenant',
    companyName: isTenantAdmin ? '' : 'Test Organization',
    isAdmin: isTenantAdmin,
  );

  @override
  bool hasPermission(String permissionId) => permissions.contains(permissionId);
}

class _SettingsTenant extends _WorkspaceTenant {
  _SettingsTenant(ApiClient client) : super(client, 'Production Manager', {});

  @override
  bool get hasLoadedPermissions => true;

  @override
  Future<void> loadTenantPermissions() async {}
}

class _SettingsAuth extends AuthProvider {
  _SettingsAuth({required super.apiClient});

  @override
  final user = AuthUser(
    userId: 'settings-user',
    userName: 'production',
    fullName: 'Production User',
    emailAddress: 'production@example.com',
  );
}

class _WorkClient extends ApiClient {
  _WorkClient({
    this.includeSecondOrder = false,
    this.planningCompletedPackets,
    this.includeExportAssignments = false,
  });

  final bool includeSecondOrder;
  final int? planningCompletedPackets;
  final bool includeExportAssignments;
  String? lastGet;
  String? lastPut;
  String? lastDelete;
  Object? putBody;
  String? lastPatch;
  Object? patchBody;
  Future<Map<String, dynamic>>? staffResponse;
  Future<void>? saveResponse;
  int qcProducedCartons = 9;
  bool packingQaDone = true;
  bool splitPacking = false;
  int savedPackedCartons = 0;
  int packingProducedCartons = 10;
  int staffRequests = 0;
  final itemAssignments = <String, Map<String, dynamic>>{};

  @override
  Future<dynamic> delete(String endpoint, {Map<String, String>? headers}) async {
    lastDelete = endpoint;
  }

  @override
  Future<dynamic> put(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
    bool reportSuccess = true,
  }) async {
    lastPut = endpoint;
    putBody = body;
    if (endpoint == '/qc/ratechart') {
      return {...body as Map, 'country': 'United States', 'country_code': 'US', 'currency_code': 'USD'};
    }
    final orders = await get('/purchase-orders') as List;
    return {...orders.first as Map<String, dynamic>, 'status': body['status']};
  }

  @override
  Future<dynamic> patch(
    String endpoint, {
    dynamic body,
    Map<String, String>? headers,
  }) async {
    lastPatch = endpoint;
    patchBody = body;
    await saveResponse;
    if (endpoint.contains('/items/item-126/assignments/')) {
      final stage = endpoint.split('/').last;
      final userId = body['user_id'];
      if (userId == null) {
        itemAssignments.remove('${stage}_assignment');
      } else {
        itemAssignments['${stage}_assignment'] = {
          'user_id': userId,
          'name': stage == 'packing' ? 'Packing Tester' : 'Export Tester',
          'assigned_at': '2026-11-28',
          'target_date': body['target_date'],
        };
      }
    }
    return {'success': true};
  }

  @override
  Future<dynamic> get(String endpoint, {Map<String, String>? headers}) async {
    lastGet = endpoint;
    if (endpoint == '/countries') {
      return [
        {'code': 'IN', 'name': 'India', 'currency_code': 'INR', 'currency_decimals': 2},
        {'code': 'GB', 'name': 'United Kingdom', 'currency_code': 'GBP', 'currency_decimals': 2},
        {'code': 'US', 'name': 'United States', 'currency_code': 'USD', 'currency_decimals': 2},
      ];
    }
    if (endpoint == '/qc/ratechart') {
      return {
        'entries': [
          {'item_id': 'peas', 'country': 'India', 'country_code': 'IN', 'price_inr': 125},
          {'item_id': 'peas', 'country': 'United Kingdom', 'country_code': 'GB', 'price_inr': 175},
        ],
        'items': [
          {'item_id': 'peas', 'item_name': 'Frozen peas'},
          {'item_id': 'carrots', 'item_name': 'Carrots'},
        ],
      };
    }
    if (endpoint == '/production/surplus-destinations') {
      return [
        {'store_room_id': 'room-a', 'room_name': 'Cold Room A'},
      ];
    }
    if (endpoint == '/order-work/staff') {
      staffRequests++;
      final response = staffResponse;
      if (response != null) return response;
      return {
        'quality': [
          {'user_id': 'qa-1', 'name': 'QC Tester'},
        ],
      };
    }
    if (endpoint != '/purchase-orders' &&
        !endpoint.startsWith('/order-work?')) {
      return <Map<String, dynamic>>[];
    }
    return <Map<String, dynamic>>[
      {
        'tenant_id': 'test-tenant',
        'po_id': 'order-124',
        'po_number': 'PO-124',
        'po_date': '2026-11-28',
        'customer_name': 'Test Customer',
        'status': includeSecondOrder ? 'DRAFT' : 'CONFIRMED',
        'editable': true,
        'total_cartons': 10,
        'packed_cartons': 4,
        if (includeExportAssignments)
          'assigned_items': [
            {
              'item_id': 'export-ready',
              'item_name': 'Ready line',
              'cartons': 4,
              'packed_cartons': 4,
              'packing_done': true,
              'shipped_cartons': lastPatch?.endsWith('/shipping') == true
                  ? 4
                  : 0,
            },
            {
              'item_id': 'export-waiting',
              'item_name': 'Waiting line',
              'cartons': 6,
              'packed_cartons': 0,
              'shipped_cartons': 0,
            },
          ],
        'items': [
          {
            'item_id': 'item-123',
            'item_name': 'Private line',
            'cartons': 10,
            'total_packets': 100,
            if (endpoint == '/order-work?department=QC')
              'completed_cartons': qcProducedCartons,
            if (endpoint == '/order-work?department=QC' &&
                lastPatch?.endsWith('/quality-check') == true) ...{
              'checked_at': '2026-11-28T10:00:00Z',
              'note': (patchBody as Map)['note'],
            },
            if (endpoint == '/order-work?department=PACKER') ...{
              'packed_cartons': savedPackedCartons,
              'completed_cartons': packingProducedCartons,
              if (splitPacking) ...{
                'cartons': 5,
                'carton_groups': [
                  {'cartons': 2, 'packets_per_carton': 8},
                  {'cartons': 3, 'packets_per_carton': 12},
                ],
                'packing_available_packets': 1,
                'packed_packets_by_carton': [0, 0, 0, 0, 0],
              },
            },
            if (endpoint == '/order-work?department=PACKER' && packingQaDone)
              'checked_at': '2026-11-28T10:00:00Z',
            if (endpoint == '/order-work?department=SUPERVISOR')
              'assignments': [
                {
                  'assignment_id': 'assignment-1',
                  'assigned_cartons': 2,
                  'assigned_packets': 200,
                  'remaining_packets': 173,
                  'completed_cartons': 0,
                  'status': 'PENDING',
                },
              ],
            if (planningCompletedPackets != null &&
                endpoint == '/order-work?department=PRODUCTION_MANAGER') ...{
              'packed_cartons': 0,
              'packed_packets': 4,
            },
            if (includeSecondOrder &&
                endpoint == '/order-work?department=PRODUCTION_MANAGER') ...{
              'qa_user_id': 'qa-1',
              'qa_assignee': 'QC Tester',
              'checked_at': '2026-11-28T11:15:00Z',
              'qa_completion_history': [
                {
                  'at': '2026-11-28T11:15:00Z',
                  'user_id': 'qa-1',
                  'note': 'Inspection passed',
                },
              ],
            },
            if (includeSecondOrder &&
                endpoint == '/order-work?department=PRODUCTION_MANAGER')
              'assignments': [
                {
                  'assignment_id': 'assignment-1',
                  'assignee': 'Supervisor Tester',
                  'assigned_cartons': 5,
                  'assigned_packets': 50,
                  'remaining_packets': 50 - (planningCompletedPackets ?? 20),
                  'completed_cartons': planningCompletedPackets == null ? 2 : 0,
                  'assigned_at': '2026-11-27',
                  'target_date': '2026-12-10',
                  'progress_history': [
                    {
                      'at': '2026-11-28T11:10:00Z',
                      'supervisor_name': 'Supervisor Tester',
                      'previous_cartons': 0,
                      'completed_cartons': 2,
                    },
                  ],
                },
              ],
          },
          if (includeSecondOrder &&
              endpoint == '/order-work?department=PRODUCTION_MANAGER')
            {
              'item_id': 'item-126',
              'item_name': 'Additional line',
              ...itemAssignments,
              'cartons': 5,
              if (lastPatch ==
                  '/order-work/order-124/items/item-126/quality-assignment') ...{
                'qa_user_id': 'qa-1',
                'qa_assignee': 'QC Tester',
                'target_date': (patchBody as Map)['target_date'],
              },
            },
        ],
      },
      if (includeSecondOrder)
        {
          'tenant_id': 'test-tenant',
          'po_id': 'order-125',
          'po_number': 'PO-125',
          'po_date': '2026-11-27',
          'customer_name': 'Second Customer',
          'status': endpoint == '/order-work?department=PRODUCTION_MANAGER'
              ? 'SHIPPED'
              : 'DRAFT',
          'editable': true,
          'items': [
            {
              'item_id': 'item-125',
              'item_name': 'Second item',
              'cartons': 5,
              if (endpoint == '/order-work?department=PACKER' && packingQaDone)
                'checked_at': '2026-11-28T10:00:00Z',
            },
          ],
        },
    ];
  }
}
