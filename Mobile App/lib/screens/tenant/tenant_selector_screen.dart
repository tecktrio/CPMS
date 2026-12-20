import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../providers/department_provider.dart';
import '../../providers/inventory_provider.dart';
import '../dashboard/dashboard_screen.dart';
import '../../widgets/app_footer.dart';

class TenantSelectorScreen extends StatefulWidget {
  const TenantSelectorScreen({super.key, this.inAuthGate = false});

  final bool inAuthGate;

  @override
  State<TenantSelectorScreen> createState() => _TenantSelectorScreenState();
}

class _TenantSelectorScreenState extends State<TenantSelectorScreen> {
  bool _isRefreshing = false;
  bool _isSelecting = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final tenantProvider = context.read<TenantProvider>();
      if (!auth.isInitializing && !tenantProvider.isTenantSelected && auth.availableTenants.length == 1) {
        _selectTenant(tenantProvider, auth.availableTenants.first);
      }
    });
  }

  Future<void> _selectTenant(TenantProvider provider, TenantOption tenant) async {
    if (_isSelecting) return;
    setState(() => _isSelecting = true);
    await provider.selectTenant(tenant, waitForPermissions: false);
    if (!mounted || widget.inAuthGate) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const DashboardScreen()),
    );
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);

    final authProvider = context.read<AuthProvider>();
    final tenantProvider = context.read<TenantProvider>();

    final tenants = await authProvider.refreshAvailableTenants();

    if (!mounted) return;
    setState(() => _isRefreshing = false);

    if (tenants.isNotEmpty) {
      await _selectTenant(tenantProvider, tenants.first);
    } else {
      final username = authProvider.user?.userName ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            username.isNotEmpty
                ? 'No organization assigned yet. Please contact your tenant admin to add @$username.'
                : 'No organization assigned yet. Please contact your tenant admin to add your username.',
          ),
          backgroundColor: AppTheme.ink,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    final tenantProvider = context.watch<TenantProvider>();
    final user = authProvider.user;
    final availableTenants = authProvider.availableTenants;

    return Scaffold(
      backgroundColor: AppTheme.softSurface,
      appBar: AppBar(
        title: const Text(
          'CPMS Workspace',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        elevation: 0,
        backgroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: _isRefreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                  )
                : const Icon(Icons.refresh_rounded, color: Colors.black),
            onPressed: _isRefreshing ? null : _handleRefresh,
          ),
          IconButton(
            tooltip: 'Sign Out',
            icon: const Icon(Icons.logout, color: Color(0xFFDC2626)),
            onPressed: () async {
              tenantProvider.clear();
              context.read<DepartmentProvider>().clear();
              context.read<InventoryProvider>().clear();
              await authProvider.signOut();
              if (!context.mounted) return;
              Navigator.pushNamedAndRemoveUntil(context, '/signin', (route) => false);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: RefreshIndicator(
          color: AppTheme.ink,
          onRefresh: _handleRefresh,
          child: Center(
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(28),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppTheme.workspaceBorder),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: authProvider.isInitializing && authProvider.apiClient.authToken != null && availableTenants.isEmpty
                            ? const SkeletonRows()
                            : (availableTenants.isNotEmpty
                                ? _buildTenantList(availableTenants, tenantProvider)
                                : _buildNoOrganizationView(user)),
                      ),
                      const AppFooter(topPadding: 16, bottomPadding: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoOrganizationView(dynamic user) {
    final userName = user != null && user.userName.isNotEmpty
        ? user.userName
        : (user?.fullName ?? '');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Circular Icon
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: AppTheme.softSurface,
            shape: BoxShape.circle,
            border: Border.all(color: AppTheme.workspaceBorder, width: 2),
          ),
          child: const Icon(
            Icons.domain_verification_rounded,
            size: 38,
            color: AppTheme.successGreen,
          ),
        ),
        const SizedBox(height: 20),

        // User Username Pill with tap to copy
        if (userName.isNotEmpty)
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: userName));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Username @$userName copied to clipboard'),
                  duration: const Duration(seconds: 2),
                  backgroundColor: AppTheme.ink,
                ),
              );
            },
            borderRadius: BorderRadius.circular(20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppTheme.workspaceBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.alternate_email, size: 14, color: AppTheme.secondaryInk),
                  const SizedBox(width: 4),
                  Text(
                    userName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.copy_rounded, size: 13, color: AppTheme.muted),
                ],
              ),
            ),
          ),

        // Title
        const Text(
          'No Organization Assigned',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w900,
            color: AppTheme.ink,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 10),

        // Description instructing user to contact tenant admin
        Text(
          userName.isNotEmpty
              ? 'Contact your tenant admin to add your username (@$userName) to your organization\'s workspace.'
              : 'Contact your tenant admin to add your username to your organization\'s workspace.',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppTheme.secondaryInk,
            fontSize: 14,
            height: 1.45,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 20),

        // Info notice
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.softSurface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.workspaceBorder),
          ),
          child: const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 18, color: AppTheme.ink),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Once your administrator adds your account in the system, tap the refresh button below to enter your workspace.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.secondaryInk,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Refresh Button
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.ink,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const StadiumBorder(),
            ),
            onPressed: _isRefreshing ? null : _handleRefresh,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 20),
            label: Text(
              _isRefreshing ? 'Checking Status...' : 'Refresh Status',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Sign Out link
        Center(
          child: TextButton.icon(
            onPressed: () async {
              final authProvider = context.read<AuthProvider>();
              final tenantProvider = context.read<TenantProvider>();
              tenantProvider.clear();
              context.read<DepartmentProvider>().clear();
              context.read<InventoryProvider>().clear();
              await authProvider.signOut();
              if (!mounted) return;
              Navigator.pushNamedAndRemoveUntil(context, '/signin', (route) => false);
            },
            icon: const Icon(Icons.logout, size: 16, color: AppTheme.secondaryInk),
            label: const Text(
              'Sign Out / Switch Account',
              style: TextStyle(
                color: AppTheme.secondaryInk,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTenantList(List<TenantOption> tenants, TenantProvider tenantProvider) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Organization',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: AppTheme.ink,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Choose a workspace to continue',
          style: TextStyle(fontSize: 13, color: AppTheme.secondaryInk),
        ),
        const SizedBox(height: 20),
        ...tenants.map((t) {
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              border: Border.all(color: AppTheme.workspaceBorder),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Material(color: Colors.transparent, child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.softSurface,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.business_rounded, color: AppTheme.successGreen, size: 22),
              ),
              title: Text(
                t.companyName,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              subtitle: t.isAdmin
                  ? const Text('Administrator', style: TextStyle(fontSize: 11, color: AppTheme.ink, fontWeight: FontWeight.w600))
                  : null,
              trailing: _isSelecting && tenantProvider.activeTenant?.tenantId == t.tenantId
                  ? const CpmsSkeleton(width: 32)
                  : const Icon(Icons.chevron_right, color: AppTheme.muted),
              onTap: _isSelecting ? null : () => _selectTenant(tenantProvider, t),
            )),
          );
        }),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.ink,
              side: const BorderSide(color: AppTheme.strongBorder),
              shape: const StadiumBorder(),
            ),
            onPressed: _isRefreshing ? null : _handleRefresh,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('Refresh Organizations', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}
