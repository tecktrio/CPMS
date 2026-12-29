import 'sign_out_card.dart';
import 'cpms_page_route.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../core/constants/api_constants.dart';
import '../core/theme/app_theme.dart';
import '../providers/auth_provider.dart';
import '../providers/tenant_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/department_provider.dart';
import '../utils/app_update_helper.dart';

class UserProfileAvatar extends StatelessWidget {
  const UserProfileAvatar({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final tenant = context.watch<TenantProvider>();
    final user = auth.user;
    final activeTenant = tenant.activeTenant;

    String initials = 'BU';
    if (user != null && user.fullName.trim().isNotEmpty) {
      final parts = user.fullName.trim().split(RegExp(r'\s+'));
      if (parts.length >= 2) {
        initials = '${parts[0][0]}${parts[1][0]}'.toUpperCase();
      } else if (parts[0].length >= 2) {
        initials = parts[0].substring(0, 2).toUpperCase();
      } else {
        initials = parts[0][0].toUpperCase();
      }
    }

    final avatarUrl = ApiConstants.resolveImageUrl(user?.avatarUrl);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 6.0),
      child: Tooltip(
        message: user?.fullName ?? 'User Profile',
        child: InkWell(
          onTap: () =>
              _showProfileDialog(context, user, activeTenant, tenant, auth),
          borderRadius: AppTheme.componentCorners,
          child: CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFF111827),
            backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
            child: avatarUrl == null
                ? Text(
                    initials,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      letterSpacing: 0.5,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadPhoto(
    BuildContext context,
    AuthProvider auth,
  ) async {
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
              backgroundColor: Color(0xFF0A665E),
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
            content: Text('Error selecting image: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  void _showProfileDialog(
    BuildContext context,
    AuthUser? user,
    TenantOption? activeTenant,
    TenantProvider tenant,
    AuthProvider auth,
  ) {
    final isAdmin = tenant.isTenantAdmin;
    final deptCount = tenant.userDepartmentCount;
    final singleDeptName =
        tenant.selectedDepartmentName ?? 'Assigned Department';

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
                // User details
                Consumer<AuthProvider>(
                  builder: (context, currentAuth, _) {
                    final currentUser = currentAuth.user ?? user;
                    final modalAvatarUrl = ApiConstants.resolveImageUrl(
                      currentUser?.avatarUrl,
                    );
                    return Row(
                      children: [
                        InkWell(
                          onTap: () =>
                              _pickAndUploadPhoto(context, currentAuth),
                          borderRadius: BorderRadius.circular(32),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                radius: 30,
                                backgroundColor: AppTheme.ink.withValues(
                                  alpha: 0.15,
                                ),
                                backgroundImage: modalAvatarUrl != null
                                    ? NetworkImage(modalAvatarUrl)
                                    : null,
                                child: modalAvatarUrl == null
                                    ? Text(
                                        (currentUser != null &&
                                                currentUser.fullName.isNotEmpty)
                                            ? currentUser.fullName[0]
                                                  .toUpperCase()
                                            : 'U',
                                        style: const TextStyle(
                                          color: AppTheme.ink,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 24,
                                        ),
                                      )
                                    : null,
                              ),
                              Positioned(
                                bottom: -2,
                                right: -2,
                                child: Container(
                                  padding: const EdgeInsets.all(4),
                                  decoration: BoxDecoration(
                                    color: Color(0xFF394653),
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
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                currentUser?.fullName ?? 'Operator',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ink,
                                ),
                              ),
                              Text(
                                currentUser?.emailAddress ?? '',
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.secondaryInk,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.ink.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: AppTheme.componentCorners,
                                    ),
                                    child: Text(
                                      isAdmin
                                          ? '👑 Organization Admin'
                                          : (deptCount == 1
                                                ? '🏛️ $singleDeptName'
                                                : '🏛️ $deptCount Departments'),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.ink,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: () => _pickAndUploadPhoto(
                                      context,
                                      currentAuth,
                                    ),
                                    child: const Text(
                                      'Edit Photo',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.ink,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 16),
                const Divider(color: AppTheme.softSurface),

                // Organization info
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.business_outlined,
                    color: AppTheme.ink,
                  ),
                  title: const Text(
                    'Active Organization',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                  subtitle: Text(
                    activeTenant?.companyName ?? 'Food Op',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                ),

                const Divider(color: AppTheme.softSurface),

                // Check for Updates
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.system_update_alt_outlined,
                    color: AppTheme.ink,
                  ),
                  title: const Text(
                    'Check for Updates',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.ink,
                    ),
                  ),
                  subtitle: const Text(
                    'Version ${AppUpdateHelper.appVersion} (${AppUpdateHelper.buildNumber}) • Google Play / App Store',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: AppTheme.componentCorners,
                      border: Border.all(color: AppTheme.workspaceBorder),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Store',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFF3F4F6),
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(
                          Icons.open_in_new,
                          size: 12,
                          color: Color(0xFFF3F4F6),
                        ),
                      ],
                    ),
                  ),
                  onTap: () {
                    AppUpdateHelper.openStore(context: context);
                  },
                ),

                const Divider(color: AppTheme.softSurface),
                const SizedBox(height: 8),

                SignOutCard(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    context.read<TenantProvider>().clear();
                    context.read<InventoryProvider>().clear();
                    context.read<DepartmentProvider>().clear();
                    await auth.signOut();
                    if (!context.mounted) return;
                    Navigator.pushNamedAndRemoveUntil(
                      context,
                      '/signin',
                      (route) => false,
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }
}
