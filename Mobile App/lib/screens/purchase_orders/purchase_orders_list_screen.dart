import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_export_button.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_skeleton.dart';

import '../../widgets/cpms_page_title.dart';
import '../../widgets/po_search_controls.dart';

import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/permissions.dart';
import '../../providers/purchase_order_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/order_split_view.dart';
import '../../widgets/app_footer.dart';
import 'create_purchase_order_screen.dart';
import 'purchase_order_detail_screen.dart';

class PurchaseOrdersListScreen extends StatefulWidget {
  const PurchaseOrdersListScreen({
    super.key,
    this.initialStatus = 'ALL',
    this.embedded = false,
  });

  final bool embedded;
  final String initialStatus;

  @override
  State<PurchaseOrdersListScreen> createState() =>
      _PurchaseOrdersListScreenState();
}

class _PurchaseOrdersListScreenState extends State<PurchaseOrdersListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');
  String _searchQuery = '';
  String? _selectedOrderId;
  bool _creatingPo = false;
  late String _selectedStatus = widget.initialStatus;
  PoSort _sort = PoSort.newest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshData();
    });
  }

  void _selectOrder(String id) {
    setState(() => _selectedOrderId = id);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshData() async {
    final prov = context.read<PurchaseOrderProvider>();
    final tenant = context.read<TenantProvider>();
    await Future.wait([
      tenant.loadTenantPermissions(),
      prov.loadPurchaseOrders(),
      prov.loadCustomers(),
    ]);
  }

  Color _getStatusBg(String status) {
    switch (status.toUpperCase()) {
      case 'CONFIRMED':
        return AppTheme.softSurface;
      case 'IN_PRODUCTION':
        return const Color(0xFFFEF3C7);
      case 'SHIPPED':
        return AppTheme.softSurface;
      case 'DELIVERED':
        return AppTheme.softSurface;
      case 'CANCELLED':
        return const Color(0xFFFEF2F2);
      case 'DRAFT':
      default:
        return AppTheme.softSurface;
    }
  }

  Color _getStatusTextColor(String status) {
    switch (status.toUpperCase()) {
      case 'CONFIRMED':
        return AppTheme.ink;
      case 'IN_PRODUCTION':
        return const Color(0xFFB45309);
      case 'SHIPPED':
        return AppTheme.ink;
      case 'DELIVERED':
        return AppTheme.ink;
      case 'CANCELLED':
        return const Color(0xFFDC2626);
      case 'DRAFT':
      default:
        return AppTheme.secondaryInk;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => _buildScreen(
        context,
        split: constraints.maxWidth >= OrderSplitView.minimumWidth,
      ),
    );
  }

  Widget _buildScreen(BuildContext context, {required bool split}) {
    final poProvider = context.watch<PurchaseOrderProvider>();
    final tenant = context.watch<TenantProvider>();
    final isAdmin = tenant.isTenantAdmin;
    final canCreatePo =
        isAdmin || tenant.hasPermission(AppPermissions.poCreate);
    final isSupervisor = tenant.isUserInSupervisorDepartment;
    final allOrders = poProvider.purchaseOrders.where(
      (order) =>
          order.tenantId == tenant.activeTenant?.tenantId &&
          (!isSupervisor || order.wasConfirmed),
    );

    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    final filteredOrders = allOrders.where((po) {
      final matchesSearch =
          po.poNumber.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          po.customerName.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesStatus =
          _selectedStatus == 'ALL' ||
          po.status.toUpperCase() == _selectedStatus;
      return matchesSearch && matchesStatus;
    }).toList();

    filteredOrders.sort(
      (a, b) => _sort.compare(a.poDate, a.poNumber, b.poDate, b.poNumber),
    );
    if (split &&
        filteredOrders.isNotEmpty &&
        !filteredOrders.any((order) => order.poId == _selectedOrderId)) {
      _selectedOrderId = filteredOrders.first.poId;
    }
    final selected = allOrders
        .where((po) => po.poId == _selectedOrderId)
        .firstOrNull;
    if (widget.embedded && !split && selected != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _selectedOrderId = null);
        },
        child: PurchaseOrderDetailScreen(
          key: ValueKey(selected.poId),
          poId: selected.poId,
          embedded: true,
          onBack: () => setState(() => _selectedOrderId = null),
        ),
      );
    }

    final inProductionCount = allOrders
        .where((po) => po.status.toUpperCase() == 'IN_PRODUCTION')
        .length;

    final splitOrders = split
        ? _splitOrders(
            filteredOrders,
            selected,
            isAdmin,
            poProvider.isLoadingPurchaseOrders && allOrders.isEmpty,
            isSupervisor,
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        primary: !widget.embedded,
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: kIsWeb ? const Color(0xFF111317) : Color(0xFF181B20),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: widget.embedded
            ? null
            : IconButton(
                icon: kIsWeb
                    ? const BackButtonIcon()
                    : const Icon(
                        Icons.arrow_back,
                        color: Color(0xFFF3F4F6),
                        size: 24,
                      ),
                onPressed: () => Navigator.pop(context),
              ),
        titleSpacing: widget.embedded ? null : 0,
        title: const CpmsPageTitle(
          'Purchase Orders',
          icon: Icons.receipt_long_outlined,
        ),
        actions: [
          CpmsExportButton(
            title: 'Purchase Orders',
            headers: const [
              'PO number',
              'Customer',
              'Date',
              'Stage',
              'Cartons',
              'Packets',
            ],
            rows: [
              for (final order in filteredOrders)
                [
                  order.poNumber,
                  order.customerName,
                  _dateFormat.format(order.poDate),
                  order.status,
                  '${order.totalCartons}',
                  '${order.totalPackets}',
                ],
            ],
          ),

          const CpmsWebNavActions(),
        ],
      ),
      body:
          splitOrders ??
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.pageMaxWidth,
              ),
              child: Column(
                children: [
                  // Search & Filter Controls
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      8,
                      AppTheme.pageHorizontalPadding,
                      10,
                    ),
                    child: _buildSearchControls(isSupervisor),
                  ),

                  // Metrics Banner (Total Orders & Total Cartons - Uber Style)
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: AppTheme.pageHorizontalPadding,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedStatus = 'ALL';
                              });
                            },
                            borderRadius: AppTheme.componentCorners,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Color(0xFF20242B),
                                borderRadius: AppTheme.componentCorners,
                                border: Border.all(
                                  color: _selectedStatus == 'ALL'
                                      ? Color(0xFFF3F4F6)
                                      : AppTheme.workspaceBorder,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'TOTAL ORDERS',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.muted,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (poProvider.isLoadingPurchaseOrders)
                                        const CpmsSkeleton(
                                          width: 44,
                                          height: 26,
                                        )
                                      else
                                        Text(
                                          '${allOrders.length}',
                                          style: const TextStyle(
                                            fontSize: 28,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFFF3F4F6),
                                            height: 1.0,
                                          ),
                                        ),
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: AppTheme.softSurface,
                                          borderRadius:
                                              AppTheme.componentCorners,
                                          border: Border.all(
                                            color: AppTheme.softSurface,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.description_outlined,
                                          color: Color(0xFFF3F4F6),
                                          size: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              setState(() {
                                _selectedStatus = 'IN_PRODUCTION';
                              });
                            },
                            borderRadius: AppTheme.componentCorners,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Color(0xFF20242B),
                                borderRadius: AppTheme.componentCorners,
                                border: Border.all(
                                  color: _selectedStatus == 'IN_PRODUCTION'
                                      ? Color(0xFFF3F4F6)
                                      : AppTheme.workspaceBorder,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'IN PRODUCTION',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.muted,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (poProvider.isLoadingPurchaseOrders)
                                        const CpmsSkeleton(
                                          width: 44,
                                          height: 26,
                                        )
                                      else
                                        Text(
                                          '$inProductionCount',
                                          style: const TextStyle(
                                            fontSize: 28,
                                            fontWeight: FontWeight.w900,
                                            color: Color(0xFFF3F4F6),
                                            height: 1.0,
                                          ),
                                        ),
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: AppTheme.softSurface,
                                          borderRadius:
                                              AppTheme.componentCorners,
                                          border: Border.all(
                                            color: AppTheme.softSurface,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons
                                              .precision_manufacturing_outlined,
                                          color: Color(0xFFF3F4F6),
                                          size: 18,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Active Orders Section Header
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      16,
                      AppTheme.pageHorizontalPadding,
                      8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ACTIVE ORDERS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.muted,
                            letterSpacing: 0.5,
                          ),
                        ),
                        Text(
                          _sort.label,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.muted,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Orders List / Grid
                  Expanded(
                    child:
                        poProvider.isLoadingPurchaseOrders && allOrders.isEmpty
                        ? const SkeletonRows()
                        : RefreshIndicator(
                            onRefresh: _refreshData,
                            color: Color(0xFFF3F4F6),
                            child: filteredOrders.isEmpty
                                ? ListView(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    children: [
                                      SizedBox(
                                        height:
                                            MediaQuery.of(context).size.height *
                                            0.35,
                                        child: Center(
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Container(
                                                width: 48,
                                                height: 48,
                                                decoration: BoxDecoration(
                                                  color: AppTheme.softSurface,
                                                  borderRadius:
                                                      AppTheme.componentCorners,
                                                ),
                                                child: const Icon(
                                                  Icons.receipt_long_outlined,
                                                  size: 24,
                                                  color: AppTheme.muted,
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Text(
                                                _searchQuery.isNotEmpty
                                                    ? 'No purchase orders match "$_searchQuery"'
                                                    : 'No purchase orders found',
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppTheme.ink,
                                                ),
                                              ),
                                              if (canCreatePo) ...[
                                                const SizedBox(height: 4),
                                                const Text(
                                                  'Tap "+ Create PO" below to register an order.',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        AppTheme.secondaryInk,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  )
                                : Column(
                                    children: [
                                      _buildDrivePoTableHeader(isWide: isWide),
                                      const Divider(
                                        height: 1,
                                        thickness: 1,
                                        color: AppTheme.workspaceBorder,
                                      ),
                                      Expanded(
                                        child: ListView.separated(
                                          padding: const EdgeInsets.only(
                                            bottom: 96,
                                          ),
                                          physics:
                                              const AlwaysScrollableScrollPhysics(),
                                          itemCount: filteredOrders.length + 1,
                                          separatorBuilder: (_, _) =>
                                              const Divider(
                                                height: 1,
                                                thickness: 1,
                                                color: AppTheme.softSurface,
                                              ),
                                          itemBuilder: (context, idx) {
                                            if (idx == filteredOrders.length) {
                                              return const AppFooter(
                                                topPadding: 16,
                                                bottomPadding: 24,
                                              );
                                            }
                                            final po = filteredOrders[idx];
                                            return _buildDriveRowPo(
                                              context,
                                              po,
                                              isWide: isWide,
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
                  ),
                ],
              ),
            ),
          ),
      floatingActionButtonLocation: split
          ? FloatingActionButtonLocation.startFloat
          : null,
      floatingActionButton: canCreatePo
          ? FloatingActionButton.extended(
              backgroundColor: AppTheme.primaryActionGreen,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: AppTheme.componentCorners,
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text(
                'Create PO',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              onPressed: () {
                if (split) {
                  setState(() => _creatingPo = true);
                  return;
                }
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CreatePurchaseOrderScreen(),
                  ),
                );
              },
            )
          : null,
    );
  }

  Widget _splitOrders(
    List<PurchaseOrderModel> orders,
    PurchaseOrderModel? selected,
    bool isAdmin,
    bool loading,
    bool isSupervisor,
  ) {
    return OrderSplitView(
      orders: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Purchase orders',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
                Text(
                  '${orders.length}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.secondaryInk,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: _buildSearchControls(isSupervisor, dark: true),
          ),
          const Divider(height: 1),
          Expanded(
            child: loading
                ? const SkeletonRows()
                : RefreshIndicator(
                    onRefresh: _refreshData,
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 78),
                      itemCount: orders.isEmpty ? 1 : orders.length,
                      itemBuilder: (context, index) {
                        if (orders.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No purchase orders match your filters.',
                            ),
                          );
                        }
                        final order = orders[index];
                        final active =
                            order.poId == selected?.poId && !_creatingPo;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: ListTile(
                            selected: active,
                            selectedTileColor: AppTheme.brandGreenBg,
                            selectedColor: AppTheme.brandGreen,
                            shape: RoundedRectangleBorder(
                              borderRadius: AppTheme.componentCorners,
                              side: BorderSide(
                                color: active
                                    ? AppTheme.brandGreenBorder
                                    : Colors.transparent,
                              ),
                            ),
                            minLeadingWidth: 22,
                            horizontalTitleGap: 8,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            leading: Icon(
                              Icons.receipt_long_outlined,
                              size: 21,
                              color: active
                                  ? AppTheme.brandGreen
                                  : AppTheme.secondaryInk,
                            ),
                            title: Text(
                              order.poNumber,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.ink,
                              ),
                            ),
                            isThreeLine: true,
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${order.customerName} · ${order.status.replaceAll('_', ' ').toLowerCase()}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.secondaryInk,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Order date: ${DateFormat.yMMMd().format(order.poDate.toLocal())}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.secondaryInk,
                                  ),
                                ),
                              ],
                            ),
                            onTap: () {
                              setState(() => _creatingPo = false);
                              _selectOrder(order.poId);
                            },
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
      detail: _creatingPo
          ? CreatePurchaseOrderScreen(
              onClose: () => setState(() => _creatingPo = false),
            )
          : selected == null
          ? null
          : PurchaseOrderDetailScreen(
              key: ValueKey(selected.poId),
              poId: selected.poId,
              embedded: true,
              editInPane: true,
            ),
    );
  }

  Widget _buildSearchControls(bool isSupervisor, {bool dark = false}) =>
      PoSearchControls(
        search: _buildSearchBar(dark: dark),
        stage: _selectedStatus,
        sort: _sort,
        showDraft: !isSupervisor,
        onStageChanged: (value) => setState(() => _selectedStatus = value),
        onSortChanged: (value) => setState(() => _sort = value),
      );

  Widget _buildSearchBar({bool dark = false}) {
    return CpmsSearchBar(
      controller: _searchController,
      hintText: dark ? 'Search POs' : 'Search PO number or customer...',
      dark: dark,
      onChanged: (val) {
        setState(() {
          _searchQuery = val.trim();
        });
      },
      onClear: () {
        _searchController.clear();
        setState(() {
          _searchQuery = '';
        });
      },
    );
  }

  Widget _buildDrivePoTableHeader({required bool isWide}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 20 : 12, vertical: 10),
      color: AppTheme.softSurface,
      child: Row(
        children: [
          // Order / Name Header
          Expanded(
            flex: isWide ? 4 : 5,
            child: Row(
              children: const [
                Text(
                  'Order',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.secondaryInk,
                    letterSpacing: 0.2,
                  ),
                ),
                SizedBox(width: 4),
                Icon(
                  Icons.arrow_downward,
                  size: 13,
                  color: AppTheme.secondaryInk,
                ),
              ],
            ),
          ),
          if (isWide) ...[
            // Owner Header
            const SizedBox(
              width: 100,
              child: Text(
                'Owner',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondaryInk,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            // Status Header
            const SizedBox(
              width: 130,
              child: Text(
                'Status',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondaryInk,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            // Cartons Header
            const SizedBox(
              width: 90,
              child: Text(
                'Cartons',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondaryInk,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
          // Date Header
          SizedBox(
            width: isWide ? 110 : 90,
            child: Text(
              'Date',
              textAlign: isWide ? TextAlign.left : TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.secondaryInk,
                letterSpacing: 0.2,
              ),
            ),
          ),
          // Actions spacer
          const SizedBox(
            width: 36,
            child: Icon(Icons.more_vert, size: 16, color: Colors.transparent),
          ),
        ],
      ),
    );
  }

  Widget _buildDriveRowPo(
    BuildContext context,
    PurchaseOrderModel po, {
    required bool isWide,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        hoverColor: AppTheme.softSurface,
        splashColor: AppTheme.workspaceBorder,
        onTap: () {
          if (widget.embedded) {
            _selectOrder(po.poId);
            return;
          }
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PurchaseOrderDetailScreen(poId: po.poId),
            ),
          );
        },
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 20 : 12,
            vertical: 11,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Leading: Icon + PO number & Customer
              Expanded(
                flex: isWide ? 4 : 5,
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: AppTheme.componentCorners,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.description_outlined,
                        size: 18,
                        color: AppTheme.secondaryInk,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            po.poNumber,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  po.customerName.isNotEmpty
                                      ? po.customerName
                                      : 'No Customer Assigned',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w400,
                                    color: AppTheme.secondaryInk,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (po.totalCompletedCartons > 0 ||
                                  po.totalPackedCartons > 0 ||
                                  po.totalShippedCartons > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.softSurface,
                                    borderRadius: AppTheme.componentCorners,
                                    border: Border.all(
                                      color: AppTheme.workspaceBorder,
                                    ),
                                  ),
                                  child: Text(
                                    '${po.totalCompletedCartons}/${po.totalCartons} done',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (isWide) ...[
                // Owner Column (Google Drive style)
                SizedBox(
                  width: 100,
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: Color(0xFF394653),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.person,
                          size: 13,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'me',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),

                // Status Column
                SizedBox(
                  width: 130,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _getStatusBg(po.status),
                          borderRadius: AppTheme.componentCorners,
                        ),
                        child: Text(
                          po.status.replaceAll('_', ' ').toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _getStatusTextColor(po.status),
                            letterSpacing: 0.3,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                // Cartons Column
                SizedBox(
                  width: 90,
                  child: Text(
                    '${po.totalCartons} ctns',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.ink,
                    ),
                  ),
                ),
              ],

              // Date Column
              SizedBox(
                width: isWide ? 110 : 90,
                child: Text(
                  _dateFormat.format(po.poDate),
                  textAlign: isWide ? TextAlign.left : TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.secondaryInk,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Actions Icon
              SizedBox(
                width: 36,
                child: IconButton(
                  icon: const Icon(
                    Icons.more_vert,
                    size: 18,
                    color: AppTheme.secondaryInk,
                  ),
                  splashRadius: 18,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            PurchaseOrderDetailScreen(poId: po.poId),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
