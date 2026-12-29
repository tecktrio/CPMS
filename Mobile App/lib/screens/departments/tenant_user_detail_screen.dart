import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_export_button.dart';
import '../../widgets/cpms_page_route.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/department_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_page_title.dart';
import '../../widgets/cpms_skeleton.dart';

String tenantUserDisplayName(TenantUserModel user) {
  if (user.fullName.trim().isNotEmpty) return user.fullName.trim();
  if (user.userName.isNotEmpty) return '@${user.userName}';
  return user.emailAddress.isEmpty ? 'Staff user' : user.emailAddress;
}

class TenantUserAvatar extends StatelessWidget {
  const TenantUserAvatar({super.key, required this.user, this.radius = 20});

  final TenantUserModel user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final name = tenantUserDisplayName(user)
        .replaceFirst(RegExp(r'^@'), '')
        .trim();
    final parts = name.split(RegExp(r'\s+'));
    final initials = parts.length > 1
        ? '${parts.first.characters.first}${parts.last.characters.first}'
        : name.characters.take(2).join();
    final url = ApiConstants.resolveImageUrl(user.avatarUrl);

    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.adminPeopleTint,
      foregroundColor: AppTheme.adminPeople,
      foregroundImage: url == null ? null : NetworkImage(url),
      onForegroundImageError: url == null ? null : (_, _) {},
      child: Text(initials.toUpperCase()),
    );
  }
}

class TenantUserDetailScreen extends StatefulWidget {
  const TenantUserDetailScreen({
    super.key,
    required this.userId,
    required this.canUpdate,
    required this.canDelete,
    this.embedded = false,
    this.onBack,
    this.onDeleted,
  });

  final String userId;
  final bool canUpdate;
  final bool canDelete;
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onDeleted;

  @override
  State<TenantUserDetailScreen> createState() => _TenantUserDetailScreenState();
}

class _TenantUserDetailScreenState extends State<TenantUserDetailScreen> {
  bool _removing = false;
  bool _updatingStatus = false;
  bool _savingDepartment = false;
  String? _selectedDepartmentId;
  String? _departmentError;

  Future<void> _saveDepartment(
    TenantUserModel user,
    String departmentId,
  ) async {
    if (!widget.canUpdate || _savingDepartment || _removing) return;
    setState(() {
      _savingDepartment = true;
      _departmentError = null;
    });
    final departments = context.read<DepartmentProvider>();
    final saved = await departments.updateTenantUser(
      userId: user.userId,
      departmentIds: [departmentId],
    );
    if (!mounted) return;
    setState(() {
      _savingDepartment = false;
      if (saved) {
        _selectedDepartmentId = null;
      } else {
        _departmentError =
            departments.errorMessage ?? 'Could not update the department.';
      }
    });
    if (saved) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Department updated.')));
    }
  }

  Future<void> _removeUser(TenantUserModel user) async {
    if (!widget.canDelete || _removing || _savingDepartment || _updatingStatus)
      return;
    final confirmed = await openCpmsPage<bool>(
      context: context,
      builder: (dialogContext) => CpmsFormPage(
        icon: Icons.person_remove_outlined,
        title: const Text('Delete user?'),
        content: Text(
          'Remove ${tenantUserDisplayName(user)} from this organization? Their membership and department assignment will be removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.dangerButtonBackground,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete user'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _removing = true);
    final departments = context.read<DepartmentProvider>();
    final removed = await departments.removeUserFromTenant(user.userId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          removed
              ? 'User removed from the organization.'
              : departments.errorMessage ?? 'Could not remove user.',
        ),
      ),
    );
    if (removed) {
      if (widget.embedded) {
        widget.onDeleted?.call();
      } else {
        Navigator.pop(context);
      }
    } else {
      setState(() => _removing = false);
    }
  }

  Future<void> _setUserActive(TenantUserModel user, bool active) async {
    if (!widget.canUpdate || _removing || _savingDepartment || _updatingStatus)
      return;
    final confirmed = await openCpmsPage<bool>(
      context: context,
      builder: (dialogContext) => CpmsFormPage(
        icon: active ? Icons.check_circle_outline : Icons.person_off_outlined,
        title: Text(active ? 'Activate user?' : 'Deactivate user?'),
        content: Text(
          active
              ? 'Restore sign-in access for ${tenantUserDisplayName(user)}?'
              : 'Deactivate ${tenantUserDisplayName(user)}? They will not be able to sign in until an administrator activates the account.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(active ? 'Activate user' : 'Deactivate user'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _updatingStatus = true);
    final departments = context.read<DepartmentProvider>();
    final saved = await departments.setTenantUserActive(
      userId: user.userId,
      active: active,
    );
    if (!mounted) return;
    setState(() => _updatingStatus = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? (active
                    ? 'User account activated.'
                    : 'User account deactivated.')
              : departments.errorMessage ?? 'Could not update account status.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final user = context
        .watch<DepartmentProvider>()
        .tenantUsers
        .where((entry) => entry.userId == widget.userId)
        .firstOrNull;
    final departmentNames = tenant.tenantDepartments
        .where(
          (department) =>
              user?.departmentIds.contains(department.departmentId) ?? false,
        )
        .map((department) => department.departmentName)
        .join(', ');
    final availableDepartments = tenant.tenantDepartments
        .where((department) => department.isActive)
        .toList();
    final currentDepartmentId = user?.departmentIds.firstOrNull;
    final preferredDepartmentId = _selectedDepartmentId ?? currentDepartmentId;
    final departmentId =
        availableDepartments.any(
          (department) => department.departmentId == preferredDepartmentId,
        )
        ? preferredDepartmentId
        : null;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppTheme.adminCanvas,
      appBar: widget.embedded && widget.onBack == null
          ? null
          : AppBar(
              primary: !widget.embedded,
              leading: widget.onBack == null
                  ? null
                  : BackButton(onPressed: widget.onBack),
              backgroundColor: kIsWeb
                  ? const Color(0xFF111317)
                  : AppTheme.adminCanvas,
              foregroundColor: kIsWeb ? Colors.white : AppTheme.adminInk,
              actions: [
                if (!widget.embedded)
                  CpmsExportButton(
                    title: 'User Details',
                    headers: const [
                      'Name',
                      'Username',
                      'Email',
                      'Departments',
                      'Status',
                    ],
                    rows: [
                      if (user != null)
                        [
                          user.fullName,
                          user.userName,
                          user.emailAddress,
                          departmentNames,
                          user.accountStatus,
                        ],
                    ],
                  ),
                const CpmsWebNavActions(),
              ],
              title: const CpmsPageTitle(
                'User details',
                icon: Icons.person_outline,
                accent: AppTheme.adminPeople,
              ),
            ),
      body:
          user == null &&
              context.watch<DepartmentProvider>().isLoadingTenantUsers
          ? const SkeletonRows()
          : user == null
          ? const Center(
              child: Text('This user is no longer in the organization.'),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TenantUserAvatar(user: user, radius: 26),
                            const SizedBox(height: 12),
                            Text(
                              tenantUserDisplayName(user),
                              style: theme.textTheme.headlineSmall,
                            ),
                            if (user.userName.isNotEmpty)
                              Text('@${user.userName}'),
                            if (user.emailAddress.isNotEmpty)
                              Text(user.emailAddress),
                            const SizedBox(height: 16),
                            Text(
                              'Department',
                              style: theme.textTheme.labelLarge,
                            ),
                            Text(
                              departmentNames.isEmpty
                                  ? 'Unassigned'
                                  : departmentNames,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Account status',
                              style: theme.textTheme.labelLarge,
                            ),
                            Text(
                              user.accountStatus.toLowerCase().replaceAll(
                                '_',
                                ' ',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (widget.canUpdate) ...[
                      const SizedBox(height: 16),
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Update department',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 12),
                              if (availableDepartments.isEmpty)
                                const Text('No active departments available.')
                              else ...[
                                DropdownButtonFormField<String>(
                                  key: ValueKey(departmentId),
                                  initialValue: departmentId,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Assign to department',
                                  ),
                                  items: [
                                    for (final department
                                        in availableDepartments)
                                      DropdownMenuItem(
                                        value: department.departmentId,
                                        child: Text(
                                          department.departmentName,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: _savingDepartment
                                      ? null
                                      : (id) {
                                          setState(() {
                                            _selectedDepartmentId = id;
                                            _departmentError = null;
                                          });
                                        },
                                ),
                                if (_departmentError != null) ...[
                                  const SizedBox(height: 8),
                                  Text(
                                    _departmentError!,
                                    style: TextStyle(
                                      color: theme.colorScheme.error,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                FilledButton(
                                  style: FilledButton.styleFrom(foregroundColor: Colors.white, 
                                    backgroundColor: AppTheme.primaryActionGreen,
                                  ),
                                  onPressed:
                                      _savingDepartment ||
                                          departmentId == null ||
                                          (user.departmentIds.length == 1 &&
                                              departmentId ==
                                                  currentDepartmentId)
                                      ? null
                                      : () =>
                                            _saveDepartment(user, departmentId),
                                  child: Text(
                                    _savingDepartment
                                        ? 'Saving…'
                                        : 'Save department',
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (widget.canUpdate || widget.canDelete) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          if (widget.canUpdate)
                            OutlinedButton.icon(
                              style:
                                  user.accountStatus.toUpperCase() == 'ACTIVE'
                                  ? OutlinedButton.styleFrom(
                                      backgroundColor:
                                          AppTheme.dangerButtonBackground,
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(
                                        color: AppTheme.dangerButtonBackground,
                                      ),
                                    )
                                  : null,
                              onPressed:
                                  _savingDepartment ||
                                      _removing ||
                                      _updatingStatus
                                  ? null
                                  : () => _setUserActive(
                                      user,
                                      user.accountStatus.toUpperCase() !=
                                          'ACTIVE',
                                    ),
                              icon: Icon(
                                user.accountStatus.toUpperCase() == 'ACTIVE'
                                    ? Icons.person_off_outlined
                                    : Icons.check_circle_outline,
                              ),
                              label: Text(
                                user.accountStatus.toUpperCase() == 'ACTIVE'
                                    ? 'Deactivate user'
                                    : 'Activate user',
                              ),
                            ),
                          if (widget.canDelete)
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                backgroundColor:
                                    AppTheme.dangerButtonBackground,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _savingDepartment || _updatingStatus
                                  ? null
                                  : () => _removeUser(user),
                              icon: const Icon(Icons.delete_outline),
                              label: const Text('Delete user'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}
