import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/network/api_client.dart';
import 'core/sync/sync_manager.dart';
import 'core/theme/app_theme.dart';
import 'providers/auth_provider.dart';
import 'providers/department_provider.dart';
import 'providers/inventory_provider.dart';
import 'providers/purchase_order_provider.dart';
import 'providers/tenant_provider.dart';
import 'providers/production_provider.dart';
import 'providers/emergency_contacts_provider.dart';
import 'screens/auth/sign_in_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/dashboard/signage_embed_banner.dart';
import 'screens/splash/splash_screen.dart';
import 'screens/tenant/tenant_selector_screen.dart';
import 'utils/app_update_helper.dart';
import 'widgets/sync_status_indicator.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SignageEmbedBanner.preload();

  final apiClient = ApiClient();
  final prefs = await SharedPreferences.getInstance();
  final savedToken = prefs.getString('cpms_auth_token') ?? prefs.getString('cims_auth_token');
  final savedTenantId = prefs.getString('cpms_active_tenant') ?? prefs.getString('cims_active_tenant');

  if (savedToken != null && savedToken.isNotEmpty) {
    apiClient.setAuthToken(savedToken);
  }
  if (savedTenantId != null && savedTenantId.isNotEmpty) {
    apiClient.setActiveTenantId(savedTenantId);
  }

  await SyncManager().restoreQueue();
  runApp(CpmsMobileApp(apiClient: apiClient));
}

class CpmsMobileApp extends StatelessWidget {
  final ApiClient? apiClient;

  const CpmsMobileApp({super.key, this.apiClient});

  @override
  Widget build(BuildContext context) {
    final client = apiClient ?? ApiClient();

    return MultiProvider(
      providers: [
        Provider<ApiClient>.value(value: client),
        ChangeNotifierProvider(
          create: (_) => AuthProvider(apiClient: client)..initSession(),
        ),
        ChangeNotifierProvider(
          create: (_) => TenantProvider(apiClient: client),
        ),
        ChangeNotifierProvider(
          create: (_) => InventoryProvider(apiClient: client),
        ),
        ChangeNotifierProvider(
          create: (_) => DepartmentProvider(apiClient: client),
        ),
        ChangeNotifierProvider(
          create: (_) => PurchaseOrderProvider(apiClient: client),
        ),
        ChangeNotifierProvider(
          create: (_) => ProductionProvider(apiClient: client),
        ),
        ChangeNotifierProvider(
          create: (_) => EmergencyContactsProvider(apiClient: client),
        ),
      ],
      child: MaterialApp(
        title: 'Cyan CPMS Product Management',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        builder: (context, child) => Stack(
          fit: StackFit.expand,
          children: [
            if (child != null) child,
            const Positioned(
              top: 0,
              left: 0,
              child: IgnorePointer(
                child: SafeArea(
                  right: false,
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.all(7),
                    child: SyncStatusIndicator(),
                  ),
                ),
              ),
            ),
          ],
        ),
        home: const AuthGate(),
        routes: {
          '/signin': (_) => const SignInScreen(),
          '/tenants': (_) => const TenantSelectorScreen(),
          '/dashboard': (_) => const DashboardScreen(),
        },
      ),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  bool _tenantRestorationAttempted = false;
  bool _splashTasksCompleted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _runSplashTasks();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppUpdateHelper.checkForImmediateUpdate();
    });
  }

  Future<void> _runSplashTasks() async {
    await Future.wait([
      Future<void>.delayed(const Duration(milliseconds: 1800)),
      SignageEmbedBanner.preload().catchError((_) {}),
    ]);
    if (mounted) {
      setState(() {
        _splashTasksCompleted = true;
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      AppUpdateHelper.checkForImmediateUpdate();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final tenant = context.watch<TenantProvider>();

    if (auth.isAuthenticated &&
        !_tenantRestorationAttempted &&
        auth.availableTenants.isNotEmpty &&
        !tenant.isTenantSelected) {
      _tenantRestorationAttempted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        tenant.restoreSavedTenant(auth.availableTenants);
      });
    }

    final isRestoringTenantPermissions = auth.isAuthenticated &&
        tenant.isTenantSelected &&
        (!tenant.hasLoadedPermissions || tenant.isLoading) &&
        !tenant.isTenantAdmin;

    if (!_splashTasksCompleted ||
        auth.isInitializing ||
        isRestoringTenantPermissions) {
      return const SplashScreen();
    }

    if (!auth.isAuthenticated) {
      return const SignInScreen();
    }

    if (tenant.isTenantSelected) {
      return const DashboardScreen();
    }

    return const TenantSelectorScreen();
  }
}
