import '../../widgets/cpms_export_button.dart';
import '../../widgets/cpms_filter_menu.dart';
import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../widgets/cpms_page_title.dart';

import 'package:provider/provider.dart';

import '../../core/constants/permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/department_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/cpms_skeleton.dart';
import '../../widgets/app_footer.dart';
import '../../widgets/order_split_view.dart';
import '../../services/data_export_service.dart';
import '../../widgets/export_options_dialog.dart';
import 'update_user_departments_screen.dart';
import 'tenant_user_detail_screen.dart';

class DepartmentsListScreen extends StatefulWidget {
  final int initialTabIndex;
  const DepartmentsListScreen({super.key, this.initialTabIndex = 0});

  @override
  State<DepartmentsListScreen> createState() => _DepartmentsListScreenState();
}

class _DepartmentUserSummary extends StatelessWidget {
  const _DepartmentUserSummary({
    required this.label,
    required this.count,
    required this.icon,
  });

  final String label;
  final int count;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: AppTheme.adminPeopleTint,
      borderRadius: AppTheme.componentCorners,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppTheme.adminPeople),
        const SizedBox(width: 7),
        Text('$label: ', style: const TextStyle(color: AppTheme.secondaryInk)),
        Text('$count', style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );
}

class _DepartmentsListScreenState extends State<DepartmentsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _userSearchController = TextEditingController();
  String _searchQuery = '';
  String _userSearchQuery = '';
  String _userStatus = 'ALL';
  String _departmentStatus = 'all';

  IconData _departmentIcon(String value) {
    final name = value.trim().toLowerCase();
    if (name.contains('administrator'))
      return Icons.admin_panel_settings_outlined;
    if (name.contains('account')) return Icons.account_balance_outlined;
    if (name.contains('export')) return Icons.local_shipping_outlined;
    if (name.contains('pack')) return Icons.inventory_2_outlined;
    if (name.contains('production'))
      return Icons.precision_manufacturing_outlined;
    if (name.contains('quality') || name == 'qc')
      return Icons.fact_check_outlined;
    if (name.contains('sales')) return Icons.point_of_sale_outlined;
    if (name.contains('store')) return Icons.warehouse_outlined;
    if (name.contains('supervisor')) return Icons.assignment_ind_outlined;
    return Icons.business_outlined;
  }

  Widget _userStatusFilter() => CpmsFilterMenu(
    label: 'Filter by account status',
    options: const {
      'ALL': 'All users',
      'ACTIVE': 'Active',
      'OTHER': 'Not active',
    },
    value: _userStatus,
    onChanged: (value) => setState(() => _userStatus = value),
  );

  Widget _departmentStatusFilter() => CpmsFilterMenu(
    label: 'Filter departments',
    iconColor: Colors.white,
    options: const {
      'all': 'All departments',
      'active': 'Active',
      'inactive': 'Inactive',
    },
    value: _departmentStatus,
    onChanged: (value) => setState(() => _departmentStatus = value),
  );

  bool _matchesUser(TenantUserModel user, String query) {
    final active = user.accountStatus.toUpperCase() == 'ACTIVE';
    if (_userStatus == 'ACTIVE' && !active || _userStatus == 'OTHER' && active)
      return false;
    if (query.isEmpty) return true;
    return !user.isOrganizationOwner &&
        [
          user.fullName,
          user.userName,
          user.emailAddress,
        ].any((value) => value.toLowerCase().contains(query));
  }

  String? _departmentId;
  String? _selectedUserId;
  bool _addingUser = false;
  bool _sidebarVisible = true;

  void _openDepartment(String? id, {bool clearMainSearch = true}) {
    if (clearMainSearch) {
      _searchController.clear();
      _searchQuery = '';
    }
    _userSearchController.clear();
    setState(() {
      _departmentId = id;
      _selectedUserId = null;
      _addingUser = false;
      _userSearchQuery = '';
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadData();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _userSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final tenant = context.read<TenantProvider>();
    final dept = context.read<DepartmentProvider>();
    await Future.wait([
      tenant.loadTenantDepartments(),
      dept.loadTenantUsers(),
      dept.loadSystemPermissions(),
    ]);
    if (!mounted || _departmentId != null) return;
    final accounts = tenant.tenantDepartments
        .where(
          (department) =>
              department.departmentName.trim().toLowerCase() == 'accounts',
        )
        .firstOrNull;
    if (accounts != null) {
      setState(() => _departmentId = accounts.departmentId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    final deptProvider = context.watch<DepartmentProvider>();
    final auth = context.watch<AuthProvider>();
    final isAdmin =
        tenant.isTenantAdmin ||
        (tenant.activeTenant?.isAdmin ?? false) ||
        (auth.availableTenants.any(
          (t) => t.tenantId == tenant.activeTenant?.tenantId && t.isAdmin,
        ));

    final canAddUser = isAdmin || tenant.hasPermission(AppPermissions.userAdd);
    final canUpdateUser =
        isAdmin || tenant.hasPermission(AppPermissions.userUpdate);
    final canDeleteUser =
        isAdmin || tenant.hasPermission(AppPermissions.userDelete);

    final departmentNames = {
      for (final department in tenant.tenantDepartments)
        department.departmentId: department.departmentName,
    };
    final departments = tenant.tenantDepartments;
    final selectedDepartment = departments
        .where((department) => department.departmentId == _departmentId)
        .firstOrNull;
    final isUnassigned = _departmentId == '';
    final showingUsers = selectedDepartment != null || isUnassigned;
    final unassigned = deptProvider.tenantUsers
        .where(
          (user) =>
              user.departmentIds.isEmpty ||
              (tenant.departmentsError == null &&
                  !tenant.isLoadingDepartments &&
                  !user.departmentIds.any(departmentNames.containsKey)),
        )
        .toList();
    final allUsers = isUnassigned
        ? unassigned
        : deptProvider.tenantUsers.where((user) {
            return selectedDepartment == null ||
                user.departmentIds.contains(selectedDepartment.departmentId);
          }).toList();
    final query = _searchQuery.toLowerCase();
    final filteredUsers = allUsers
        .where((user) => _matchesUser(user, query))
        .toList();
    final filteredDepartments = departments.where((department) {
      final matchesStatus =
          _departmentStatus == 'all' ||
          department.isActive == (_departmentStatus == 'active');
      return matchesStatus &&
          (department.departmentName.toLowerCase().contains(query) ||
              department.description.toLowerCase().contains(query));
    }).toList();
    final showUnassigned =
        _departmentStatus == 'all' &&
        unassigned.isNotEmpty &&
        'unassigned'.contains(query);

    final isWideSplit =
        MediaQuery.of(context).size.width >= OrderSplitView.minimumWidth;
    final exportedUsers = isWideSplit
        ? allUsers
              .where(
                (user) => _matchesUser(user, _userSearchQuery.toLowerCase()),
              )
              .toList()
        : filteredUsers;
    final showAppBarBack = !isWideSplit && showingUsers;

    final addUser = FilledButton.icon(
      style: FilledButton.styleFrom(foregroundColor: Colors.white, backgroundColor: AppTheme.primaryActionGreen),
      icon: const Icon(Icons.person_add_outlined),
      label: const Text('Add user'),
      onPressed: selectedDepartment == null
          ? null
          : () async {
              if (isWideSplit) {
                setState(() {
                  _addingUser = true;
                  _selectedUserId = null;
                });
                return;
              }
              final added = await Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => UpdateUserDepartmentsScreen(
                    department: selectedDepartment,
                  ),
                ),
              );
              if (mounted && added == true) _openDepartment(_departmentId);
            },
    );
    final search = CpmsSearchBar(
      controller: _searchController,
      hintText: showingUsers ? 'Search users' : 'Search departments',
      filter: showingUsers ? _userStatusFilter() : _departmentStatusFilter(),
      accentColor: AppTheme.adminPeople,
      height: 48,
      onChanged: (value) => setState(() => _searchQuery = value.trim()),
    );

    return PopScope(
      canPop: isWideSplit
          ? (_selectedUserId == null && !_addingUser)
          : !showingUsers,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (isWideSplit && _addingUser) {
          setState(() => _addingUser = false);
        } else if (isWideSplit && _selectedUserId != null) {
          setState(() => _selectedUserId = null);
        } else if (!isWideSplit && showingUsers) {
          _openDepartment(null);
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.adminCanvas,
        appBar: AppBar(
          backgroundColor: kIsWeb
              ? const Color(0xFF111317)
              : kIsWeb
              ? AppTheme.slackAubergine
              : AppTheme.adminCanvas,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          foregroundColor: kIsWeb ? Colors.white : AppTheme.adminInk,
          leading: showAppBarBack
              ? BackButton(onPressed: () => _openDepartment(null))
              : null,
          title: CpmsPageTitle(
            isWideSplit
                ? 'Users & Departments'
                : (selectedDepartment?.departmentName ??
                      (isUnassigned ? 'Unassigned' : 'Users & Departments')),
            icon: Icons.groups_outlined,
            accent: AppTheme.adminPeople,
          ),
          actions: [
            if (!showingUsers)
              CpmsExportButton(
                title: 'Departments',
                headers: const ['Department', 'Description', 'Status'],
                rows: [
                  for (final department in filteredDepartments)
                    [
                      department.departmentName,
                      department.description,
                      department.isActive ? 'Active' : 'Inactive',
                    ],
                  if (showUnassigned) ['Unassigned', '', ''],
                ],
              )
            else
              CpmsToolbarAction(
                label: 'Export',
                icon: const Icon(
                  Icons.file_download_outlined,
                  color: kIsWeb ? Colors.white : AppTheme.adminInk,
                  size: 22,
                ),
                tooltip: 'Export Users',
                onPressed: exportedUsers.isEmpty
                    ? null
                    : () {
                        ExportOptionsDialog.show(
                          context,
                          title: 'Export Users Directory',
                          subtitle:
                              'Export ${exportedUsers.length} user(s) as PDF, CSV, or print.',
                          baseFileName:
                              'CPMS-Users-${DateTime.now().millisecondsSinceEpoch}',
                          onGeneratePdf: () =>
                              DataExportService.generateUsersPdf(
                                users: exportedUsers,
                                departments: tenant.tenantDepartments,
                                tenantName: tenant.activeTenant?.companyName,
                              ),
                          onGenerateCsv: () async =>
                              DataExportService.generateUsersCsvBytes(
                                users: exportedUsers,
                                departments: tenant.tenantDepartments,
                              ),
                        );
                      },
              ),

            const CpmsWebNavActions(),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= OrderSplitView.minimumWidth) {
              return _buildSplitView(
                context: context,
                tenant: tenant,
                deptProvider: deptProvider,
                departments: departments,
                filteredDepartments: filteredDepartments,
                unassigned: unassigned,
                showUnassigned: showUnassigned,
                selectedDepartment: selectedDepartment,
                showingUsers: showingUsers,
                allUsers: allUsers,
                filteredUsers: filteredUsers,
                departmentNames: departmentNames,
                search: search,
                addUser: addUser,
                canAddUser: canAddUser,
                canUpdateUser: canUpdateUser,
                canDeleteUser: canDeleteUser,
                query: query,
              );
            }
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppTheme.pageMaxWidth,
                ),
                child: RefreshIndicator(
                  color: AppTheme.adminPeople,
                  onRefresh: _loadData,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(AppTheme.pageHorizontalPadding, 16, AppTheme.pageHorizontalPadding, 32),
                    children: [
                      if (canAddUser && selectedDepartment?.isActive == true)
                        Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: 12),
                            addUser,
                          ],
                        )
                      else
                        search,
                      const SizedBox(height: 20),
                      if (!showingUsers)
                        if (tenant.isLoadingDepartments && departments.isEmpty)
                          const SkeletonRows()
                        else if (tenant.departmentsError != null ||
                            (filteredDepartments.isEmpty && !showUnassigned))
                          Text(
                            tenant.departmentsError ??
                                (query.isEmpty
                                    ? 'No departments available'
                                    : 'No matching departments'),
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              const gap = 12.0;
                              final columns = constraints.maxWidth >= 600
                                  ? 2
                                  : 1;
                              final width =
                                  (constraints.maxWidth - gap * (columns - 1)) /
                                  columns;
                              return Wrap(
                                spacing: gap,
                                runSpacing: gap,
                                children: [
                                  for (final department in filteredDepartments)
                                    SizedBox(
                                      width: width,
                                      child: _departmentCard(
                                        department.departmentName,
                                        deptProvider.tenantUsers
                                            .where(
                                              (user) =>
                                                  user.departmentIds.contains(
                                                    department.departmentId,
                                                  ),
                                            )
                                            .length,
                                        department.departmentId,
                                      ),
                                    ),
                                  if (showUnassigned)
                                    SizedBox(
                                      width: width,
                                      child: _departmentCard(
                                        'Unassigned',
                                        unassigned.length,
                                        '',
                                      ),
                                    ),
                                ],
                              );
                            },
                          )
                      else ...[
                        if (allUsers.isNotEmpty) ...[
                          Text(
                            query.isEmpty
                                ? '${allUsers.length} ${allUsers.length == 1 ? 'user' : 'users'}'
                                : '${filteredUsers.length} of ${allUsers.length} users',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(
                                  color: AppTheme.adminInk,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 8),
                        ],

                        if (deptProvider.isLoadingTenantUsers)
                          const SkeletonRows()
                        else if (allUsers.isEmpty)
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.45,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.people_outline,
                                    size: 48,
                                    color: AppTheme.adminPeople,
                                  ),
                                  const SizedBox(height: 14),
                                  const Text(
                                    'No users in this department',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.adminInk,
                                    ),
                                  ),
                                  if (canAddUser &&
                                      selectedDepartment?.isActive == true) ...[
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Use Add user to add staff to this department.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppTheme.secondaryInk,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          )
                        else if (filteredUsers.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Text(
                                'No users matching "$_searchQuery"',
                                style: const TextStyle(
                                  color: AppTheme.secondaryInk,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          )
                        else
                          Card(
                            margin: EdgeInsets.zero,
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (
                                  var index = 0;
                                  index < filteredUsers.length;
                                  index++
                                ) ...[
                                  if (index > 0) const Divider(height: 1),
                                  _buildUserRow(
                                    context,
                                    filteredUsers[index],
                                    departmentNames,
                                    canUpdateUser: canUpdateUser,
                                    canDeleteUser: canDeleteUser,
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                      const SizedBox(height: 24),
                      const AppFooter(topPadding: 16, bottomPadding: 24),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildSplitView({
    required BuildContext context,
    required TenantProvider tenant,
    required DepartmentProvider deptProvider,
    required List<DepartmentModel> departments,
    required List<DepartmentModel> filteredDepartments,
    required List<TenantUserModel> unassigned,
    required bool showUnassigned,
    required DepartmentModel? selectedDepartment,
    required bool showingUsers,
    required List<TenantUserModel> allUsers,
    required List<TenantUserModel> filteredUsers,
    required Map<String, String> departmentNames,
    required Widget search,
    required Widget addUser,
    required bool canAddUser,
    required bool canUpdateUser,
    required bool canDeleteUser,
    required String query,
  }) {
    final selectedUser = deptProvider.tenantUsers
        .where((u) => u.userId == _selectedUserId)
        .firstOrNull;
    final accent = AppTheme.adminPeople;
    final deptSearch = CpmsSearchBar(
      controller: _searchController,
      hintText: 'Search departments',
      filter: _departmentStatusFilter(),
      accentColor: accent,
      dark: true,
      height: 44,
      onChanged: (value) => setState(() => _searchQuery = value.trim()),
      onClear: () {
        _searchController.clear();
        setState(() => _searchQuery = '');
      },
    );

    final userQuery = _userSearchQuery.toLowerCase();
    final rightUsers = allUsers
        .where((user) => _matchesUser(user, userQuery))
        .toList();

    final departmentTitle = selectedDepartment?.departmentName ?? 'Unassigned';
    final departmentUsers = selectedDepartment == null
        ? unassigned
        : deptProvider.tenantUsers
              .where(
                (user) => user.departmentIds.contains(
                  selectedDepartment.departmentId,
                ),
              )
              .toList();
    final activeDepartmentUsers = departmentUsers
        .where((user) => user.accountStatus.toUpperCase() == 'ACTIVE')
        .length;

    Widget? detailPane;
    if (showingUsers) {
      if (_addingUser && selectedDepartment != null) {
        detailPane = UpdateUserDepartmentsScreen(
          key: ValueKey('add_${selectedDepartment.departmentId}'),
          department: selectedDepartment,
          embedded: true,
          onClose: (added) {
            setState(() => _addingUser = false);
            if (added) _openDepartment(_departmentId, clearMainSearch: false);
          },
        );
      } else if (selectedUser != null) {
        detailPane = TenantUserDetailScreen(
          key: ValueKey(selectedUser.userId),
          userId: selectedUser.userId,
          canUpdate: canUpdateUser && !selectedUser.isOrganizationOwner,
          canDelete: canDeleteUser && !selectedUser.isOrganizationOwner,
          embedded: true,
          onDeleted: () => setState(() => _selectedUserId = null),
          onBack: () => setState(() => _selectedUserId = null),
        );
      } else {
        final userSearchBar = CpmsSearchBar(
          controller: _userSearchController,
          hintText: 'Search users',
          filter: _userStatusFilter(),
          accentColor: accent,
          height: 44,
          onChanged: (value) => setState(() => _userSearchQuery = value.trim()),
          onClear: () {
            _userSearchController.clear();
            setState(() => _userSearchQuery = '');
          },
        );
        detailPane = RefreshIndicator(
          color: accent,
          onRefresh: _loadData,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.pageMaxWidth,
              ),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(AppTheme.pageHorizontalPadding, 16, AppTheme.pageHorizontalPadding, 32),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              departmentTitle,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: AppTheme.adminInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                _DepartmentUserSummary(
                                  label: 'Total users',
                                  count: departmentUsers.length,
                                  icon: Icons.groups_outlined,
                                ),
                                _DepartmentUserSummary(
                                  label: 'Active users',
                                  count: activeDepartmentUsers,
                                  icon: Icons.check_circle_outline,
                                ),
                                if (userQuery.isNotEmpty)
                                  _DepartmentUserSummary(
                                    label: 'Search results',
                                    count: rightUsers.length,
                                    icon: Icons.search,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (canAddUser && selectedDepartment?.isActive == true)
                        addUser,
                    ],
                  ),
                  const SizedBox(height: 14),
                  userSearchBar,
                  const SizedBox(height: 16),
                  if (deptProvider.isLoadingTenantUsers)
                    const SkeletonRows()
                  else if (allUsers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(Icons.people_outline, size: 48, color: accent),
                            const SizedBox(height: 12),
                            const Text(
                              'No users in this department',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.adminInk,
                              ),
                            ),
                            if (canAddUser &&
                                selectedDepartment?.isActive == true) ...[
                              const SizedBox(height: 6),
                              const Text(
                                'Use Add user to add staff to this department.',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.secondaryInk,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  else if (rightUsers.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Center(
                        child: Text(
                          'No users matching "$_userSearchQuery"',
                          style: const TextStyle(
                            color: AppTheme.secondaryInk,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    )
                  else
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (
                            var index = 0;
                            index < rightUsers.length;
                            index++
                          ) ...[
                            if (index > 0) const Divider(height: 1),
                            _buildUserRow(
                              context,
                              rightUsers[index],
                              departmentNames,
                              canUpdateUser: canUpdateUser,
                              canDeleteUser: canDeleteUser,
                              onTap: () => setState(
                                () =>
                                    _selectedUserId = rightUsers[index].userId,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return OrderSplitView(
      emptyMessage: 'Select a department to view its users.',
      sidebarVisible: _sidebarVisible,
      onToggleSidebar: () => setState(() => _sidebarVisible = !_sidebarVisible),
      orders: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_sidebarVisible)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Departments',
                          style: TextStyle(
                            color: AppTheme.ink,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hide sidebar',
                        onPressed: () =>
                            setState(() => _sidebarVisible = false),
                        icon: const Icon(
                          Icons.menu_open_rounded,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    (filteredDepartments.length + (showUnassigned ? 1 : 0))
                            .toString() +
                        ' departments',
                    style: const TextStyle(
                      color: AppTheme.secondaryInk,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 14),
                  deptSearch,
                ],
              ),
            ),
          const Divider(height: 1),
          Expanded(
            child: RefreshIndicator(
              color: accent,
              onRefresh: _loadData,
              child: tenant.isLoadingDepartments && departments.isEmpty
                  ? const SkeletonRows()
                  : (tenant.departmentsError != null ||
                        (filteredDepartments.isEmpty && !showUnassigned))
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            tenant.departmentsError ??
                                (query.isEmpty
                                    ? 'No departments available'
                                    : 'No matching departments'),
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
                      children: [
                        for (final department in filteredDepartments)
                          _departmentSidebarRow(
                            name: department.departmentName,
                            icon: _departmentIcon(department.departmentName),
                            selected: _departmentId == department.departmentId,
                            count: deptProvider.isLoadingTenantUsers
                                ? null
                                : deptProvider.tenantUsers
                                      .where(
                                        (user) => user.departmentIds.contains(
                                          department.departmentId,
                                        ),
                                      )
                                      .length,
                            onTap: () => _openDepartment(
                              department.departmentId,
                              clearMainSearch: false,
                            ),
                          ),
                        if (showUnassigned)
                          _departmentSidebarRow(
                            name: 'Unassigned',
                            icon: Icons.person_off_outlined,
                            selected: _departmentId == '',
                            count: deptProvider.isLoadingTenantUsers
                                ? null
                                : unassigned.length,
                            onTap: () =>
                                _openDepartment('', clearMainSearch: false),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
      detail: detailPane,
    );
  }

  Widget _departmentSidebarRow({
    required String name,
    required IconData icon,
    required bool selected,
    required int? count,
    required VoidCallback onTap,
  }) {
    final foreground = selected ? AppTheme.ink : AppTheme.secondaryInk;
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Material(
        color: selected ? AppTheme.slackPurpleTint : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.componentCorners,
          side: BorderSide(
            color: selected ? AppTheme.strongBorder : Colors.transparent,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 4,
          ),
          minLeadingWidth: 24,
          horizontalTitleGap: 10,
          shape: RoundedRectangleBorder(borderRadius: AppTheme.componentCorners),
          selected: selected,
          selectedTileColor: Colors.transparent,
          leading: Icon(icon, color: foreground, size: 20),
          title: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: foreground,
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (count != null)
                Text(
                  count.toString(),
                  style: TextStyle(color: foreground, fontSize: 12),
                ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: foreground, size: 18),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _departmentCard(String name, int count, String id) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: const Icon(
          Icons.groups_outlined,
          color: AppTheme.secondaryInk,
        ),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: context.watch<DepartmentProvider>().isLoadingTenantUsers
            ? const CpmsSkeleton(width: 72)
            : Text('$count ${count == 1 ? 'user' : 'users'}'),
        trailing: const Icon(Icons.chevron_right, color: AppTheme.secondaryInk),
        onTap: () => _openDepartment(id),
      ),
    );
  }

  Widget _buildUserRow(
    BuildContext context,
    TenantUserModel user,
    Map<String, String> departmentNames, {
    required bool canUpdateUser,
    required bool canDeleteUser,
    VoidCallback? onTap,
  }) {
    final name = tenantUserDisplayName(user);
    final department = user.departmentIds
        .map((id) => departmentNames[id])
        .whereType<String>()
        .where((name) => name.isNotEmpty)
        .join(', ');
    final subtitle = [
      if (user.userName.isNotEmpty) '@${user.userName}',
      department.isEmpty ? 'Unassigned' : department,
    ].join(' · ');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: TenantUserAvatar(user: user),
      title: Text(
        name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: AppTheme.adminInk,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: const Icon(
        Icons.chevron_right_rounded,
        color: AppTheme.secondaryInk,
      ),
      onTap:
          onTap ??
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TenantUserDetailScreen(
                userId: user.userId,
                canUpdate: canUpdateUser && !user.isOrganizationOwner,
                canDelete: canDeleteUser && !user.isOrganizationOwner,
              ),
            ),
          ),
    );
  }
}
