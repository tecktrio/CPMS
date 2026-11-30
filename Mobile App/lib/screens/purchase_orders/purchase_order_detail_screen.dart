import 'purchase_order_panels.dart';
import '../../widgets/cpms_page_route.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/constants/permissions.dart';
import '../../providers/department_provider.dart';
import '../../providers/production_provider.dart';
import '../../providers/purchase_order_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../services/purchase_order_export_service.dart';
import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_page_title.dart';
import 'create_purchase_order_screen.dart';
import 'purchase_order_export_screen.dart';

class PurchaseOrderDetailScreen extends StatefulWidget {
  final String poId;

  const PurchaseOrderDetailScreen({
    super.key,
    required this.poId,
    this.embedded = false,
    this.editInPane = false,
  });

  final bool embedded;
  final bool editInPane;

  @override
  State<PurchaseOrderDetailScreen> createState() =>
      _PurchaseOrderDetailScreenState();
}

class _PurchaseOrderDetailScreenState extends State<PurchaseOrderDetailScreen> {
  bool _editing = false;

  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DepartmentProvider>().loadTenantUsers();
      context.read<ProductionProvider>().loadAssignmentsByPo(widget.poId);
    });
  }

  bool _deleting = false;
  bool _movingToDraft = false;

  Future<void> _moveToDraft(PurchaseOrderModel order) async {
    if (_movingToDraft || order.status.toUpperCase() == 'DRAFT') return;
    final confirmed = await openCpmsPage<bool>(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: const Text('Move purchase order to draft?'),
        content: Text('Moving ${order.poNumber} to draft removes it from operational workspaces.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Move to draft'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _movingToDraft) return;
    setState(() => _movingToDraft = true);
    final provider = context.read<PurchaseOrderProvider>();
    final saved = await provider.updatePurchaseOrder(poId: order.poId, status: 'DRAFT');
    if (!mounted) return;
    setState(() => _movingToDraft = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved
          ? 'Purchase order moved to draft'
          : provider.errorMessage ?? 'Could not move the purchase order to draft.')),
    );
  }

  Future<void> _handleDelete(PurchaseOrderModel po) async {
    if (_deleting || po.status.toUpperCase() != 'DRAFT') return;
    final confirm = await openCpmsPage<bool>(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: const Text(
          'Delete Purchase Order',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: Color(0xFF0F172A)),
        ),
        content: Text(
          'Are you sure you want to delete PO "${po.poNumber}"? This action cannot be undone.',
          style: const TextStyle(color: Color(0xFF475569), fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted || _deleting) return;
    setState(() => _deleting = true);

    final success = await context
        .read<PurchaseOrderProvider>()
        .deletePurchaseOrder(po.poId);

    if (!mounted) return;
    setState(() => _deleting = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Purchase order deleted successfully'),
          backgroundColor: Color(0xFF0F172A),
        ),
      );
      if (!widget.embedded) Navigator.pop(context);
    } else {
      final err = context.read<PurchaseOrderProvider>().errorMessage;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err ?? 'Failed to delete purchase order'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    }
  }

  bool _confirming = false;

  Future<void> _confirmOrder(PurchaseOrderModel order) async {
    if (_confirming) return;
    setState(() => _confirming = true);
    final provider = context.read<PurchaseOrderProvider>();
    final saved = await provider.updatePurchaseOrder(
      poId: order.poId,
      status: 'CONFIRMED',
    );
    if (!mounted) return;
    setState(() => _confirming = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Purchase order confirmed'
              : provider.errorMessage ??
                    'The purchase order could not be confirmed.',
        ),
      ),
    );
  }

  Future<void> _showStatusUpdate(
    PurchaseOrderModel order,
    PurchaseOrderProvider provider,
  ) async {
    final statuses = {
      'DRAFT': 'Draft',
      'CONFIRMED': 'Confirmed',
      'IN_PRODUCTION': 'In production',
      'SHIPPED': 'Shipped',
      'DELIVERED': 'Delivered',
      'CANCELLED': 'Cancelled',
    };
    var selected = order.status.toUpperCase();
    if (!statuses.containsKey(selected)) statuses[selected] = order.status;
    final initial = selected;
    var saving = false;
    String? error;

    await openCpmsPage<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => PopScope(
          canPop: !saving,
          child: CpmsFormPage(
            icon: Icons.swap_horiz_rounded,
            title: const Text('Update order status'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(order.poNumber, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: initial,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Order status'),
                  items: [
                    for (final status in statuses.entries)
                      DropdownMenuItem(value: status.key, child: Text(status.value)),
                  ],
                  onChanged: saving ? null : (value) {
                    if (value == null) return;
                    setDialogState(() {
                      selected = value;
                      error = null;
                    });
                  },
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving || selected == initial ? null : () async {
                  setDialogState(() => saving = true);
                  final saved = await provider.updatePurchaseOrder(
                    poId: order.poId,
                    status: selected,
                  );
                  if (!dialogContext.mounted) return;
                  if (saved) {
                    Navigator.pop(dialogContext);
                  } else {
                    setDialogState(() {
                      saving = false;
                      error = provider.errorMessage ?? 'The order status could not be updated.';
                    });
                  }
                },
                child: Text(saving ? 'Saving…' : 'Save status'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _getStatusBg(String status) {
    switch (status.toUpperCase()) {
      case 'CONFIRMED':
        return const Color(0xFFF0FDF4);
      case 'IN_PRODUCTION':
        return const Color(0xFFFFFBEB);
      case 'SHIPPED':
        return const Color(0xFFEFF6FF);
      case 'DELIVERED':
        return const Color(0xFFECFDF5);
      case 'CANCELLED':
        return const Color(0xFFFEF2F2);
      case 'DRAFT':
      default:
        return const Color(0xFFF8FAFC);
    }
  }

  Color _getStatusBorder(String status) {
    switch (status.toUpperCase()) {
      case 'CONFIRMED':
        return const Color(0xFFBBF7D0);
      case 'IN_PRODUCTION':
        return const Color(0xFFFDE68A);
      case 'SHIPPED':
        return const Color(0xFFBFDBFE);
      case 'DELIVERED':
        return const Color(0xFFA7F3D0);
      case 'CANCELLED':
        return const Color(0xFFFECACA);
      case 'DRAFT':
      default:
        return const Color(0xFFE2E8F0);
    }
  }

  Color _getStatusTextColor(String status) {
    switch (status.toUpperCase()) {
      case 'CONFIRMED':
        return const Color(0xFF16A34A);
      case 'IN_PRODUCTION':
        return const Color(0xFFD97706);
      case 'SHIPPED':
        return const Color(0xFF2563EB);
      case 'DELIVERED':
        return const Color(0xFF059669);
      case 'CANCELLED':
        return const Color(0xFFDC2626);
      case 'DRAFT':
      default:
        return const Color(0xFF64748B);
    }
  }

  @override
  Widget build(BuildContext context) {
    final poProvider = context.watch<PurchaseOrderProvider>();
    final poList = poProvider.purchaseOrders;
    final tenant = context.watch<TenantProvider>();
    final poIndex = poList.indexWhere((order) =>
        order.poId == widget.poId &&
        order.tenantId == tenant.activeTenant?.tenantId &&
        (!tenant.isUserInSupervisorDepartment || order.wasConfirmed));

    if (poIndex < 0) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          primary: !widget.embedded,
          automaticallyImplyLeading: !widget.embedded,
          backgroundColor: Colors.white,
          elevation: 0,
          leading: widget.embedded
              ? null
              : IconButton(
                  icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
                  onPressed: () => Navigator.pop(context),
                ),
          title: const Text('Purchase Order', style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w800)),
        ),
        body: RefreshIndicator(
          color: const Color(0xFF0F172A),
          onRefresh: () async {
            await poProvider.loadPurchaseOrders();
          },
          child: const Center(
            child: SingleChildScrollView(
              physics: AlwaysScrollableScrollPhysics(),
              child: Text(
                'Purchase Order not found',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 15),
              ),
            ),
          ),
        ),
      );
    }

    final po = poList[poIndex];
    final isAdmin = tenant.isTenantAdmin;
    final department = tenant.selectedDepartmentName?.trim().toLowerCase();
    final sales = !isAdmin && department == 'sales';
    final hasOperationalPoManagement = !isAdmin && const {'export', 'exports', 'exporting team', 'production manager', 'production managers'}.contains(department);
    final compactSalesToolbar = sales && !widget.embedded && MediaQuery.sizeOf(context).width < 540;
    final canUpdatePo = isAdmin || tenant.hasPermission(AppPermissions.poUpdate);
    final draft = po.status.toUpperCase() == 'DRAFT';
    final canMoveToDraft = (sales || hasOperationalPoManagement) && canUpdatePo && !draft;
    final canDeletePo = draft && (isAdmin ||
        tenant.hasPermission(AppPermissions.poDelete) ||
        tenant.hasPermission(AppPermissions.poDeleteDraft));

    if (widget.editInPane && _editing && canUpdatePo) {
      return CreatePurchaseOrderScreen(
        existingPo: po,
        onClose: () => setState(() => _editing = false),
      );
    }

    final exportAction = FilledButton.icon(
      onPressed: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => PurchaseOrderExportScreen(po: po),
          ),
        );
      },
      icon: const Icon(Icons.file_upload_outlined, size: 16),
      label: const Text('Export', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
      style: FilledButton.styleFrom(
        backgroundColor: const Color(0xFF0F172A),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
      ),
    );
    final deleteAction = OutlinedButton.icon(
      onPressed: _deleting ? null : () => _handleDelete(po),
      icon: const Icon(Icons.delete_outline, size: 16, color: Color(0xFFDC2626)),
      label: const Text('Delete PO', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w700, fontSize: 13)),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Color(0xFFFECACA)),
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
    final lifecycleAction = canMoveToDraft
        ? OutlinedButton.icon(
            onPressed: _movingToDraft ? null : () => _moveToDraft(po),
            icon: const Icon(Icons.undo_rounded, size: 18),
            label: const Text('Move to draft'),
          )
        : canDeletePo && (sales || hasOperationalPoManagement)
        ? deleteAction
        : null;
    final editAction = OutlinedButton.icon(
      onPressed: () async {
        if (widget.editInPane) {
          setState(() => _editing = true);
          return;
        }
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CreatePurchaseOrderScreen(existingPo: po),
          ),
        );
      },
      icon: const Icon(Icons.edit_outlined, size: 16, color: Color(0xFF0F172A)),
      label: const Text('Edit Purchase Order', style: TextStyle(color: Color(0xFF0F172A), fontWeight: FontWeight.w700, fontSize: 13)),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: Color(0xFFE2E8F0)),
        backgroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );

    return Scaffold(
      backgroundColor: sales ? Colors.white : const Color(0xFFF8FAFC),
      appBar: AppBar(
        primary: !widget.embedded,
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: widget.embedded
            ? null
            : IconButton(
                icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A), size: 22),
                onPressed: () => Navigator.pop(context),
              ),
        title: const CpmsPageTitle(
          'Purchase order',
          icon: Icons.receipt_long_outlined,
        ),
        actions: [
          if (widget.embedded || sales) ...[
            if (compactSalesToolbar) ...[
              IconButton(
                tooltip: 'Export',
                onPressed: exportAction.onPressed,
                icon: const Icon(Icons.file_upload_outlined),
              ),
              if (canUpdatePo)
                IconButton(
                  tooltip: 'Edit Purchase Order',
                  onPressed: editAction.onPressed,
                  icon: const Icon(Icons.edit_outlined),
                ),
            ] else ...[
              exportAction,
              if (canUpdatePo) editAction,
              if (canDeletePo && !sales && !hasOperationalPoManagement) deleteAction,
            ],
          ],
          IconButton(
            icon: const Icon(Icons.refresh, color: Color(0xFF0F172A), size: 20),
            tooltip: 'Refresh',
            onPressed: () {
              poProvider.loadPurchaseOrders();
            },
          ),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: Color(0xFFE2E8F0)),
        ),
      ),
      body: sales
          ? _salesOrderDetail(po, poProvider, canUpdatePo, lifecycleAction)
          : RefreshIndicator(
        color: const Color(0xFF0F172A),
        onRefresh: () async {
          await poProvider.loadPurchaseOrders();
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. TOP PO HERO CARD
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          po.poNumber,
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (po.customerName.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(po.customerName, style: Theme.of(context).textTheme.bodyMedium),
                        ],
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (!widget.embedded) exportAction,
                            if (lifecycleAction != null) lifecycleAction,
                            if (!isAdmin &&
                                canUpdatePo &&
                                po.status.toUpperCase() == 'DRAFT')
                              FilledButton.icon(
                                onPressed: _confirming
                                    ? null
                                    : () => _confirmOrder(po),
                                icon: const Icon(Icons.check, size: 18),
                                label: Text(
                                  _confirming ? 'Confirming…' : 'Confirm PO',
                                ),
                              ),
                            InkWell(
                              onTap: isAdmin
                                  ? () => _showStatusUpdate(po, poProvider)
                                  : null,
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: _getStatusBg(po.status),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _getStatusBorder(po.status)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(
                                        color: _getStatusTextColor(po.status),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      po.status.replaceAll('_', ' ').toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: _getStatusTextColor(po.status),
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                    if (isAdmin) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        Icons.edit_outlined,
                                        size: 15,
                                        color: _getStatusTextColor(po.status),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Bottom Row inside Top Card: Dates & Counts Strip
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 16,
                          runSpacing: 10,
                          children: [
                            // PO Date
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 6),
                                const Text('PO Date: ', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                Text(
                                  _dateFormat.format(po.poDate),
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                ),
                              ],
                            ),

                            Container(width: 1, height: 14, color: const Color(0xFFE2E8F0)),

                            // Shipping Date
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 6),
                                const Text('Shipping Date: ', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                Text(
                                  po.expectedShippingDate != null
                                      ? _dateFormat.format(po.expectedShippingDate!)
                                      : 'Not set',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: po.expectedShippingDate != null ? const Color(0xFF0F172A) : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),

                            Container(width: 1, height: 14, color: const Color(0xFFE2E8F0)),

                            // Total Items
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.description_outlined, size: 14, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 6),
                                const Text('Total Items: ', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                Text(
                                  '${po.items.length}',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                ),
                              ],
                            ),

                            Container(width: 1, height: 14, color: const Color(0xFFE2E8F0)),

                            // Total Cartons
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.inventory_2_outlined, size: 14, color: Color(0xFF94A3B8)),
                                const SizedBox(width: 6),
                                const Text('Total Cartons: ', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                                Text(
                                  '${po.totalCartons}',
                                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 2. PRODUCTION & FULFILLMENT STATUS CARD
                  _buildProductionWorkflowCard(po),

                  const SizedBox(height: 24),

                  // 3. SECTION: ITEMS & CARTON SPECIFICATION
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'ITEMS & CARTON SPECIFICATION',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF475569),
                          letterSpacing: 0.5,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${po.items.length} ${po.items.length == 1 ? 'item' : 'items'}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 10),

                  // Items Table
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        // Black Table Header
                        Container(
                          color: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: const Row(
                            children: [
                              SizedBox(
                                width: 36,
                                child: Text(
                                  'SL.',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white),
                                ),
                              ),
                              Expanded(
                                flex: 6,
                                child: Text(
                                  'ITEMS',
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'PKT / CTN BOX',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'CTNS',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Table rows
                        if (po.items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(
                              child: Text(
                                'No items configured in this purchase order.',
                                style: TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                              ),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: po.items.length,
                            separatorBuilder: (_, _) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                            itemBuilder: (context, idx) {
                              final item = po.items[idx];
                              final itemDescription = item.specification.isNotEmpty
                                  ? item.specification
                                  : PurchaseOrderExportService.formatQtyPerPacketShort(
                                      item.quantityPerPacket,
                                      item.unit,
                                    );
                              return Container(
                                color: Colors.white,
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 36,
                                      child: Text(
                                        '${idx + 1}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 6,
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.itemName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 13.5,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          if (itemDescription.isNotEmpty)
                                            Text(
                                              '$itemDescription per packet',
                                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                            ),
                                          if (item.cartonSplits.isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            _CartonBreakdownTable(item: item),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        item.cartonSplits.isEmpty ? '${item.packetPerCarton}' : '',
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        '${item.cartons}',
                                        textAlign: TextAlign.right,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),

                        // Table Footer showing TOTAL CARTONS
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                          ),
                          child: Row(
                            children: [
                              const SizedBox(width: 36),
                              const Expanded(
                                flex: 6,
                                child: Text(
                                  'TOTAL CARTONS',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12.5,
                                    color: Color(0xFF0F172A),
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '${po.totalPackets} pkts',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '${po.totalCartons}',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 4. BOTTOM ACTION BUTTONS
                  if (!widget.embedded) Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (canDeletePo && !hasOperationalPoManagement) deleteAction,
                      if (canDeletePo && !hasOperationalPoManagement && canUpdatePo) const SizedBox(width: 12),
                      if (canUpdatePo) editAction,
                    ],
                  ),

                  const SizedBox(height: 32),

                  // 5. COPYRIGHT FOOTER
                  const Center(
                    child: Text(
                      'Developed by Bigburry Hypersystems',
                      style: TextStyle(
                        fontSize: 11,
                        color: Color(0xFF94A3B8),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _salesOrderDetail(
    PurchaseOrderModel po,
    PurchaseOrderProvider provider,
    bool canUpdate,
    Widget? lifecycleAction,
  ) {
    final metrics = [
      (_dateFormat.format(po.poDate), 'PO Date', Icons.calendar_today_outlined),
      (
        po.expectedShippingDate == null
            ? 'Not set'
            : _dateFormat.format(po.expectedShippingDate!),
        'Shipping Date',
        Icons.event_outlined,
      ),
      ('${po.items.length}', 'Total Items', Icons.description_outlined),
      ('${po.totalCartons}', 'Total Cartons', Icons.inventory_2_outlined),
    ];
    return RefreshIndicator(
      onRefresh: provider.loadPurchaseOrders,
      child: ListView(
        key: PageStorageKey(('sales-po', po.poId)),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
        children: [
          purchaseOrderPanel(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            po.poNumber,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: Color(0xff0f172a),
                            ),
                          ),
                          if (po.customerName.isNotEmpty)
                            Text(
                              po.customerName,
                              style: const TextStyle(color: Color(0xff566a85)),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    _salesStatus(po.status),
                  ],
                ),
                if (lifecycleAction != null ||
                    (canUpdate && po.status.toUpperCase() == 'DRAFT')) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (canUpdate && po.status.toUpperCase() == 'DRAFT')
                        FilledButton.icon(
                          onPressed: _confirming ? null : () => _confirmOrder(po),
                          icon: const Icon(Icons.check, size: 18),
                          label: Text(_confirming ? 'Confirming…' : 'Confirm PO'),
                        ),
                      if (lifecycleAction != null) lifecycleAction,
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                const Divider(color: Color(0xffedf1f5)),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final columns = constraints.maxWidth >= 640 ? 4 : 2;
                    return Wrap(
                      runSpacing: 14,
                      children: [
                        for (final (value, label, icon) in metrics)
                          SizedBox(
                            width: constraints.maxWidth / columns,
                            child: _salesMetric(value, label, icon),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          purchaseOrderPanel(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: purchaseOrderPipeline([
              PurchaseOrderStage(
                'PRODUCTION',
                po.totalCompletedCartons,
                po.totalCartons,
              ),
              PurchaseOrderStage(
                'QA',
                po.items
                    .where((item) => item.qaCheckedAt != null || item.qcPassed)
                    .length,
                po.items.length,
              ),
              PurchaseOrderStage('PACKING', po.totalPackedCartons, po.totalCartons),
              PurchaseOrderStage('EXPORT', po.totalShippedCartons, po.totalCartons),
            ]),
          ),
          const SizedBox(height: 28),
          const Text(
            'ORDER ITEMS',
            style: TextStyle(
              color: Color(0xff566a85),
              fontSize: 11,
              letterSpacing: .75,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          if (po.items.isEmpty) const Text('No items on this purchase order.'),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 680 ? 2 : 1;
              const gap = 14.0;
              final width =
                  (constraints.maxWidth - (columns - 1) * gap) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final item in po.items)
                    SizedBox(
                      width: width,
                      child: _SalesItemCard(
                        key: ValueKey((po.poId, item.itemId)),
                        item: item,
                      ),
                    ),
                ],
              );
            },
          ),
          if (po.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 24),
            purchaseOrderPanel(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Order notes',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(po.notes),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _salesStatus(String status) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: _getStatusBg(status),
      border: Border.all(color: _getStatusBorder(status)),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.circle, size: 6, color: _getStatusTextColor(status)),
        const SizedBox(width: 6),
        Text(
          status.replaceAll('_', ' ').toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: _getStatusTextColor(status),
          ),
        ),
      ],
    ),
  );

  Widget _salesMetric(String value, String label, IconData icon) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: Color(0xff0f172a),
        ),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          Icon(icon, size: 13, color: const Color(0xff8295af)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12, color: Color(0xff566a85)),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _buildProductionWorkflowCard(PurchaseOrderModel po) {
    final producedRatio = po.totalCartons > 0 ? (po.totalCompletedCartons / po.totalCartons).clamp(0.0, 1.0) : 0.0;
    final packedRatio = po.totalCartons > 0 ? (po.totalPackedCartons / po.totalCartons).clamp(0.0, 1.0) : 0.0;
    final shippedRatio = po.totalCartons > 0 ? (po.totalShippedCartons / po.totalCartons).clamp(0.0, 1.0) : 0.0;
    final qcRatio = po.items.isNotEmpty ? (po.totalQcPassedItems / po.items.length).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: const [
              Icon(Icons.sync, size: 18, color: Color(0xFF6366F1)),
              SizedBox(width: 8),
              Text(
                'PRODUCTION & FULFILLMENT STATUS',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF475569),
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 650;
              if (isWide) {
                return Row(
                  children: [
                    Expanded(
                      child: _buildStageCard(
                        title: '1. Production',
                        progressText: '${po.totalCompletedCartons}/${po.totalCartons} ctns',
                        ratio: producedRatio,
                        badgeColor: const Color(0xFF16A34A),
                        badgeBg: const Color(0xFFF0FDF4),
                        badgeBorder: const Color(0xFFDCFCE7),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStageCard(
                        title: '2. QC Inspection',
                        progressText: '${po.totalQcPassedItems}/${po.items.length} items',
                        ratio: qcRatio,
                        badgeColor: const Color(0xFF16A34A),
                        badgeBg: const Color(0xFFF0FDF4),
                        badgeBorder: const Color(0xFFDCFCE7),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStageCard(
                        title: '3. Packing',
                        progressText: '${po.totalPackedCartons}/${po.totalCartons} ctns',
                        ratio: packedRatio,
                        badgeColor: const Color(0xFF2563EB),
                        badgeBg: const Color(0xFFEFF6FF),
                        badgeBorder: const Color(0xFFDBEAFE),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildStageCard(
                        title: '4. Shipping',
                        progressText: '${po.totalShippedCartons}/${po.totalCartons} ctns',
                        ratio: shippedRatio,
                        badgeColor: const Color(0xFF2563EB),
                        badgeBg: const Color(0xFFEFF6FF),
                        badgeBorder: const Color(0xFFDBEAFE),
                      ),
                    ),
                  ],
                );
              } else {
                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildStageCard(
                            title: '1. Production',
                            progressText: '${po.totalCompletedCartons}/${po.totalCartons} ctns',
                            ratio: producedRatio,
                            badgeColor: const Color(0xFF16A34A),
                            badgeBg: const Color(0xFFF0FDF4),
                            badgeBorder: const Color(0xFFDCFCE7),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildStageCard(
                            title: '2. QC Inspection',
                            progressText: '${po.totalQcPassedItems}/${po.items.length} items',
                            ratio: qcRatio,
                            badgeColor: const Color(0xFF16A34A),
                            badgeBg: const Color(0xFFF0FDF4),
                            badgeBorder: const Color(0xFFDCFCE7),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: _buildStageCard(
                            title: '3. Packing',
                            progressText: '${po.totalPackedCartons}/${po.totalCartons} ctns',
                            ratio: packedRatio,
                            badgeColor: const Color(0xFF2563EB),
                            badgeBg: const Color(0xFFEFF6FF),
                            badgeBorder: const Color(0xFFDBEAFE),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _buildStageCard(
                            title: '4. Shipping',
                            progressText: '${po.totalShippedCartons}/${po.totalCartons} ctns',
                            ratio: shippedRatio,
                            badgeColor: const Color(0xFF2563EB),
                            badgeBg: const Color(0xFFEFF6FF),
                            badgeBorder: const Color(0xFFDBEAFE),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStageCard({
    required String title,
    required String progressText,
    required double ratio,
    required Color badgeColor,
    required Color badgeBg,
    required Color badgeBorder,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: badgeBorder),
                ),
                child: Text(
                  progressText,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 4,
              backgroundColor: const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(badgeColor),
            ),
          ),
        ],
      ),
    );
  }
}


class _SalesItemCard extends StatefulWidget {
  const _SalesItemCard({required super.key, required this.item});

  final PurchaseOrderItemModel item;

  @override
  State<_SalesItemCard> createState() => _SalesItemCardState();
}

class _SalesItemCardState extends State<_SalesItemCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final quantity = NumberFormat('0.##').format(item.quantityPerPacket);
    return purchaseOrderPanel(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.itemName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xff0f172a),
                        ),
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_more : Icons.chevron_right,
                      size: 17,
                      color: const Color(0xff8295af),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$quantity ${item.unit.isEmpty ? 'unit' : item.unit} per packet'
                      .toUpperCase(),
                  style: const TextStyle(
                    color: Color(0xff657990),
                    fontSize: 11,
                    letterSpacing: .4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(color: Color(0xffedf1f5)),
          const SizedBox(height: 4),
          purchaseOrderItemMetric('PACKETS', item.totalPackets),
          if (item.cartonSplits.isNotEmpty) ...[
            const SizedBox(height: 8),
            _CartonBreakdownTable(item: item),
          ],
          if (_expanded && item.specification.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(item.specification),
          ],
          const SizedBox(height: 8),
          const Divider(color: Color(0xffedf1f5)),
          const SizedBox(height: 4),
          purchaseOrderPipeline([
            PurchaseOrderStage('PRODUCTION', item.completedCartons, item.cartons),
            PurchaseOrderStage(
              'QA',
              item.qaCheckedAt != null || item.qcPassed ? 1 : 0,
              1,
            ),
            PurchaseOrderStage('PACKING', item.packedCartons, item.cartons),
            PurchaseOrderStage('EXPORT', item.shippedCartons, item.cartons),
          ], compact: true),
        ],
      ),
    );
  }
}

class _CartonBreakdownTable extends StatelessWidget {
  const _CartonBreakdownTable({required this.item});

  final PurchaseOrderItemModel item;

  @override
  Widget build(BuildContext context) {
    final dividerColor = Theme.of(context).dividerColor;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Table(
          columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth()},
          border: TableBorder.all(color: dividerColor, borderRadius: BorderRadius.circular(4)),
          children: [
            TableRow(
              decoration: const BoxDecoration(color: Color(0xFFF1F5F9)),
              children: [_cell('Packets / carton', header: true), _cell('Cartons', header: true)],
            ),
            for (final group in item.cartonGroups)
              TableRow(
                children: [_cell('${group.packetsPerCarton}'), _cell('${group.cartons}')],
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(String text, {bool header = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: header ? FontWeight.w700 : FontWeight.w500),
    ),
  );
}
