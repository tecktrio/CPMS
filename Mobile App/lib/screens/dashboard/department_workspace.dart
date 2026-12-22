import 'package:cpms_mobile/widgets/cpms_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/permissions.dart';
import '../../core/theme/app_theme.dart';
import '../../models/qc_daily_form_definitions.dart';
import '../../providers/qc_daily_report_provider.dart';
import '../../providers/tenant_provider.dart';
import '../departments/departments_list_screen.dart';
import '../items/items_list_screen.dart';
import '../production/order_work_screen.dart';
import '../purchase_orders/purchase_orders_list_screen.dart';
import '../qc/qc_daily_reports_list_screen.dart';
import '../qc/rate_chart_screen.dart';
import '../store_rooms/store_rooms_list_screen.dart';
import 'signage_embed_banner.dart';

enum DepartmentWorkspace {
  administrator(
    'Administration',
    'Organization overview',
    Icons.admin_panel_settings_outlined,
  ),
  sales('Sales', 'Customer orders', Icons.storefront_outlined),
  storeRoom(
    'Store Room',
    'Stock and storage',
    Icons.warehouse_outlined,
  ),
  productionManager(
    'Production',
    'Manage Production Line',
    Icons.account_tree_outlined,
  ),
  supervisor(
    'Supervision',
    'Production floor',
    Icons.assignment_outlined,
  ),
  quality(
    'QC',
    'Quality inspections',
    Icons.fact_check_outlined,
  ),
  packing('Packing', 'Packing station', Icons.inventory_2_outlined),
  export('Export', 'Dispatch desk', Icons.local_shipping_outlined),
  accounts(
    'Accounts',
    'Order reconciliation',
    Icons.calculate_outlined,
  );

  const DepartmentWorkspace(this.label, this.title, this.icon);

  final String label;
  final String title;
  final IconData icon;

  Color get color => AppTheme.ink;

  static DepartmentWorkspace? resolve(TenantProvider tenant) {
    if (tenant.isTenantAdmin) return administrator;
    return switch (tenant.selectedDepartmentName?.trim().toLowerCase()) {
      'administrator' => administrator,
      'sales' => sales,
      'store room' || 'store rooms' || 'storeroom' => storeRoom,
      'production manager' || 'production managers' => productionManager,
      'supervisor' || 'supervisors' => supervisor,
      'qc' ||
      'qa' ||
      'quality' ||
      'quality control department' ||
      'quality control team' ||
      'quality assurance department' ||
      'quality control' ||
      'quality assurance' ||
      'quality assurance team' => quality,
      'packer' || 'packers' || 'packing' => packing,
      'export' || 'exports' || 'exporting team' => export,
      'accounts' || 'accounts team' || 'accounting' => accounts,
      _ => null,
    };
  }

  String? get orderWorkRole => switch (this) {
    productionManager => 'PRODUCTION_MANAGER',
    supervisor => 'SUPERVISOR',
    quality => 'QC',
    packing => 'PACKER',
    export => 'EXPORT',
    accounts => 'ACCOUNTS',
    _ => null,
  };
}

class DepartmentWorkspaceView extends StatefulWidget {
  const DepartmentWorkspaceView({
    super.key,
    required this.workspace,
    required this.onRefresh,
    this.userName,
    this.userAvatarUrl,
    this.onProfileTap,
  });

  final DepartmentWorkspace workspace;
  final Future<void> Function() onRefresh;
  final String? userName;
  final String? userAvatarUrl;
  final VoidCallback? onProfileTap;

  @override
  State<DepartmentWorkspaceView> createState() =>
      _DepartmentWorkspaceViewState();
}

class _DepartmentWorkspaceViewState extends State<DepartmentWorkspaceView> {
  bool _enteredWorkspace = false;

  static const _rateChartModule = (
    'Rate Chart',
    Icons.currency_rupee,
    RateChartScreen(),
  );

  bool _canViewRateChart(TenantProvider tenant) =>
      tenant.hasPermission(AppPermissions.qcRead) ||
      tenant.hasPermission(AppPermissions.qcCheck) ||
      tenant.hasPermission(AppPermissions.qcUpdate);

  @override
  Widget build(BuildContext context) {
    final tenant = context.watch<TenantProvider>();
    if (!_enteredWorkspace) {
      return _buildHomePage(context, tenant);
    }

    Widget workspaceBody;
    if (widget.workspace == DepartmentWorkspace.administrator) {
      workspaceBody = _buildModulePicker(context, tenant, [
        if (tenant.hasPermission(AppPermissions.userRead))
          (
            'Manage users and departments',
            Icons.groups_outlined,
            const DepartmentsListScreen(),
          ),
        (
          'Manage store rooms',
          Icons.warehouse_outlined,
          const StoreRoomsListScreen(),
        ),
        ('Manage items', Icons.view_in_ar_outlined, const ItemsListScreen()),
        (
          'QC Daily Reports',
          Icons.fact_check_outlined,
          const QcDailyReportsListScreen(),
        ),
        if (_canViewRateChart(tenant)) _rateChartModule,
      ]);
    } else {
      final permission = switch (widget.workspace) {
        DepartmentWorkspace.sales ||
        DepartmentWorkspace.accounts => AppPermissions.poRead,
        DepartmentWorkspace.storeRoom => AppPermissions.storeroomRead,
        DepartmentWorkspace.productionManager ||
        DepartmentWorkspace.supervisor => AppPermissions.productionRead,
        DepartmentWorkspace.quality => null,
        DepartmentWorkspace.packing => AppPermissions.packingUpdate,
        DepartmentWorkspace.export => AppPermissions.exportRead,
        DepartmentWorkspace.administrator => AppPermissions.userRead,
      };

      if (permission != null && !tenant.hasPermission(permission)) {
        workspaceBody = RefreshIndicator(
          color: widget.workspace.color,
          onRefresh: widget.onRefresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: const [
              Text('No workflow access is available for this department.'),
            ],
          ),
        );
      } else {
        workspaceBody = switch (widget.workspace) {
          DepartmentWorkspace.sales => const PurchaseOrdersListScreen(
            embedded: true,
          ),
          DepartmentWorkspace.storeRoom => const StoreRoomsListScreen(
            embedded: true,
          ),
          _ => OrderWorkScreen(workspace: widget.workspace, embedded: true),
        };
      }
    }

    final managementActions = [
      if (widget.workspace == DepartmentWorkspace.quality && _canViewRateChart(tenant))
        _rateChartModule,
      if (widget.workspace == DepartmentWorkspace.quality)
        (
          'Daily Reports',
          Icons.assignment_turned_in_outlined,
          const QcDailyReportsListScreen(),
        ),
    ];

    final workspaceShell = Column(
      children: [
        Material(
          color: AppTheme.adminCanvas,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 16, 4),
            child: Row(
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => _enteredWorkspace = false),
                  icon: const Icon(Icons.home_outlined, size: 18),
                  label: const Text('Home'),
                ),
                const Spacer(),
                Chip(
                  avatar: Icon(
                    widget.workspace.icon,
                    size: 16,
                    color: widget.workspace.color,
                  ),
                  label: Text(widget.workspace.label),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
        if (managementActions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                children: [
                  for (final (label, icon, screen) in managementActions)
                    TextButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => screen),
                      ),
                      icon: Icon(icon, size: 18),
                      label: Text(label),
                    ),
                ],
              ),
            ),
          ),
        const Divider(height: 1),
        Expanded(child: workspaceBody),
      ],
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _enteredWorkspace = false);
      },
      child: workspaceShell,
    );
  }

  Widget _buildHomePage(BuildContext context, TenantProvider tenant) {
    final theme = Theme.of(context);
    final exportActions = [
      if (tenant.hasPermission(AppPermissions.poRead))
        (
          'Manage purchase orders',
          Icons.receipt_long_outlined,
          const PurchaseOrdersListScreen(),
        ),
      if (tenant.hasPermission(AppPermissions.exportRead)) _rateChartModule,
    ];
    final name = widget.userName?.trim();
    final organization = tenant.activeTenant?.companyName.trim();
    final initial = name == null || name.isEmpty
        ? widget.workspace.label.characters.first.toUpperCase()
        : name.characters.first.toUpperCase();
    final isWide = MediaQuery.of(context).size.width >= 700;
    final buttonLabel = switch (widget.workspace) {
      DepartmentWorkspace.administrator => 'Open Administration',
      DepartmentWorkspace.sales => 'Open Sales & Purchase Orders',
      DepartmentWorkspace.storeRoom => 'Open Store Rooms',
      _ => 'Open ${widget.workspace.label} Workspace',
    };

    return ColoredBox(
      color: AppTheme.adminCanvas,
      child: RefreshIndicator(
        color: widget.workspace.color,
        onRefresh: widget.onRefresh,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppTheme.pageHorizontalPadding, 24, AppTheme.pageHorizontalPadding, 32),
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: widget.onProfileTap,
                      tooltip: 'Account profile',
                      padding: EdgeInsets.zero,
                      icon: CircleAvatar(
                        radius: 25,
                        foregroundImage: widget.userAvatarUrl == null
                            ? null
                            : NetworkImage(widget.userAvatarUrl!),
                        onForegroundImageError: widget.userAvatarUrl == null
                            ? null
                            : (_, _) {},
                        backgroundColor: widget.workspace.color.withValues(
                          alpha: 0.14,
                        ),
                        foregroundColor: widget.workspace.color,
                        child: Text(initial),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name == null || name.isEmpty
                                ? 'Welcome'
                                : 'Hi, $name',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (organization != null && organization.isNotEmpty)
                            Text(
                              '$organization · ${widget.workspace.label}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SignageEmbedBanner(
                  isWide: isWide,
                  visible: !_enteredWorkspace,
                ),
                const SizedBox(height: 20),
                if (tenant.isLoading && !tenant.hasLoadedPermissions && !tenant.isTenantAdmin)
                  const SkeletonRows()
                else if (widget.workspace == DepartmentWorkspace.productionManager)
                  ..._moduleTiles(_productionActions(tenant))
                else
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompact = constraints.maxWidth < 540;
                          final infoRow = Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: widget.workspace.color,
                                foregroundColor: Colors.white,
                                child: Icon(widget.workspace.icon, size: 24),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.workspace.label,
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.adminInk,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      widget.workspace.title,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: AppTheme.secondaryInk,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                          final actionButton = FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: widget.workspace.color,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                                vertical: 14,
                              ),
                            ),
                            onPressed: () =>
                                setState(() => _enteredWorkspace = true),
                            icon: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                            ),
                            label: Text(buttonLabel),
                          );

                          if (isCompact) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                infoRow,
                                const SizedBox(height: 16),
                                actionButton,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Expanded(child: infoRow),
                              const SizedBox(width: 12),
                              actionButton,
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                if (widget.workspace == DepartmentWorkspace.export &&
                    exportActions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  ..._moduleTiles(exportActions),
                ],
                if (widget.workspace == DepartmentWorkspace.quality) ...[
                  const SizedBox(height: 16),
                  _buildQcDailyReportsCard(context, theme),
                  if (_canViewRateChart(tenant)) ...[
                    const SizedBox(height: 16),
                    ..._moduleTiles([_rateChartModule]),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQcDailyReportsCard(BuildContext context, ThemeData theme) {
    final dailyProvider = context.watch<QcDailyReportProvider>();
    final completedCount = qcDailyForms
        .where((f) => dailyProvider.recordFor(f.id)?.status == 'COMPLETED')
        .length;
    final subtitleText = dailyProvider.recordsByFormId.isEmpty
        ? '${qcDailyForms.length} daily QC forms to complete'
        : '$completedCount of ${qcDailyForms.length} forms completed today';

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 540;
            final infoRow = Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppTheme.softSurface,
                  foregroundColor: AppTheme.ink,
                  child: const Icon(
                    Icons.assignment_turned_in_outlined,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Daily Reports',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.adminInk,
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (dailyProvider.isLoadingDay) const CpmsSkeleton() else Text(
                        subtitleText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
            final actionButton = FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.ink,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const QcDailyReportsListScreen(),
                  ),
                );
              },
              icon: const Icon(Icons.list_alt_rounded, size: 18),
              label: const Text('Daily Reports'),
            );

            if (isCompact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  infoRow,
                  const SizedBox(height: 16),
                  actionButton,
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: infoRow),
                const SizedBox(width: 12),
                actionButton,
              ],
            );
          },
        ),
      ),
    );
  }

  List<(String, IconData, Widget)> _productionActions(TenantProvider tenant) =>
      [
        if (tenant.hasPermission(AppPermissions.productionRead))
          (
            widget.workspace.title,
            widget.workspace.icon,
            const OrderWorkScreen(workspace: DepartmentWorkspace.productionManager),
          ),
        if (tenant.hasPermission(AppPermissions.poRead))
          (
            'Manage purchase orders',
            Icons.receipt_long_outlined,
            const PurchaseOrdersListScreen(),
          ),
        if (tenant.hasPermission(AppPermissions.itemRead))
          ('Manage items', Icons.view_in_ar_outlined, const ItemsListScreen()),
        if (tenant.hasPermission(AppPermissions.storeroomRead))
          ('Manage store rooms', Icons.warehouse_outlined, const StoreRoomsListScreen()),
        if (tenant.hasPermission(AppPermissions.productionRead))
          (
            'QC Daily Reports',
            Icons.fact_check_outlined,
            const QcDailyReportsListScreen(readOnly: true),
          ),
      ];

  List<Widget> _moduleTiles(List<(String, IconData, Widget)> actions) => [
      LayoutBuilder(
        builder: (context, constraints) {
          const gap = 12.0;
          final columns = constraints.maxWidth >= 720
              ? 3
              : constraints.maxWidth >= 500
              ? 2
              : 1;
          final width =
              (constraints.maxWidth - (columns - 1) * gap) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final (title, icon, screen) in actions)
                SizedBox(
                  width: width,
                  child: _WorkspaceModuleTile(
                    title: title,
                    icon: icon,
                    screen: screen,
                  ),
                ),
            ],
          );
        },
      ),
      if (actions.isEmpty)
        const Text('No workflow access is available for this department.'),
  ];

  Widget _buildModulePicker(
    BuildContext context,
    TenantProvider tenant,
    List<(String, IconData, Widget)> actions,
  ) {
    final theme = Theme.of(context);
    final name = widget.userName?.trim();
    final organization = tenant.activeTenant?.companyName.trim();
    final initial = name == null || name.isEmpty
        ? widget.workspace.label.characters.first
        : name.characters.first.toUpperCase();

    return ColoredBox(
      color: AppTheme.adminCanvas,
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(AppTheme.pageHorizontalPadding, 24, AppTheme.pageHorizontalPadding, 32),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: widget.onProfileTap,
                    tooltip: 'Account profile',
                    padding: EdgeInsets.zero,
                    icon: CircleAvatar(
                      radius: 25,
                      foregroundImage: widget.userAvatarUrl == null
                          ? null
                          : NetworkImage(widget.userAvatarUrl!),
                      onForegroundImageError: widget.userAvatarUrl == null
                          ? null
                          : (_, _) {},
                      backgroundColor: AppTheme.adminTint,
                      foregroundColor: AppTheme.adminInk,
                      child: Text(initial),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  name == null || name.isEmpty ? widget.workspace.label : 'Hi, $name',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (organization != null && organization.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(organization, style: theme.textTheme.bodyMedium),
                ],
                const SizedBox(height: 24),
                ..._moduleTiles(actions),
                if (widget.workspace == DepartmentWorkspace.administrator) ...[
                  const SizedBox(height: 16),
                  const _BannerManagementCard(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WorkspaceModuleTile extends StatelessWidget {
  const _WorkspaceModuleTile({
    required this.title,
    required this.icon,
    required this.screen,
  });

  final String title;
  final IconData icon;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    final (color, description) = switch (screen) {
      DepartmentsListScreen() => (
        AppTheme.adminPeople,
        'Assign staff to departments',
      ),
      StoreRoomsListScreen() => (
        AppTheme.adminStorage,
        'Manage rooms and stock',
      ),
      OrderWorkScreen() => (
        DepartmentWorkspace.productionManager.color,
        'Plan production and assign supervisors',
      ),
      PurchaseOrdersListScreen() => (
        DepartmentWorkspace.sales.color,
        'Create and edit purchase orders',
      ),
      QcDailyReportsListScreen() => (AppTheme.adminItems, 'View daily QC reports'),
      RateChartScreen() => (AppTheme.adminItems, 'View item prices in INR by country'),
      _ => (AppTheme.adminItems, 'Maintain the item catalog'),
    };
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () =>
            Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => screen)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 172),
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: color,
                    foregroundColor: Colors.white,
                    child: Icon(icon, size: 22),
                  ),
                  const Spacer(),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.secondaryInk,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(description, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _BannerManagementCard extends StatelessWidget {
  const _BannerManagementCard();

  static const _url = 'https://screenpilot.bigburry.com/login';
  static const _username = 'cloud.cyaninternational@gmail.com';
  static const _password = '12345678';

  Future<void> _openPortal(BuildContext context) async {
    final uri = Uri.parse(_url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open $_url')),
      );
    }
  }

  void _copy(BuildContext context, String label, String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label copied to clipboard')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final isCompact = constraints.maxWidth < 520;
                final headerRow = Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: DepartmentWorkspace.administrator.color,
                      foregroundColor: Colors.white,
                      child: const Icon(Icons.tv_outlined, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Banner / Screens Content Management',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: AppTheme.adminInk,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _url,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTheme.secondaryInk,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
                final openButton = FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: DepartmentWorkspace.administrator.color,
                  ),
                  onPressed: () => _openPortal(context),
                  icon: const Icon(Icons.open_in_new_rounded, size: 16),
                  label: const Text('Open Portal'),
                );
                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      headerRow,
                      const SizedBox(height: 12),
                      openButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: headerRow),
                    const SizedBox(width: 12),
                    openButton,
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Username: ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Flexible(
                      child: SelectableText(
                        _username,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppTheme.adminInk,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      tooltip: 'Copy username',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _copy(context, 'Username', _username),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Password: ',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SelectableText(
                      _password,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppTheme.adminInk,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      tooltip: 'Copy password',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _copy(context, 'Password', _password),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
