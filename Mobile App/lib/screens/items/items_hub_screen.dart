import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

import 'package:provider/provider.dart';

import '../../core/constants/permissions.dart';
import '../../providers/tenant_provider.dart';
import 'items_list_screen.dart';
import 'create_item_screen.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/app_footer.dart';

class ItemsHubScreen extends StatelessWidget {
  const ItemsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final isAdmin = tenant.isTenantAdmin;

    final canRead = isAdmin || tenant.hasPermission(AppPermissions.itemRead);
    final canCreate =
        isAdmin || tenant.hasPermission(AppPermissions.itemCreate);

    return Scaffold(
      backgroundColor: AppTheme.adminCanvas,
      appBar: AppBar(
        backgroundColor: kIsWeb
            ? const Color(0xFF4A154B)
            : AppTheme.adminCanvas,
        foregroundColor: kIsWeb ? Colors.white : AppTheme.adminInk,
        title: const Text('Items & Raw Materials Hub'),
        actions: const [
          if (!kIsWeb) UserProfileAvatar(),
          if (!kIsWeb) SizedBox(width: 4),
          CpmsWebNavActions(),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.softSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.workspaceBorder),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.inventory_2_outlined,
                      color: AppTheme.ink,
                      size: 28,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Items & Materials Operations',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppTheme.ink,
                            ),
                          ),
                          Text(
                            'Choose an operation page based on your allocated permissions.',
                            style: TextStyle(fontSize: 12, color: AppTheme.ink),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (canCreate)
                _buildPermissionPageCard(
                  context: context,
                  title: 'Register New Item',
                  description: 'Create raw materials, finished goods, and packaging item masters.',
                  permissionId: AppPermissions.itemCreate,
                  icon: Icons.add_box_outlined,
                  color: AppTheme.ink,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const CreateItemScreen(),
                      ),
                    );
                  },
                ),

              if (canRead)
                _buildPermissionPageCard(
                  context: context,
                  title: 'Browse Items & Stock Racks',
                  description: 'Search items, view live on-hand quantities, and monitor reorder levels.',
                  permissionId: AppPermissions.itemRead,
                  icon: Icons.format_list_bulleted,
                  color: AppTheme.ink,
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ItemsListScreen(),
                      ),
                    );
                  },
                ),

              if (!canCreate && !canRead)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      'No accessible operations in this module. Contact your Tenant Admin.',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  ),
                ),
              const AppFooter(topPadding: 16, bottomPadding: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionPageCard({
    required BuildContext context,
    required String title,
    required String description,
    required String permissionId,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.workspaceBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.secondaryInk,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Requires: $permissionId',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppTheme.secondaryInk,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_ios,
                size: 14,
                color: AppTheme.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
