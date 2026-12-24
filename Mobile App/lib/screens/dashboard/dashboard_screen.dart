import '../../widgets/cpms_filter_menu.dart';
import '../../widgets/cpms_export_button.dart';
import '../../core/theme/app_theme.dart';

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_page_route.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/auth_provider.dart';
import '../../providers/qc_daily_report_provider.dart';
import '../../providers/department_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/purchase_order_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../providers/emergency_contacts_provider.dart';
import 'department_alerts_page.dart';
import 'department_workspace.dart';
import 'manage_emergency_contacts_modal.dart';
import 'signage_embed_banner.dart';
import '../departments/departments_list_screen.dart';
import '../items/item_detail_screen.dart';
import '../items/items_list_screen.dart';
import '../purchase_orders/purchase_orders_list_screen.dart';
import '../production/production_hub_screen.dart';
import '../store_rooms/store_rooms_list_screen.dart';
import '../../utils/app_update_helper.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/cpms_bottom_nav_bar.dart';
import '../../widgets/cpms_web_nav_actions.dart';
import '../../widgets/cpms_skeleton.dart';
import '../../widgets/app_footer.dart';

class DashboardScreen extends StatefulWidget {
  final int initialNavIndex;
  const DashboardScreen({super.key, this.initialNavIndex = 2});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardRouteObserver extends NavigatorObserver {
  _DashboardRouteObserver(this.onRootChanged);

  final ValueChanged<bool> onRootChanged;
  int _routeCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _routeCount++;
    onRootChanged(_routeCount <= 1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_routeCount > 1) _routeCount--;
    onRootChanged(_routeCount <= 1);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (_routeCount > 1) _routeCount--;
    onRootChanged(_routeCount <= 1);
  }
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  Timer? _dataRefreshTimer;
  bool _refreshingData = false;
  late int _currentNavIndex;
  late final ValueNotifier<int> _currentNavIndexNotifier;
  late final _DashboardRouteObserver _routeObserver;
  bool _isRootRoute = true;
  final GlobalKey<NavigatorState> _shellNavigatorKey =
      GlobalKey<NavigatorState>();

  // Universal Search State
  final TextEditingController _searchController = TextEditingController();
  String _universalSearchQuery = '';
  String _selectedSearchModule = 'ALL'; // 'ALL', 'ITEMS', 'STORE_ROOMS'

  // Settings View State
  final _firstNameFocus = FocusNode();
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  String _selectedTimezone = 'English (US) — UTC-5 EST';
  bool _settingsInitialized = false;
  bool _isSavingSettings = false;

  /// Temporary flag to hide emergency contacts section
  static const bool _showEmergencyContacts = false;

  @override
  void initState() {
    super.initState();
    CpmsWebNavActions.onNavigate = _handleNavTap;
    _routeObserver = _DashboardRouteObserver((isRoot) {
      if (mounted && _isRootRoute != isRoot) {
        setState(() => _isRootRoute = isRoot);
      }
    });
    WidgetsBinding.instance.addObserver(this);
    _dataRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) unawaited(_loadInitialData(background: true));
    });
    _currentNavIndex = widget.initialNavIndex;
    _currentNavIndexNotifier = ValueNotifier<int>(widget.initialNavIndex);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadInitialData();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_loadInitialData(background: true));
    }
  }

  @override
  void dispose() {
    if (CpmsWebNavActions.onNavigate == _handleNavTap) {
      CpmsWebNavActions.onNavigate = null;
    }
    WidgetsBinding.instance.removeObserver(this);
    _dataRefreshTimer?.cancel();
    _searchController.dispose();
    _firstNameFocus.dispose();
    _firstNameController.dispose();
    _lastNameController.dispose();
    _phoneController.dispose();
    _currentNavIndexNotifier.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData({bool background = false}) async {
    if (!mounted || _refreshingData) return;
    _refreshingData = true;
    try {
      final tenant = context.read<TenantProvider>();
      final inventory = context.read<InventoryProvider>();
      final dept = context.read<DepartmentProvider>();
      final orders = context.read<PurchaseOrderProvider>();
      final contacts = context.read<EmergencyContactsProvider>();
      final daily = context.read<QcDailyReportProvider?>();
      Future<void> load() async {
        if (!background) await tenant.loadTenantPermissions();
        if (!mounted) return;
        await Future.wait([
          if (background) ...[
            tenant.loadTenantPermissions(),
            tenant.apiClient.refreshLoadedPages(),
          ],
          if (!background && tenant.hasPermission(AppPermissions.userRead))
            dept.loadTenantUsers(),
          if (tenant.hasPermission(AppPermissions.itemRead))
            inventory.loadItems(),
          if (tenant.hasPermission(AppPermissions.storeroomRead))
            inventory.loadStoreRooms(),
          if (!background &&
              DepartmentWorkspace.resolve(tenant) == DepartmentWorkspace.sales)
            orders.loadPurchaseOrders(),
          if (!background &&
              daily != null &&
              DepartmentWorkspace.resolve(tenant) ==
                  DepartmentWorkspace.quality)
            daily.loadDailyReports(
              DateTime.now().toIso8601String().substring(0, 10),
            ),
          if (!background && _showEmergencyContacts) contacts.loadContacts(),
        ]);
      }

      await load();
    } finally {
      _refreshingData = false;
    }
  }

  Future<void> _pickAndUploadAvatar(BuildContext context) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final filename = picked.name;

      if (!context.mounted) return;
      final auth = Provider.of<AuthProvider>(context, listen: false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 12),
              Text('Uploading profile picture to AWS S3...'),
            ],
          ),
          duration: Duration(seconds: 2),
        ),
      );

      final ok = await auth.updateProfilePicture(bytes, filename);
      if (context.mounted) {
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Profile picture updated successfully!'),
              backgroundColor: AppTheme.ink,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(auth.errorMessage ?? 'Upload failed'),
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error selecting photo: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  void _showProfileModal(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final tenant = context.read<TenantProvider>();
    final user = auth.user;

    openCpmsSelectionPage(
      context: context,
      title: 'Account profile',
      scroll: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Consumer<AuthProvider>(
                  builder: (context, currentAuth, _) {
                    final currentUser = currentAuth.user ?? user;
                    final avatarUrl = ApiConstants.resolveImageUrl(
                      currentUser?.avatarUrl,
                    );
                    return Column(
                      children: [
                        InkWell(
                          onTap: () => _pickAndUploadAvatar(context),
                          borderRadius: BorderRadius.circular(35),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 32,
                                backgroundColor: AppTheme.ink,
                                backgroundImage: avatarUrl != null
                                    ? NetworkImage(avatarUrl)
                                    : null,
                                child: avatarUrl == null
                                    ? Text(
                                        currentUser != null &&
                                                currentUser.fullName.isNotEmpty
                                            ? currentUser.fullName[0]
                                                  .toUpperCase()
                                            : 'U',
                                        style: const TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      )
                                    : null,
                              ),
                              Positioned(
                                bottom: -2,
                                right: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: AppTheme.ink,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.camera_alt,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => _pickAndUploadAvatar(context),
                          child: const Text(
                            'Change Photo',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.ink,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          currentUser?.fullName ?? 'Authenticated User',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          currentUser?.emailAddress ?? '',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: const Icon(Icons.logout, color: Color(0xFFDC2626)),
                  title: const Text(
                    'Sign Out',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFDC2626),
                    ),
                  ),
                  onTap: () async {
                    final navigator = Navigator.of(
                      context,
                      rootNavigator: true,
                    );
                    Navigator.pop(ctx);
                    tenant.clear();
                    context.read<InventoryProvider>().clear();
                    context.read<DepartmentProvider>().clear();
                    await auth.signOut();
                    if (!mounted) return;
                    navigator.pushNamedAndRemoveUntil(
                      '/signin',
                      (route) => false,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _handleNavTap(int index) {
    final dashboardRoute = ModalRoute.of(context);
    Navigator.of(context, rootNavigator: true).popUntil(
      (route) => route == dashboardRoute || route.isFirst,
    );
    if (_currentNavIndex == index) {
      _shellNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    } else {
      _shellNavigatorKey.currentState?.popUntil((route) => route.isFirst);
      _currentNavIndexNotifier.value = index;
      setState(() => _currentNavIndex = index);
    }
  }

  Widget _buildWebNavigationBar(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final inventory = context.watch<InventoryProvider>();
    final workspace = DepartmentWorkspace.resolve(tenant);
    final hasAlerts =
        workspace == DepartmentWorkspace.storeRoom &&
        inventory.items.any((item) => item.isBelowReorderThreshold);
    final navTitle = switch (_currentNavIndex) {
      1 => 'Notifications',
      3 => 'Settings',
      _ => workspace?.title ?? 'Home',
    };

    return Material(
      color: AppTheme.slackAubergine,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(
            bottom: BorderSide(color: AppTheme.sidebarDivider, width: 1),
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                navTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
            ),
            CpmsWebNavActions(
              selectedIndex: _currentNavIndex,
              hasAlerts: hasAlerts,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final inventory = context.watch<InventoryProvider>();
    final deptProvider = context.watch<DepartmentProvider>();
    final activeTenant = tenant.activeTenant;
    final isAdmin = tenant.isTenantAdmin;

    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final isWide = screenWidth >= 650;

    // Resolve displayed department name (fixed single department assigned by Tenant Admin)
    final resolvedDeptName =
        tenant.selectedDepartmentName ??
        (isAdmin ? 'Administrator' : 'Assigned Department');

    // Module permission gating
    final hasItemAccess = isAdmin || tenant.hasAnyPermissionInModule('item');
    final hasStoreRoomAccess =
        isAdmin || tenant.hasAnyPermissionInModule('storeroom');
    final hasDeptAccess =
        isAdmin || tenant.hasAnyPermissionInModule('department');
    final hasUserAccess = isAdmin || tenant.hasAnyPermissionInModule('user');
    final hasPoAccess = isAdmin || tenant.hasAnyPermissionInModule('po');
    final hasProductionAccess =
        isAdmin ||
        tenant.hasPermission(AppPermissions.productionRead) ||
        tenant.hasPermission(AppPermissions.productionCreate) ||
        tenant.hasPermission(AppPermissions.productionUpdate) ||
        tenant.hasPermission(AppPermissions.packingUpdate) ||
        tenant.hasPermission(AppPermissions.exportUpdate) ||
        tenant.hasPermission(AppPermissions.qcRead) ||
        tenant.hasPermission(AppPermissions.qcCreate);

    final modules = <_DashboardModuleItem>[
      _DashboardModuleItem(
        title: 'Items &\nProducts',
        subtitle: 'Catalog & Stock Management',
        icon: Icons.view_in_ar_rounded,
        iconColor: AppTheme.ink,
        bgColor: AppTheme.softSurface,
        borderColor: AppTheme.workspaceBorder,
        isPermitted: hasItemAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ItemsListScreen()),
          );
        },
      ),
      _DashboardModuleItem(
        title: 'Store\nRooms',
        subtitle: 'Storage & Sections',
        icon: Icons.home_outlined,
        iconColor: AppTheme.ink,
        bgColor: AppTheme.softSurface,
        borderColor: AppTheme.workspaceBorder,
        isPermitted: hasStoreRoomAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StoreRoomsListScreen()),
          );
        },
      ),
      _DashboardModuleItem(
        title: 'Purchase\nOrders',
        subtitle: 'Orders & Shipment Planning',
        icon: Icons.receipt_long_outlined,
        iconColor: AppTheme.ink,
        bgColor: AppTheme.softSurface,
        borderColor: AppTheme.workspaceBorder,
        isPermitted: hasPoAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PurchaseOrdersListScreen()),
          );
        },
      ),
      _DashboardModuleItem(
        title: 'Production\nLines',
        subtitle: 'Supervisors & Line Completion',
        icon: Icons.output_rounded,
        iconColor: AppTheme.ink,
        bgColor: AppTheme.softSurface,
        borderColor: AppTheme.workspaceBorder,
        isPermitted: hasProductionAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ProductionHubScreen()),
          );
        },
      ),
      _DashboardModuleItem(
        title: 'Users &\nDepts',
        subtitle: 'Staff, Structure & RBAC',
        icon: Icons.people_outline_rounded,
        iconColor: AppTheme.ink,
        bgColor: AppTheme.softSurface,
        borderColor: AppTheme.workspaceBorder,
        isPermitted: hasDeptAccess || hasUserAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const DepartmentsListScreen()),
          );
        },
      ),
    ];

    final allowedModules = modules.where((m) => m.isPermitted).toList();

    final tenantDisplayName =
        activeTenant != null && activeTenant.companyName.isNotEmpty
        ? activeTenant.companyName.toLowerCase()
        : 'organization';
    const horizontalPadding = AppTheme.pageHorizontalPadding;

    final shellTheme = Theme.of(context).copyWith(
      appBarTheme: Theme.of(context).appBarTheme.copyWith(
        backgroundColor: AppTheme.slackAubergine,
        surfaceTintColor: AppTheme.slackAubergine,
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        actionsIconTheme: const IconThemeData(color: Colors.white),
        shape: Border(
          bottom: BorderSide(color: AppTheme.sidebarDivider, width: 1),
        ),
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
    );

    final useTopNav = CpmsWebNavActions.usesTopNav(context);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          if (useTopNav && _isRootRoute)
            SafeArea(bottom: false, child: _buildWebNavigationBar(context)),
          Expanded(
            child: Theme(
              data: useTopNav ? shellTheme : Theme.of(context),
              child: PopScope(
                canPop: false,
                onPopInvokedWithResult: (didPop, result) {
                  if (didPop) return;
                  final nav = _shellNavigatorKey.currentState;
                  if (nav != null && nav.canPop()) {
                    nav.pop();
                  }
                },
                child: Navigator(
                  key: _shellNavigatorKey,
                  observers: [_routeObserver],
                  onGenerateRoute: (settings) {
                    return MaterialPageRoute(
                      settings: settings,
                      builder: (navContext) => ValueListenableBuilder<int>(
                        valueListenable: _currentNavIndexNotifier,
                        builder: (context, activeNavIndex, _) {
                          final currentTenant = context.watch<TenantProvider>();
                          final profile = context
                              .select<AuthProvider, AuthUser?>(
                                (auth) => auth.user,
                              );
                          final profileName = profile?.fullName.trim() ?? '';
                          final workspace = DepartmentWorkspace.resolve(
                            currentTenant,
                          );
                          return SafeArea(
                            top: !useTopNav,
                            child: activeNavIndex == 2 && workspace != null
                                ? DepartmentWorkspaceView(
                                    key: ValueKey((
                                      currentTenant.activeTenant?.tenantId,
                                      workspace,
                                    )),
                                    workspace: workspace,
                                    onRefresh: _loadInitialData,
                                    userName: profileName,
                                    userAvatarUrl: ApiConstants.resolveImageUrl(
                                      profile?.avatarUrl,
                                    ),
                                    onProfileTap: () =>
                                        _showProfileModal(context),
                                  )
                                : activeNavIndex == 1
                                ? DepartmentAlertsPage(
                                    key: ValueKey((
                                      currentTenant.activeTenant?.tenantId,
                                      workspace,
                                    )),
                                    workspace: workspace,
                                    inventory: inventory,
                                    canOpenItems: currentTenant.hasPermission(
                                      AppPermissions.itemRead,
                                    ),
                                    canOpenStoreRooms: currentTenant
                                        .hasPermission(
                                          AppPermissions.storeroomRead,
                                        ),
                                    onRefresh: _loadInitialData,
                                  )
                                : _buildCurrentTabBody(
                                    activeNavIndex: activeNavIndex,
                                    isWide: isWide,
                                    horizontalPadding: horizontalPadding,
                                    tenant: currentTenant,
                                    inventory: inventory,
                                    deptProvider: deptProvider,
                                    allowedModules: allowedModules,
                                    resolvedDeptName: resolvedDeptName,
                                    tenantDisplayName: tenantDisplayName,
                                    isAdmin: isAdmin,
                                  ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: useTopNav
          ? null
          : ValueListenableBuilder<int>(
              valueListenable: _currentNavIndexNotifier,
              builder: (context, activeNavIndex, _) => CpmsBottomNavBar(
                currentIndex: activeNavIndex,
                onNavTap: _handleNavTap,
              ),
            ),
    );
  }

  Widget _buildCurrentTabBody({
    int? activeNavIndex,
    required bool isWide,
    required double horizontalPadding,
    required TenantProvider tenant,
    required InventoryProvider inventory,
    required DepartmentProvider deptProvider,
    required List<_DashboardModuleItem> allowedModules,
    required String resolvedDeptName,
    required String tenantDisplayName,
    required bool isAdmin,
  }) {
    final effectiveNavIndex = activeNavIndex ?? _currentNavIndex;
    if (effectiveNavIndex == 0) {
      return _buildUniversalSearchView(
        isWide: isWide,
        horizontalPadding: horizontalPadding,
        tenant: tenant,
        inventory: inventory,
        deptProvider: deptProvider,
      );
    } else if (effectiveNavIndex == 3) {
      return _buildSettingsView(
        horizontalPadding: horizontalPadding,
        tenant: tenant,
      );
    }

    // Default: Modules Operations Tab (Tab 2)
    if (!tenant.hasLoadedPermissions &&
        !tenant.isTenantAdmin &&
        allowedModules.isEmpty) {
      return ListView(
        padding: EdgeInsets.all(horizontalPadding),
        children: [
          Text(
            tenant.activeTenant?.companyName ?? 'Home',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 20),
          SignageEmbedBanner(isWide: isWide),
          const SizedBox(height: 20),
          const SkeletonRows(),
        ],
      );
    }
    return RefreshIndicator(
      color: AppTheme.ink,
      onRefresh: _loadInitialData,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: isWide ? 28 : 24,
            ),
            children: [
              // 0. High-Tech Factory Banner Ad / Browser View Widget
              _buildBannerAd(isWide: isWide),
              SizedBox(height: isWide ? 28 : 20),

              // 1. Modules Section Header
              Text(
                'Modules',
                style: TextStyle(
                  fontSize: isWide ? 26 : 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'modules that your account have access in this tenant',
                style: TextStyle(
                  fontSize: isWide ? 13.5 : 12,
                  color: AppTheme.secondaryInk,
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: isWide ? 28 : 16),

              // 2. Apps Launcher Row/Wrap (Responsive: 5 on wide/tablet, 3-4 on mobile)
              if (allowedModules.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.softSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.workspaceBorder),
                  ),
                  child: Column(
                    children: [
                      const Center(
                        child: Text(
                          'No operational modules permitted for your current department scope.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppTheme.secondaryInk,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () {
                          tenant.loadTenantPermissions();
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text(
                          'Refresh Permissions',
                          style: TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.ink,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          side: const BorderSide(color: AppTheme.strongBorder),
                        ),
                      ),
                    ],
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    // On tablet/web, show all 5 modules across the row as in reference image.
                    // On mobile, clamp columns between 3 and 4.
                    final count = (width >= 560 || isWide)
                        ? 5
                        : (width / 88).floor().clamp(3, 4);
                    final spacing = isWide ? 16.0 : 6.0;
                    final itemWidth =
                        ((width - ((count - 1) * spacing)) / count)
                            .floorToDouble();
                    return Wrap(
                      spacing: spacing,
                      runSpacing: isWide ? 20 : 12,
                      alignment: WrapAlignment.start,
                      children: allowedModules.map((m) {
                        return SizedBox(
                          width: itemWidth,
                          child: _buildAppModuleItem(m, isWide: isWide),
                        );
                      }).toList(),
                    );
                  },
                ),

              // 3. Emergency Contacts Section (temporarily hidden)
              if (_showEmergencyContacts) ...[
                SizedBox(height: isWide ? 36 : 24),
                _buildEmergencyContactsSection(isWide: isWide),
              ],

              const AppFooter(topPadding: 16, bottomPadding: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // UNIVERSAL SEARCH SCREEN IMPLEMENTATION
  // ==========================================
  Widget _buildUniversalSearchView({
    required bool isWide,
    required double horizontalPadding,
    required TenantProvider tenant,
    required InventoryProvider inventory,
    required DepartmentProvider deptProvider,
  }) {
    final query = _universalSearchQuery.trim().toLowerCase();

    // Filter Items
    final matchingItems = inventory.items.where((i) {
      if (query.isEmpty) return true;
      return i.itemName.toLowerCase().contains(query) ||
          i.specification.toLowerCase().contains(query) ||
          i.itemType.toLowerCase().contains(query) ||
          (i.division != null && i.division!.toLowerCase().contains(query));
    }).toList();

    // Filter Store Rooms
    final matchingRooms = inventory.storeRooms.where((r) {
      if (query.isEmpty) return true;
      return r.roomName.toLowerCase().contains(query) ||
          r.roomCode.toLowerCase().contains(query) ||
          r.divisions.any((div) => div.toLowerCase().contains(query));
    }).toList();

    final showItems =
        _selectedSearchModule == 'ALL' || _selectedSearchModule == 'ITEMS';
    final showRooms =
        _selectedSearchModule == 'ALL' ||
        _selectedSearchModule == 'STORE_ROOMS';

    final totalResults =
        (showItems ? matchingItems.length : 0) +
        (showRooms ? matchingRooms.length : 0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
        child: Column(
          children: [
            // Search Input Field
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 8,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: CpmsSearchBar(
                      controller: _searchController,
                      hintText: 'Search across all modules...',
                      filter: CpmsFilterMenu(
                        label: 'Filter search by module',
                        options: const {
                          'ALL': 'All modules',
                          'ITEMS': 'Items & Products',
                          'STORE_ROOMS': 'Store Rooms',
                        },
                        value: _selectedSearchModule,
                        onChanged: (value) =>
                            setState(() => _selectedSearchModule = value),
                      ),
                      onChanged: (val) {
                        setState(() {
                          _universalSearchQuery = val;
                        });
                      },
                      onClear: () {
                        _searchController.clear();
                        setState(() {
                          _universalSearchQuery = '';
                        });
                      },
                    ),
                  ),
                  CpmsExportButton(
                    title: 'Search Results',
                    headers: const ['Module', 'Name', 'Details'],
                    rows: [
                      if (showItems)
                        for (final item in matchingItems)
                          ['Items', item.itemName, item.specification],
                      if (showRooms)
                        for (final room in matchingRooms)
                          ['Store Rooms', room.roomName, room.roomCode],
                    ],
                  ),
                ],
              ),
            ),

            const Divider(height: 12, color: AppTheme.softSurface),

            // Search Results List
            Expanded(
              child: RefreshIndicator(
                color: Colors.black,
                onRefresh: _loadInitialData,
                child: totalResults == 0
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.45,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.search_off,
                                    size: 48,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    query.isEmpty
                                        ? 'Type a keyword above to search across items, products, and store rooms.'
                                        : 'No matching results found for "$query".',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: AppTheme.secondaryInk,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontalPadding,
                          vertical: 10,
                        ),
                        children: [
                          // SECTION: ITEMS & PRODUCTS
                          if (showItems && matchingItems.isNotEmpty) ...[
                            _buildSearchSectionHeader('ITEMS & PRODUCTS'),
                            ...matchingItems.map((item) {
                              final room = inventory.storeRooms.firstWhere(
                                (r) => r.storeRoomId == item.storeRoomId,
                                orElse: () => StoreRoomModel(
                                  storeRoomId: '',
                                  tenantId: '',
                                  roomCode: '',
                                  roomName: 'Store Room',
                                  totalCapacityUnits: 0,
                                  currentOccupancyUnits: 0,
                                  capacityUtilizationPercentage: 0,
                                  activeBatchesCount: 0,
                                  isActive: true,
                                ),
                              );
                              final divInfo =
                                  item.division != null &&
                                      item.division!.isNotEmpty
                                  ? ' • ${item.division!}'
                                  : '';

                              return _buildSearchResultCard(
                                leadingIcon: Icons.view_in_ar_outlined,
                                imageUrl: item.imageUrl,
                                title:
                                    '${item.itemName} (${item.specification})',
                                subtitleLine1: item.itemType.replaceAll(
                                  '_',
                                  ' ',
                                ),
                                subtitleLine2: '${room.roomName}$divInfo',
                                badgeText:
                                    '${item.totalAvailableStock.toStringAsFixed(1)} ${item.measurementUnit}',
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          ItemDetailScreen(item: item),
                                    ),
                                  );
                                },
                              );
                            }),
                            const SizedBox(height: 16),
                          ],

                          // SECTION: STORE ROOMS
                          if (showRooms && matchingRooms.isNotEmpty) ...[
                            _buildSearchSectionHeader('STORE ROOMS'),
                            ...matchingRooms.map((room) {
                              final divCount = room.divisions.length;
                              final uniqueItemCount = room.items
                                  .map((it) => it.itemId)
                                  .where((id) => id.isNotEmpty)
                                  .toSet()
                                  .length;
                              return _buildSearchResultCard(
                                leadingIcon: Icons.inbox_outlined,
                                title: '${room.roomName} (${room.roomCode})',
                                subtitleLine1:
                                    '$divCount Sections active • $uniqueItemCount ${uniqueItemCount == 1 ? "Item" : "Items"}',
                                subtitleLine2: room.temperature != null
                                    ? 'Temp: ${room.temperature}°C'
                                    : 'Standard Store Room',
                                badgeText: room.temperature != null
                                    ? '${room.temperature}°C'
                                    : 'Active',
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const StoreRoomsListScreen(),
                                    ),
                                  );
                                },
                              );
                            }),
                            const SizedBox(height: 16),
                          ],

                          const AppFooter(topPadding: 16, bottomPadding: 24),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: AppTheme.secondaryInk,
        ),
      ),
    );
  }

  Widget _buildSearchResultCard({
    required IconData leadingIcon,
    String? imageUrl,
    required String title,
    String? subtitleLine1,
    String? subtitleLine2,
    required String badgeText,
    required VoidCallback onTap,
  }) {
    final resolvedUrl = ApiConstants.resolveImageUrl(imageUrl);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: AppTheme.workspaceBorder),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: resolvedUrl != null
                    ? Image.network(
                        resolvedUrl,
                        width: 44,
                        frameBuilder: CpmsSkeleton.imageFrame(44),
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.softSurface,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppTheme.workspaceBorder),
                          ),
                          child: Icon(
                            leadingIcon,
                            size: 22,
                            color: Colors.black,
                          ),
                        ),
                      )
                    : Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppTheme.softSurface,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppTheme.workspaceBorder),
                        ),
                        child: Icon(leadingIcon, size: 22, color: Colors.black),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                    ),
                    if (subtitleLine1 != null && subtitleLine1.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitleLine1,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondaryInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                    if (subtitleLine2 != null && subtitleLine2.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitleLine2,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 20, color: AppTheme.muted),
            ],
          ),
        ),
      ),
    );
  }

  // SETTINGS VIEW
  // ==========================================
  void _initSettingsFields(AuthUser? user) {
    if (_settingsInitialized || user == null) return;
    final parts = user.fullName.trim().split(' ');
    _firstNameController.text = parts.isNotEmpty ? parts.first : '';
    _lastNameController.text = parts.length > 1
        ? parts.sublist(1).join(' ')
        : '';
    _phoneController.text = user.phoneNumber ?? '';
    _settingsInitialized = true;
  }

  Widget _buildSettingsFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppTheme.secondaryInk,
        ),
      ),
    );
  }

  Widget _buildSettingsTextField(
    TextEditingController controller,
    String hint, {
    TextInputType? keyboardType,
    bool wide = false,
    FocusNode? focusNode,
  }) {
    return TextFormField(
      focusNode: focusNode,
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
        color: AppTheme.ink,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppTheme.muted, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        fillColor: AppTheme.softSurface,
        filled: true,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.inputRadius),
          borderSide: BorderSide(color: Color(wide ? 0xFFDAE3EF : 0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppTheme.inputRadius),
          borderSide: const BorderSide(color: AppTheme.ink, width: 1.5),
        ),
      ),
    );
  }

  Widget _settingsProfileTag(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(label, style: TextStyle(fontSize: 12, color: color)),
        ),
      ],
    );
  }

  Widget _buildSettingsView({
    required double horizontalPadding,
    required TenantProvider tenant,
  }) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final corner = wide ? 12.0 : 4.0;
    final panelBorder = Color(wide ? 0xFFDAE3EF : 0xFFE5E7EB);
    final auth = context.watch<AuthProvider>();
    final inventory = context.watch<InventoryProvider>();
    final user = auth.user;
    final activeTenant = tenant.activeTenant;
    final isAdmin = tenant.isTenantAdmin;

    final orgName = activeTenant != null && activeTenant.companyName.isNotEmpty
        ? activeTenant.companyName
        : 'Organization';
    final deptName =
        tenant.selectedDepartmentName ??
        (isAdmin ? 'Administrator' : 'Assigned Department');

    _initSettingsFields(user);

    final userName = user != null && user.fullName.isNotEmpty
        ? user.fullName
        : 'Authenticated User';
    final userInitial = userName.isNotEmpty ? userName[0].toUpperCase() : 'U';
    final userAvatarUrl = ApiConstants.resolveImageUrl(user?.avatarUrl);
    final tenantDisplayName =
        activeTenant != null && activeTenant.companyName.isNotEmpty
        ? activeTenant.companyName.toLowerCase()
        : 'organization';

    final profileIdentity = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Avatar with camera badge
        InkWell(
          onTap: () => _pickAndUploadAvatar(context),
          borderRadius: BorderRadius.circular(38),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                radius: wide ? 39 : 36,
                backgroundColor: AppTheme.ink,
                backgroundImage: userAvatarUrl != null
                    ? NetworkImage(userAvatarUrl)
                    : null,
                child: userAvatarUrl == null
                    ? Text(
                        userInitial,
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      )
                    : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.black,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: const Icon(
                    Icons.camera_alt,
                    size: 11,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(width: wide ? 20 : 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                userName,
                style: TextStyle(
                  fontSize: wide ? 21 : 18,
                  fontWeight: FontWeight.w800,
                  color: Colors.black,
                ),
              ),
              if (user?.userName != null && user!.userName.isNotEmpty) ...[
                const SizedBox(height: 1),
                Text(
                  '@${user.userName}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.secondaryInk,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              if (wide)
                Wrap(
                  spacing: 14,
                  runSpacing: 5,
                  children: [
                    _settingsProfileTag(
                      Icons.business_center_outlined,
                      orgName,
                      AppTheme.ink,
                    ),
                    _settingsProfileTag(
                      Icons.people_outline,
                      deptName,
                      const Color(0xFF006440),
                    ),
                  ],
                )
              else ...[
                // Current Organization
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.business_rounded,
                      size: 14,
                      color: AppTheme.secondaryInk,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        orgName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                // Current Department
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.badge_outlined,
                      size: 14,
                      color: AppTheme.successGreen,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        deptName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.successGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (!wide) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.softSurface,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isAdmin ? 'ORGANIZATION ADMIN' : 'OPERATIONS SPECIALIST',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final profileActions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.softSurface,
            foregroundColor: Colors.black,
            elevation: 0,
            side: wide ? BorderSide(color: panelBorder) : null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(wide ? 8 : 4),
            ),
          ),
          onPressed: () => _pickAndUploadAvatar(context),
          icon: const Icon(Icons.file_upload_outlined, size: 16),
          label: const Text(
            'Upload photo',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.softSurface,
            foregroundColor: AppTheme.secondaryInk,
            elevation: 0,
            side: wide ? BorderSide(color: panelBorder) : null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(wide ? 8 : 4),
            ),
          ),
          onPressed: () async {
            final ok = await auth.removeProfilePicture();
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    ok
                        ? 'Profile picture removed and deleted from S3.'
                        : 'Failed to remove profile picture.',
                  ),
                  backgroundColor: ok ? AppTheme.ink : Colors.red,
                ),
              );
            }
          },
          child: const Text(
            'Remove',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ],
    );
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Settings',
          style: TextStyle(
            fontSize: wide ? 34 : 26,
            fontWeight: FontWeight.w900,
            color: AppTheme.ink,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Manage profile, credentials, and app preferences',
          style: TextStyle(
            fontSize: wide ? 15 : 13,
            color: AppTheme.secondaryInk,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    Widget nameField(
      String label,
      TextEditingController controller, {
      FocusNode? focus,
    }) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSettingsFieldLabel(label),
        _buildSettingsTextField(
          controller,
          wide ? '' : label,
          wide: wide,
          focusNode: focus,
        ),
      ],
    );
    final firstName = nameField(
      'First Name',
      _firstNameController,
      focus: _firstNameFocus,
    );
    final lastName = nameField('Last Name', _lastNameController);
    final personal = <Widget>[
      Container(
        padding: EdgeInsets.all(wide ? 24 : 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: panelBorder),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (wide && constraints.maxWidth >= 540) {
              return Row(
                children: [
                  Expanded(child: profileIdentity),
                  const SizedBox(width: 16),
                  profileActions,
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                profileIdentity,
                const SizedBox(height: 16),
                profileActions,
              ],
            );
          },
        ),
      ),
      SizedBox(height: wide ? 32 : 24),
      // PERSONAL DETAILS Section
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'PERSONAL DETAILS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppTheme.secondaryInk,
            ),
          ),
          if (!wide)
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(50, 24),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => _firstNameFocus.requestFocus(),
              child: const Text(
                'Editable',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),

      // Personal Details Card
      Container(
        padding: EdgeInsets.all(wide ? 24 : 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: firstName),
                  const SizedBox(width: 16),
                  Expanded(child: lastName),
                ],
              )
            else ...[
              firstName,
              const SizedBox(height: 14),
              lastName,
            ],
            SizedBox(height: wide ? 20 : 14),

            _buildSettingsFieldLabel('Mobile Number'),
            _buildSettingsTextField(
              _phoneController,
              wide ? '' : '+1 000 000 0000',
              keyboardType: TextInputType.phone,
              wide: wide,
            ),
            SizedBox(height: wide ? 18 : 14),

            _buildSettingsFieldLabel('Regional Format & Timezone'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(
                  color: wide ? panelBorder : AppTheme.strongBorder,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedTimezone,
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: AppTheme.secondaryInk,
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.ink,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'English (US) — UTC-5 EST',
                      child: Text(
                        'English (US) — UTC-5 EST',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'English (UK) — UTC+0 GMT',
                      child: Text(
                        'English (UK) — UTC+0 GMT',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'English (IN) — UTC+5:30 IST',
                      child: Text(
                        'English (IN) — UTC+5:30 IST',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'English (AU) — UTC+10 AEST',
                      child: Text(
                        'English (AU) — UTC+10 AEST',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _selectedTimezone = val;
                      });
                    }
                  },
                ),
              ),
            ),
            SizedBox(height: wide ? 26 : 20),

            // Save Changes Button
            SizedBox(
              width: wide ? 150 : double.infinity,
              height: wide ? 44 : 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.ink,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(wide ? 8 : 4),
                  ),
                ),
                onPressed: _isSavingSettings
                    ? null
                    : () async {
                        final firstName = _firstNameController.text.trim();
                        final lastName = _lastNameController.text.trim();
                        final fullName = [
                          firstName,
                          lastName,
                        ].where((p) => p.isNotEmpty).join(' ');
                        final phone = _phoneController.text.trim();

                        if (fullName.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Please enter your name'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }

                        setState(() => _isSavingSettings = true);
                        final authProvider = context.read<AuthProvider>();
                        final ok = await authProvider.updateProfile(
                          fullName: fullName,
                          phoneNumber: phone,
                        );
                        if (mounted) {
                          setState(() => _isSavingSettings = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Personal details saved successfully!'
                                    : (authProvider.errorMessage ??
                                          'Update failed'),
                              ),
                              backgroundColor: ok
                                  ? AppTheme.ink
                                  : Colors.red.shade700,
                            ),
                          );
                        }
                      },
                child: _isSavingSettings
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text(
                        'Save Changes',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    ];
    final logout = SizedBox(
      width: wide ? null : double.infinity,
      height: wide ? 46 : 48,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: Color(wide ? 0xFFFFEBEB : 0xFFFFE4E6),
          side: wide ? const BorderSide(color: Color(0xFFFFD2D2)) : null,
          foregroundColor: const Color(0xFFBE123C),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(wide ? 12 : 4),
          ),
        ),
        onPressed: () async {
          tenant.clear();
          inventory.clear();
          context.read<DepartmentProvider>().clear();
          await auth.signOut();
          if (mounted) {
            Navigator.pushNamedAndRemoveUntil(
              context,
              '/signin',
              (route) => false,
            );
          }
        },
        icon: const Icon(Icons.logout_rounded, size: 18),
        label: const Text(
          'Log Out All Sessions',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
    );
    final updateButton = SizedBox(
      width: wide ? null : double.infinity,
      height: 44,
      child: ElevatedButton.icon(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.ink,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(wide ? 8 : 4),
          ),
        ),
        onPressed: () => AppUpdateHelper.openStore(context: context),
        icon: const Icon(Icons.open_in_new, size: 16),
        label: const Text(
          'Check for Updates in Store',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
      ),
    );

    Widget credential(String value, String label, String help) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: AppTheme.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AppTheme.secondaryInk),
        ),
        const SizedBox(height: 4),
        Text(help, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      ],
    );

    final wideCorporate = <Widget>[
      const Text(
        'CORPORATE CREDENTIALS',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: .85,
          color: AppTheme.secondaryInk,
        ),
      ),
      const SizedBox(height: 28),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            credential(
              user?.emailAddress ?? '',
              'Work Email',
              'Contact IT administrator to update corporate address',
            ),
            const SizedBox(height: 20),
            credential(
              isAdmin
                  ? 'Senior Operations Director / Org Admin'
                  : 'Operations Specialist / Staff',
              'Designation & Role',
              'Designations are strictly tied to enterprise access control (RBAC)',
            ),
          ],
        ),
      ),
      const SizedBox(height: 54),
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'CPMS Mobile',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppTheme.ink,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Installed Version: v${AppUpdateHelper.appVersion} (Build ${AppUpdateHelper.buildNumber})',
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.secondaryInk,
              ),
            ),
            const SizedBox(height: 16),
            updateButton,
          ],
        ),
      ),
      const SizedBox(height: 36),
      const Center(
        child: Text(
          'Developed by Bigburry Hypersystems',
          style: TextStyle(fontSize: 11, color: AppTheme.muted),
        ),
      ),
    ];

    final corporate = <Widget>[
      // CORPORATE CREDENTIALS Section
      Row(
        children: const [
          Icon(Icons.lock_outline, size: 14, color: AppTheme.secondaryInk),
          SizedBox(width: 6),
          Text(
            'CORPORATE CREDENTIALS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppTheme.secondaryInk,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),

      // Corporate Credentials Card
      Container(
        padding: EdgeInsets.all(wide ? 20 : 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Shield Info Box
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(color: AppTheme.workspaceBorder),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: AppTheme.secondaryInk,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Managed by your organization administrator. These security values cannot be modified directly.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppTheme.secondaryInk,
                        fontWeight: FontWeight.w500,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Work Email
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 4,
              children: const [
                Text(
                  'Work Email',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.secondaryInk,
                  ),
                ),
                Text(
                  'Enterprise SSO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.secondaryInk,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(color: AppTheme.workspaceBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      user?.emailAddress ?? '',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.lock_outline,
                    size: 18,
                    color: AppTheme.muted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Contact IT administrator to update corporate address',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),

            // Designation & Role
            const Text(
              'Designation & Role',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.secondaryInk,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(color: AppTheme.workspaceBorder),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      isAdmin
                          ? 'Senior Operations Director / Org Admin'
                          : 'Operations Specialist / Staff',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.ink,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.badge_outlined,
                    size: 18,
                    color: AppTheme.muted,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Designations are strictly tied to enterprise access control (RBAC)',
              style: TextStyle(
                fontSize: 11,
                color: AppTheme.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
      SizedBox(height: wide ? 32 : 24),

      // APP & UPDATES Section
      Row(
        children: const [
          Icon(
            Icons.system_update_alt_outlined,
            size: 14,
            color: AppTheme.secondaryInk,
          ),
          SizedBox(width: 6),
          Text(
            'APP & UPDATES',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppTheme.secondaryInk,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),

      // App Updates Card
      Container(
        padding: EdgeInsets.all(wide ? 20 : 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(corner),
          border: Border.all(color: panelBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppTheme.softSurface,
                    borderRadius: BorderRadius.circular(wide ? 8 : 4),
                  ),
                  child: const Icon(
                    Icons.smartphone_outlined,
                    size: 20,
                    color: Colors.black,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'CPMS Mobile',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.ink,
                        ),
                      ),
                      Text(
                        'Installed Version: v${AppUpdateHelper.appVersion} (Build ${AppUpdateHelper.buildNumber})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondaryInk,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'Stay up to date with the latest features, security patches, and performance improvements.',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.secondaryInk,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            updateButton,
          ],
        ),
      ),
      SizedBox(height: wide ? 32 : 24),

      logout,
      SizedBox(height: wide ? 32 : 24),

      // Footer info
      Center(
        child: Column(
          children: [
            Text(
              '${tenantDisplayName.toUpperCase()} MOBILE V${AppUpdateHelper.appVersion} (BUILD ${AppUpdateHelper.buildNumber})',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppTheme.muted,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'End-to-End Encrypted Transit Terminal',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppTheme.muted,
              ),
            ),
          ],
        ),
      ),
      const AppFooter(topPadding: 16, bottomPadding: 24),
    ];

    final page = RefreshIndicator(
      color: Colors.black,
      onRefresh: _loadInitialData,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 1600 : 1100),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: wide
                  ? (MediaQuery.sizeOf(context).width >= 1024 ? 40 : 26)
                  : horizontalPadding,
              vertical: wide ? 32 : 24,
            ),
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(child: heading),
                    const SizedBox(width: 20),
                    logout,
                  ],
                )
              else
                heading,
              SizedBox(height: wide ? 32 : 20),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 59,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: personal,
                      ),
                    ),
                    SizedBox(
                      width: MediaQuery.sizeOf(context).width >= 1024 ? 32 : 22,
                    ),
                    Expanded(
                      flex: 41,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: wideCorporate,
                      ),
                    ),
                  ],
                )
              else ...[
                ...personal,
                const SizedBox(height: 24),
                ...corporate,
              ],
            ],
          ),
        ),
      ),
    );
    return wide ? ColoredBox(color: Colors.white, child: page) : page;
  }

  // ==========================================
  // TOP BANNER AD (EMBEDDED BROWSER VIEW)
  // ==========================================
  Widget _buildBannerAd({required bool isWide}) {
    return SignageEmbedBanner(isWide: isWide);
  }

  Widget _buildAppModuleItem(_DashboardModuleItem mod, {required bool isWide}) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: mod.onTap,
        borderRadius: BorderRadius.circular(isWide ? 18 : 12),
        splashColor: mod.iconColor.withValues(alpha: 0.12),
        highlightColor: mod.iconColor.withValues(alpha: 0.05),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 4 : 1,
            vertical: isWide ? 6 : 2,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Large Icon Container with Badge
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Container(
                    width: isWide ? 76 : 54,
                    height: isWide ? 76 : 54,
                    decoration: BoxDecoration(
                      color: mod.bgColor,
                      borderRadius: BorderRadius.circular(isWide ? 18 : 13),
                      border: Border.all(
                        color: mod.borderColor,
                        width: isWide ? 1.8 : 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      mod.icon,
                      size: isWide ? 34 : 25,
                      color: mod.iconColor,
                    ),
                  ),
                ],
              ),
              SizedBox(height: isWide ? 12 : 6),

              // Module Title (Bold, readable)
              Text(
                mod.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: isWide ? 13.5 : 11.0,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                  letterSpacing: -0.2,
                  height: 1.25,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // EMERGENCY CONTACTS SECTION
  // ==========================================
  Widget _buildEmergencyContactsSection({required bool isWide}) {
    final tenant = context.watch<TenantProvider>();
    final emergencyProvider = context.watch<EmergencyContactsProvider>();
    final isAdministrator = tenant.isUserInAdministratorDepartment;
    final contacts = emergencyProvider.contacts;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Emergency Contacts Section Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Emergency Contacts',
                    style: TextStyle(
                      fontSize: isWide ? 22 : 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Direct hotlines and on-site emergency personnel',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isWide ? 13.5 : 12,
                      color: AppTheme.secondaryInk,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () => ManageEmergencyContactsModal.show(context),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isWide ? 14 : 10,
                  vertical: isWide ? 8 : 6,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCF5E7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppTheme.workspaceBorder,
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: isWide ? 16 : 14,
                      color: AppTheme.successGreen,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Update',
                      style: TextStyle(
                        fontSize: isWide ? 13 : 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.successGreen,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: isWide ? 16 : 12),

        // Contact Cards List
        if (emergencyProvider.isLoading && contacts.isEmpty)
          const SkeletonRows()
        else if (contacts.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.softSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: AppTheme.secondaryInk,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isAdministrator
                        ? 'No emergency contacts added yet. Tap "Update" above to configure hotlines.'
                        : 'No emergency contacts configured for this organization.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: contacts.length,
            separatorBuilder: (context, index) => const Divider(
              height: 28,
              thickness: 1,
              color: AppTheme.softSurface,
            ),
            itemBuilder: (context, index) =>
                _buildEmergencyContactCardFromModel(
                  contacts[index],
                  isWide: isWide,
                ),
          ),
      ],
    );
  }

  Widget _buildEmergencyContactCardFromModel(
    EmergencyContactModel item, {
    required bool isWide,
  }) {
    IconData icon;
    Color iconColor;
    Color bgColor;

    switch (item.iconType.toLowerCase()) {
      case 'safety':
        icon = Icons.verified_user_outlined;
        iconColor = AppTheme.successGreen;
        bgColor = AppTheme.softSurface;
        break;
      case 'medical':
        icon = Icons.medical_services_outlined;
        iconColor = AppTheme.ink;
        bgColor = AppTheme.softSurface;
        break;
      case 'general':
      case 'phone':
        icon = Icons.support_agent_rounded;
        iconColor = AppTheme.ink;
        bgColor = AppTheme.softSurface;
        break;
      case 'security':
      case 'warning':
      default:
        icon = Icons.warning_amber_rounded;
        iconColor = const Color(0xFFEF4444);
        bgColor = const Color(0xFFFEF2F2);
        break;
    }

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 4 : 2,
        vertical: isWide ? 4 : 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left Icon Container
          Container(
            width: isWide ? 48 : 42,
            height: isWide ? 48 : 42,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(isWide ? 14 : 11),
            ),
            child: Icon(icon, color: iconColor, size: isWide ? 24 : 20),
          ),
          SizedBox(width: isWide ? 16 : 12),

          // Contact Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontSize: isWide ? 15.0 : 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.ink,
                  ),
                ),
                if (item.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: TextStyle(
                      fontSize: isWide ? 13 : 11.5,
                      color: AppTheme.secondaryInk,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
                const SizedBox(height: 3),
                InkWell(
                  onTap: () => _makePhoneCall(item.phoneNumber),
                  child: Text(
                    item.phoneNumber,
                    style: TextStyle(
                      fontSize: isWide ? 13.5 : 12.0,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Right Circular Call Button (Dark Forest Green)
          InkWell(
            onTap: () => _makePhoneCall(item.phoneNumber),
            borderRadius: BorderRadius.circular(24),
            child: Container(
              width: isWide ? 44 : 38,
              height: isWide ? 44 : 38,
              decoration: const BoxDecoration(
                color: AppTheme.ink,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.phone_rounded,
                color: Colors.white,
                size: isWide ? 20 : 17,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    final cleaned = phoneNumber.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$cleaned');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not launch dialer for $phoneNumber: $e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    }
  }
}

class _DashboardModuleItem {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final Color borderColor;
  final bool isPermitted;
  final VoidCallback onTap;

  _DashboardModuleItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.borderColor,
    required this.isPermitted,
    required this.onTap,
  });
}
