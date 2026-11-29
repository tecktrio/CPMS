import 'dart:async';

import '../../widgets/cpms_page_route.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/auth_provider.dart';
import '../../providers/department_provider.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/purchase_order_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../providers/emergency_contacts_provider.dart';
import 'department_workspace.dart';
import 'manage_emergency_contacts_modal.dart';
import 'signage_embed_banner.dart';
import '../departments/departments_list_screen.dart';
import '../items/item_detail_screen.dart';
import '../items/items_list_screen.dart';
import '../purchase_orders/purchase_orders_list_screen.dart';
import '../production/production_hub_screen.dart';
import '../store_rooms/store_rooms_list_screen.dart';
import '../store_rooms/store_room_detail_screen.dart';
import '../../utils/app_update_helper.dart';
import '../../widgets/cpms_bottom_nav_bar.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/app_footer.dart';

class DashboardScreen extends StatefulWidget {
  final int initialNavIndex;
  const DashboardScreen({super.key, this.initialNavIndex = 2});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with WidgetsBindingObserver {
  Timer? _dataRefreshTimer;
  bool _refreshingData = false;
  late int _currentNavIndex;
  late final ValueNotifier<int> _currentNavIndexNotifier;
  final GlobalKey<NavigatorState> _shellNavigatorKey = GlobalKey<NavigatorState>();

  // Universal Search State
  final TextEditingController _searchController = TextEditingController();
  String _universalSearchQuery = '';
  String _selectedSearchModule = 'ALL'; // 'ALL', 'ITEMS', 'STORE_ROOMS'

  // Alerts View State
  String _selectedAlertFilter = 'ALL'; // 'ALL', 'CRITICAL', 'RESOLVED'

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
        if (!background && _showEmergencyContacts) contacts.loadContacts(),
      ]);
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
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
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
              backgroundColor: Color(0xFF0D9488),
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
                    final avatarUrl = ApiConstants.resolveImageUrl(currentUser?.avatarUrl);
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
                                backgroundColor: const Color(0xFF1E293B),
                                backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                                child: avatarUrl == null
                                    ? Text(
                                        currentUser != null && currentUser.fullName.isNotEmpty
                                            ? currentUser.fullName[0].toUpperCase()
                                            : 'U',
                                        style: const TextStyle(
                                            fontSize: 24,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white),
                                      )
                                    : null,
                              ),
                              Positioned(
                                bottom: -2,
                                right: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0F766E),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white, width: 2),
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
                              color: Color(0xFF0F766E),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          currentUser?.fullName ?? 'Authenticated User',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          currentUser?.emailAddress ?? '',
                          style: const TextStyle(
                              fontSize: 13, color: Color(0xFF64748B)),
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
                    final navigator = Navigator.of(context, rootNavigator: true);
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
    if (_currentNavIndex == index) {
      _shellNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    } else {
      _shellNavigatorKey.currentState?.popUntil((route) => route.isFirst);
      _currentNavIndexNotifier.value = index;
      setState(() => _currentNavIndex = index);
    }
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
    final resolvedDeptName = tenant.selectedDepartmentName ??
        (isAdmin ? 'Administrator' : 'Assigned Department');

    // Module permission gating
    final hasItemAccess = isAdmin || tenant.hasAnyPermissionInModule('item');
    final hasStoreRoomAccess = isAdmin || tenant.hasAnyPermissionInModule('storeroom');
    final hasDeptAccess = isAdmin || tenant.hasAnyPermissionInModule('department');
    final hasUserAccess = isAdmin || tenant.hasAnyPermissionInModule('user');
    final hasPoAccess = isAdmin || tenant.hasAnyPermissionInModule('po');
    final hasProductionAccess = isAdmin ||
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
        iconColor: const Color(0xFF16A34A),
        bgColor: const Color(0xFFF0FDF4),
        borderColor: const Color(0xFFDCFCE7),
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
        iconColor: const Color(0xFF2563EB),
        bgColor: const Color(0xFFEFF6FF),
        borderColor: const Color(0xFFDBEAFE),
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
        iconColor: const Color(0xFF7C3AED),
        bgColor: const Color(0xFFFAF5FF),
        borderColor: const Color(0xFFF3E8FF),
        isPermitted: hasPoAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const PurchaseOrdersListScreen()),
          );
        },
      ),
      _DashboardModuleItem(
        title: 'Production\nLines',
        subtitle: 'Supervisors & Line Completion',
        icon: Icons.output_rounded,
        iconColor: const Color(0xFFD97706),
        bgColor: const Color(0xFFFFFBEB),
        borderColor: const Color(0xFFFEF3C7),
        isPermitted: hasProductionAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const ProductionHubScreen()),
          );
        },
      ),
      _DashboardModuleItem(
        title: 'Users &\nDepts',
        subtitle: 'Staff, Structure & RBAC',
        icon: Icons.people_outline_rounded,
        iconColor: const Color(0xFF0D9488),
        bgColor: const Color(0xFFF0FDFA),
        borderColor: const Color(0xFFCCFBF1),
        isPermitted: hasDeptAccess || hasUserAccess,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const DepartmentsListScreen()),
          );
        },
      ),
    ];

    final allowedModules = modules.where((m) => m.isPermitted).toList();

    // Guard: Block displaying the dashboard until operational permissions & modules are fully loaded
    if ((!tenant.hasLoadedPermissions || tenant.isLoading) && !isAdmin && allowedModules.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 38,
                height: 38,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0F172A)),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Loading workspace modules...',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Setting up permissions for ${activeTenant?.companyName ?? "organization"}',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final tenantDisplayName = activeTenant != null && activeTenant.companyName.isNotEmpty
        ? activeTenant.companyName.toLowerCase()
        : 'organization';
    final horizontalPadding = isWide ? 28.0 : 16.0;

    return Scaffold(
      backgroundColor: Colors.white,
      body: PopScope(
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
          onGenerateRoute: (settings) {
            return MaterialPageRoute(
              settings: settings,
              builder: (navContext) => ValueListenableBuilder<int>(
                valueListenable: _currentNavIndexNotifier,
                builder: (context, activeNavIndex, _) {
                  final currentTenant = context.watch<TenantProvider>();
                  final profile = context.select<AuthProvider, AuthUser?>(
                    (auth) => auth.user,
                  );
                  final profileName = profile?.fullName.trim() ?? '';
                  final userInitial = profileName.isEmpty
                      ? 'U'
                      : profileName.characters.first.toUpperCase();
                  final userAvatarUrl = ApiConstants.resolveImageUrl(profile?.avatarUrl);
                  final workspace = DepartmentWorkspace.resolve(currentTenant);
                  return SafeArea(
                    child: Column(
                      children: [
                        if (activeNavIndex == 0 || activeNavIndex == 1)
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1100),
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: horizontalPadding,
                                  vertical: isWide ? 20 : 14,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            currentTenant.activeTenant?.companyName ??
                                                tenantDisplayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(context).textTheme.titleMedium,
                                          ),
                                          Text(
                                            workspace?.label ?? resolvedDeptName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              color: workspace?.color ?? const Color(0xFF64748B),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    InkWell(
                                      onTap: () => _showProfileModal(context),
                                      borderRadius: BorderRadius.circular(4),
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          CircleAvatar(
                                            radius: 20,
                                            backgroundColor: const Color(0xFFE2E8F0),
                                            backgroundImage: userAvatarUrl != null
                                                ? NetworkImage(userAvatarUrl)
                                                : null,
                                            child: userAvatarUrl == null
                                                ? Text(
                                                    userInitial,
                                                    style: const TextStyle(
                                                      color: Color(0xFF334155),
                                                      fontWeight: FontWeight.w800,
                                                      fontSize: 15,
                                                    ),
                                                  )
                                                : null,
                                          ),
                                          Positioned(
                                            bottom: 0,
                                            right: 0,
                                            child: Container(
                                              width: 9,
                                              height: 9,
                                              decoration: BoxDecoration(
                                                color: Colors.black,
                                                shape: BoxShape.circle,
                                                border: Border.all(color: Colors.white, width: 1.5),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // Tab Body: Search (Tab 0), Alerts (Tab 1), Modules (Tab 2), Settings (Tab 3)
                        Expanded(
                          child: activeNavIndex == 2 && workspace != null
                              ? DepartmentWorkspaceView(
                                  key: ValueKey((currentTenant.activeTenant?.tenantId, workspace)),
                                  workspace: workspace,
                                  onRefresh: _loadInitialData,
                                  userName: profileName,
                                  userAvatarUrl: userAvatarUrl,
                                  onProfileTap: () => _showProfileModal(context),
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
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
      bottomNavigationBar: ValueListenableBuilder<int>(
        valueListenable: _currentNavIndexNotifier,
        builder: (context, activeNavIndex, _) {
          return CpmsBottomNavBar(
            currentIndex: activeNavIndex,
            onNavTap: _handleNavTap,
          );
        },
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
    } else if (effectiveNavIndex == 1) {
      return _buildAlertsView(
        isWide: isWide,
        horizontalPadding: horizontalPadding,
        inventory: inventory,
      );
    } else if (effectiveNavIndex == 3) {
      return _buildSettingsView(
        horizontalPadding: horizontalPadding,
        tenant: tenant,
      );
    }

    // Default: Modules Operations Tab (Tab 2)
    return RefreshIndicator(
      color: const Color(0xFF047857),
      onRefresh: _loadInitialData,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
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
                  color: const Color(0xFF0F172A),
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'modules that your account have access in this tenant',
                style: TextStyle(
                  fontSize: isWide ? 13.5 : 12,
                  color: const Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
              SizedBox(height: isWide ? 28 : 16),

              // 2. Apps Launcher Row/Wrap (Responsive: 5 on wide/tablet, 3-4 on mobile)
              if ((tenant.isLoading || !tenant.hasLoadedPermissions) && allowedModules.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 12),
                        Text(
                          'Loading operational modules...',
                          style: TextStyle(
                            color: Color(0xFF64748B),
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else if (allowedModules.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    children: [
                      const Center(
                        child: Text(
                          'No operational modules permitted for your current department scope.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF64748B),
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
                        label: const Text('Refresh Permissions', style: TextStyle(fontSize: 12)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF0F172A),
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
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
                        ((width - ((count - 1) * spacing)) / count).floorToDouble();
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

    final showItems = _selectedSearchModule == 'ALL' || _selectedSearchModule == 'ITEMS';
    final showRooms = _selectedSearchModule == 'ALL' || _selectedSearchModule == 'STORE_ROOMS';

    final totalResults = (showItems ? matchingItems.length : 0) +
        (showRooms ? matchingRooms.length : 0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Column(
          children: [
            // Search Input Field
            Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPadding, vertical: 8),
              child: CpmsSearchBar(
                controller: _searchController,
                hintText: 'Search across all modules...',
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

            // Module Filter Pills (Horizontal Scroll)
            Container(
              height: 44,
              margin: const EdgeInsets.symmetric(vertical: 6),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                children: [
                  _buildSearchFilterPill(
                    id: 'ALL',
                    label: 'All Modules',
                    icon: Icons.grid_view_rounded,
                  ),
                  const SizedBox(width: 8),
                  _buildSearchFilterPill(
                    id: 'ITEMS',
                    label: 'Items & Products',
                    icon: Icons.view_in_ar_outlined,
                  ),
                  const SizedBox(width: 8),
                  _buildSearchFilterPill(
                    id: 'STORE_ROOMS',
                    label: 'Store Rooms',
                    icon: Icons.inbox_outlined,
                  ),
                ],
              ),
            ),

            const Divider(height: 12, color: Color(0xFFF1F5F9)),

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
                                  Icon(Icons.search_off,
                                      size: 48, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    query.isEmpty
                                        ? 'Type a keyword above to search across items, products, and store rooms.'
                                        : 'No matching results found for "$query".',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: Color(0xFF64748B), fontSize: 14),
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
                            horizontal: horizontalPadding, vertical: 10),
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
                            final divInfo = item.division != null && item.division!.isNotEmpty
                                ? ' • ${item.division!}'
                                : '';

                            return _buildSearchResultCard(
                              leadingIcon: Icons.view_in_ar_outlined,
                              imageUrl: item.imageUrl,
                              title: '${item.itemName} (${item.specification})',
                              subtitleLine1: item.itemType.replaceAll('_', ' '),
                              subtitleLine2: '${room.roomName}$divInfo',
                              badgeText: '${item.totalAvailableStock.toStringAsFixed(1)} ${item.measurementUnit}',
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ItemDetailScreen(item: item),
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
                              subtitleLine1: '$divCount Sections active • $uniqueItemCount ${uniqueItemCount == 1 ? "Item" : "Items"}',
                              subtitleLine2: room.temperature != null ? 'Temp: ${room.temperature}°C' : 'Standard Store Room',
                              badgeText: room.temperature != null ? '${room.temperature}°C' : 'Active',
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const StoreRoomsListScreen(),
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

  Widget _buildSearchFilterPill({
    required String id,
    required String label,
    required IconData icon,
  }) {
    final isSelected = _selectedSearchModule == id;
    return InkWell(
      onTap: () => setState(() => _selectedSearchModule = id),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.black : Colors.white,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSelected ? Colors.black : const Color(0xFFE5E7EB),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? Colors.white : Colors.black,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : Colors.black,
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
          color: Color(0xFF64748B),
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
            border: Border.all(color: const Color(0xFFE5E7EB)),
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
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Icon(leadingIcon, size: 22, color: Colors.black),
                        ),
                      )
                    : Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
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
                          color: Color(0xFF64748B),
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
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 20, color: Color(0xFF94A3B8)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAlertFilterPill({required String id, required String label}) {
    final isSelected = _selectedAlertFilter == id;
    return InkWell(
      onTap: () {
        setState(() {
          _selectedAlertFilter = id;
        });
      },
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.black : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isSelected ? Colors.white : const Color(0xFF475569),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // ALERTS VIEW
  // ==========================================
  Widget _buildAlertsView({
    required bool isWide,
    required double horizontalPadding,
    required InventoryProvider inventory,
  }) {
    final alertItems = inventory.items.where((i) => i.isBelowReorderThreshold).toList();
    final criticalCount = alertItems.length;

    List<ItemModel> displayedItems = [];
    if (_selectedAlertFilter == 'ALL' || _selectedAlertFilter == 'CRITICAL') {
      displayedItems = alertItems;
    }

    return RefreshIndicator(
      color: Colors.black,
      onRefresh: _loadInitialData,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(
              horizontal: horizontalPadding,
              vertical: isWide ? 28 : 24,
            ),
            children: [
            // Header Row: Alerts + [ • 2 Critical ]
            Row(
              children: [
                const Text(
                  'Alerts',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    letterSpacing: -0.6,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          color: Color(0xFFD97706),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '$criticalCount Critical',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'System notifications, threshold triggers, and operational events requiring attention.',
              style: TextStyle(
                fontSize: 13,
                color: Color(0xFF6B7280),
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),

            // Filter Pills Row
            Row(
              children: [
                _buildAlertFilterPill(
                  id: 'ALL',
                  label: 'All Alerts ($criticalCount)',
                ),
                const SizedBox(width: 8),
                _buildAlertFilterPill(
                  id: 'CRITICAL',
                  label: 'Critical ($criticalCount)',
                ),
                const SizedBox(width: 8),
                _buildAlertFilterPill(
                  id: 'RESOLVED',
                  label: 'Resolved (0)',
                ),
              ],
            ),
            const SizedBox(height: 18),

            // Alerts List
            if (_selectedAlertFilter == 'RESOLVED')
              Container(
                padding: const EdgeInsets.all(32),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.done_all_rounded, size: 40, color: Color(0xFF10B981)),
                    SizedBox(height: 10),
                    Text(
                      'No resolved alerts to display',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Past resolved events will appear here once archived.',
                      style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              )
            else if (displayedItems.isEmpty)
              Container(
                padding: const EdgeInsets.all(32),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: const Color(0xFFE5E7EB)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.check_circle_outline, size: 48, color: Color(0xFF10B981)),
                    SizedBox(height: 12),
                    Text(
                      'All stock levels are optimal!',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'No inventory items have dropped below their reorder threshold.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
                    ),
                  ],
                ),
              )
            else
              ...displayedItems.map((item) {
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFE5E7EB)),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.02),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(4),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ItemDetailScreen(item: item),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top Row: Amber Warning Icon + Details + Chevron
                          Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFFBEB),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFFFDE68A)),
                                ),
                                child: const Icon(
                                  Icons.warning_amber_rounded,
                                  color: Color(0xFFB45309),
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            item.itemName,
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: Colors.black,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF1F5F9),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: const Color(0xFFE2E8F0)),
                                          ),
                                          child: Text(
                                            item.specification,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF0F766E),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    RichText(
                                      text: TextSpan(
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF64748B),
                                        ),
                                        children: [
                                          TextSpan(
                                            text: item.specification.isNotEmpty
                                                ? item.specification
                                                : item.itemType.replaceAll('_', ' '),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: Colors.black,
                                            ),
                                          ),
                                          const TextSpan(text: '  •  Stock: '),
                                          TextSpan(
                                            text:
                                                item.totalAvailableStock.toStringAsFixed(0),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: Colors.black,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right,
                                size: 20,
                                color: Color(0xFF94A3B8),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          const SizedBox(height: 12),

                          // Bottom Row: Auto-flagged info + Shortfall alert
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                'Min: ${item.minimumStockCount.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Text(
                                'Shortfall: ${item.reorderShortfallQuantity.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFDC2626),
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          // Direct Link to Fixing Page (Store Room Details)
                          SizedBox(
                            width: double.infinity,
                            height: 38,
                            child: ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.black,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              onPressed: () {
                                StoreRoomModel? targetRoom;
                                final containing = inventory.storeRooms.where(
                                  (r) => r.items.any((it) => it.itemId == item.itemId),
                                );
                                if (containing.isNotEmpty) {
                                  targetRoom = containing.first;
                                } else if (item.storeRoomId != null &&
                                    item.storeRoomId!.isNotEmpty) {
                                  final match = inventory.storeRooms.where(
                                    (r) => r.storeRoomId == item.storeRoomId,
                                  );
                                  if (match.isNotEmpty) targetRoom = match.first;
                                } else if (inventory.storeRooms.isNotEmpty) {
                                  targetRoom = inventory.storeRooms.first;
                                }

                                if (targetRoom != null) {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => StoreRoomDetailScreen(
                                        room: targetRoom!,
                                      ),
                                    ),
                                  );
                                } else {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const StoreRoomsListScreen(),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.meeting_room_outlined, size: 14),
                              label: const Text(
                                'Fix Alert (Store Room)',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            const AppFooter(topPadding: 16, bottomPadding: 24),
          ],
        ),
      ),
    ),
    );
  }

  // ==========================================
  // SETTINGS VIEW
  // ==========================================
  void _initSettingsFields(AuthUser? user) {
    if (_settingsInitialized || user == null) return;
    final parts = user.fullName.trim().split(' ');
    _firstNameController.text = parts.isNotEmpty ? parts.first : '';
    _lastNameController.text = parts.length > 1 ? parts.sublist(1).join(' ') : '';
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
          color: Color(0xFF475569),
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
        color: Color(0xFF0F172A),
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        fillColor: Colors.white,
        filled: true,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(wide ? 8 : 4),
          borderSide: BorderSide(color: Color(wide ? 0xFFDAE3EF : 0xFFCBD5E1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(wide ? 8 : 4),
          borderSide: const BorderSide(color: Colors.black, width: 1.5),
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
                backgroundColor: const Color(0xFF1E293B),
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
                    color: Color(0xFF64748B),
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
                      const Color(0xFF334155),
                    ),
                    _settingsProfileTag(
                      Icons.people_outline,
                      deptName,
                      const Color(0xFF00885C),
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
                      color: Color(0xFF475569),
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
                          color: Color(0xFF1E293B),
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
                      color: Color(0xFF16A34A),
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
                          color: Color(0xFF16A34A),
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
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isAdmin ? 'ORGANIZATION ADMIN' : 'OPERATIONS SPECIALIST',
                    style: const TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: Color(0xFF475569),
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
            backgroundColor: const Color(0xFFF1F5F9),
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
            backgroundColor: const Color(0xFFF1F5F9),
            foregroundColor: const Color(0xFF475569),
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
                  backgroundColor: ok ? const Color(0xFF0F766E) : Colors.red,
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
            color: const Color(0xFF0F172A),
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Manage profile, credentials, and app preferences',
          style: TextStyle(
            fontSize: wide ? 15 : 13,
            color: const Color(0xFF637694),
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
              color: Color(0xFF64748B),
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
                  color: Color(0xFF2563EB),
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
                  color: wide ? panelBorder : const Color(0xFFCBD5E1),
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedTimezone,
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: Color(0xFF475569),
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF0F172A),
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
                  backgroundColor: Colors.black,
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
                                  ? const Color(0xFF0F766E)
                                  : Colors.red.shade700,
                            ),
                          );
                        }
                      },
                child: _isSavingSettings
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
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
          foregroundColor: Color(wide ? 0xFFFF3C3C : 0xFFBE123C),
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
          backgroundColor: Colors.black,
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
            color: Color(0xFF0F172A),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 4),
        Text(
          help,
          style: const TextStyle(fontSize: 12, color: Color(0xFF8598B5)),
        ),
      ],
    );

    final wideCorporate = <Widget>[
      const Text(
        'CORPORATE CREDENTIALS',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          letterSpacing: .85,
          color: Color(0xFF475569),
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
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Installed Version: v${AppUpdateHelper.appVersion} (Build ${AppUpdateHelper.buildNumber})',
              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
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
          style: TextStyle(fontSize: 11, color: Color(0xFF8598B5)),
        ),
      ),
    ];

    final corporate = <Widget>[
      // CORPORATE CREDENTIALS Section
      Row(
        children: const [
          Icon(Icons.lock_outline, size: 14, color: Color(0xFF64748B)),
          SizedBox(width: 6),
          Text(
            'CORPORATE CREDENTIALS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Color(0xFF64748B),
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
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.verified_user_outlined,
                    size: 18,
                    color: Color(0xFF64748B),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Managed by your organization administrator. These security values cannot be modified directly.',
                      style: TextStyle(
                        fontSize: 12,
                        color: Color(0xFF64748B),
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
                    color: Color(0xFF475569),
                  ),
                ),
                Text(
                  'Enterprise SSO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      user?.emailAddress ?? '',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.lock_outline,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Contact IT administrator to update corporate address',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF94A3B8),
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
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(wide ? 8 : 4),
                border: Border.all(color: const Color(0xFFE2E8F0)),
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
                        color: Color(0xFF334155),
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.badge_outlined,
                    size: 18,
                    color: Color(0xFF94A3B8),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Designations are strictly tied to enterprise access control (RBAC)',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF94A3B8),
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
            color: Color(0xFF64748B),
          ),
          SizedBox(width: 6),
          Text(
            'APP & UPDATES',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: Color(0xFF64748B),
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
                    color: const Color(0xFFF1F5F9),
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
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        'Installed Version: v${AppUpdateHelper.appVersion} (Build ${AppUpdateHelper.buildNumber})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF64748B),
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
                color: Color(0xFF64748B),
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
                color: Color(0xFF94A3B8),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              'End-to-End Encrypted Transit Terminal',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF94A3B8),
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
                  color: const Color(0xFF1E293B),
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
                      color: const Color(0xFF0F172A),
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
                      color: const Color(0xFF64748B),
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
                  color: const Color(0xFFE8FDF2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFBBF7D0),
                    width: 1.2,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: isWide ? 16 : 14,
                      color: const Color(0xFF16A34A),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Update',
                      style: TextStyle(
                        fontSize: isWide ? 13 : 11.5,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF16A34A),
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
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(color: Color(0xFF064E3B)),
            ),
          )
        else if (contacts.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: Color(0xFF64748B),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isAdministrator
                        ? 'No emergency contacts added yet. Tap "Update" above to configure hotlines.'
                        : 'No emergency contacts configured for this organization.',
                    style:
                        const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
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
              color: Color(0xFFF1F5F9),
            ),
            itemBuilder: (context, index) => _buildEmergencyContactCardFromModel(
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
        iconColor = const Color(0xFF16A34A);
        bgColor = const Color(0xFFF0FDF4);
        break;
      case 'medical':
        icon = Icons.medical_services_outlined;
        iconColor = const Color(0xFF2563EB);
        bgColor = const Color(0xFFEFF6FF);
        break;
      case 'general':
      case 'phone':
        icon = Icons.support_agent_rounded;
        iconColor = const Color(0xFF0F766E);
        bgColor = const Color(0xFFF0FDFA);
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
                    color: const Color(0xFF0F172A),
                  ),
                ),
                if (item.subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle,
                    style: TextStyle(
                      fontSize: isWide ? 13 : 11.5,
                      color: const Color(0xFF64748B),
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
                      color: const Color(0xFF0F172A),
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
                color: Color(0xFF14532D),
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
