import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../widgets/cpms_filter_menu.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../core/theme/app_theme.dart';
import 'carton_split_table.dart';
import 'purchase_order_stock_picker.dart';
import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_page_route.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../providers/inventory_provider.dart';
import '../../providers/purchase_order_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../services/purchase_order_export_service.dart';
import 'manage_customers_modal.dart';
import '../items/create_item_screen.dart';
import '../../widgets/app_footer.dart';

class CreatePurchaseOrderScreen extends StatefulWidget {
  final PurchaseOrderModel? existingPo;

  final VoidCallback? onClose;

  const CreatePurchaseOrderScreen({super.key, this.existingPo, this.onClose});

  @override
  State<CreatePurchaseOrderScreen> createState() =>
      _CreatePurchaseOrderScreenState();
}

class _CreatePurchaseOrderScreenState extends State<CreatePurchaseOrderScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _poNumberCtrl;
  late final TextEditingController _notesCtrl;

  late DateTime _poDate;
  DateTime? _expectedShippingDate;

  late String _status;

  CustomerModel? _selectedCustomer;
  final List<PurchaseOrderItemModel> _orderItems = [];

  bool _isSaving = false;

  // Inline Quick Add Items state
  ItemModel? _quickSelectedItem;
  List<PurchaseOrderCartonGroup> _quickCartonSplits = const [];
  final TextEditingController _quickItemSearchCtrl = TextEditingController();
  final TextEditingController _quickPktPerCtnCtrl = TextEditingController(
    text: '10',
  );
  final TextEditingController _quickCtnsCtrl = TextEditingController(
    text: '20',
  );
  final FocusNode _quickItemSearchFocusNode = FocusNode();
  final FocusNode _quickPktFocusNode = FocusNode();
  final FocusNode _quickCtnsFocusNode = FocusNode();
  bool _showItemSuggestions = false;
  String _itemSearchFilter = '';
  String _quickItemCategory = 'ALL';

  @override
  void initState() {
    super.initState();
    final po = widget.existingPo;

    _poNumberCtrl = TextEditingController(text: po?.poNumber ?? '');
    _notesCtrl = TextEditingController(text: po?.notes ?? '');
    _poDate = po?.poDate ?? DateTime.now();
    _expectedShippingDate = po?.expectedShippingDate;
    _status = po?.status ?? 'DRAFT';

    if (po != null) {
      _orderItems.addAll(po.items);
      _selectedCustomer = CustomerModel(
        customerId: po.customerId,
        tenantId: po.tenantId,
        customerName: po.customerName,
        address: po.customerAddress,
        contactDetails: po.customerContact,
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final poProv = context.read<PurchaseOrderProvider>();
      final invProv = context.read<InventoryProvider>();

      invProv.loadItems();
      invProv.loadStoreRooms();
      await poProv.loadCustomers();

      if (po != null &&
          mounted &&
          _selectedCustomer?.customerId == po.customerId) {
        final match = poProv.customers.where(
          (c) => c.customerId == po.customerId,
        );
        if (match.isNotEmpty) {
          setState(() {
            _selectedCustomer = match.first;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _poNumberCtrl.dispose();
    _notesCtrl.dispose();
    _quickItemSearchCtrl.dispose();
    _quickPktPerCtnCtrl.dispose();
    _quickCtnsCtrl.dispose();
    _quickItemSearchFocusNode.dispose();
    _quickPktFocusNode.dispose();
    _quickCtnsFocusNode.dispose();
    super.dispose();
  }

  int get _totalCartons => _orderItems.fold(0, (sum, it) => sum + it.cartons);

  int get _totalPackets =>
      _orderItems.fold(0, (sum, it) => sum + it.totalPackets);

  Future<void> _selectPoDate() async {
    final picked = await openCpmsDatePage(
      context: context,
      initialDate: _poDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Colors.black,
            onPrimary: Colors.white,
            onSurface: Colors.black,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _poDate = picked);
    }
  }

  Future<void> _selectShippingDate() async {
    final initial =
        _expectedShippingDate ?? _poDate.add(const Duration(days: 14));
    final picked = await openCpmsDatePage(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: Colors.black,
            onPrimary: Colors.white,
            onSurface: Colors.black,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() => _expectedShippingDate = picked);
    }
  }

  void _showAddCustomerDialog() {
    final nameCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final contactCtrl = TextEditingController();
    final dialogFormKey = GlobalKey<FormState>();
    bool isCreating = false;

    openCpmsPage(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => CpmsFormPage(
          title: const Row(
            children: [
              Icon(Icons.business_outlined, size: 22, color: Colors.black),
              SizedBox(width: 8),
              Text(
                'Add New Customer',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ],
          ),
          content: Form(
            key: dialogFormKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CUSTOMER / CONSIGNEE NAME *',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: nameCtrl,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      hintText: 'e.g. KDM TRADING, MALTA',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted,
                      ),
                      filled: true,
                      fillColor: AppTheme.softSurface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppTheme.workspaceBorder,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'Customer name is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'ADDRESS (OPTIONAL)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: addressCtrl,
                    maxLines: 2,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Delivery or warehouse address...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted,
                      ),
                      filled: true,
                      fillColor: AppTheme.softSurface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppTheme.workspaceBorder,
                        ),
                      ),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'CONTACT DETAILS (OPTIONAL)',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: contactCtrl,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Phone number or email...',
                      hintStyle: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted,
                      ),
                      filled: true,
                      fillColor: AppTheme.softSurface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: const BorderSide(
                          color: AppTheme.workspaceBorder,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppTheme.secondaryInk),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.ink,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
              ),
              onPressed: isCreating
                  ? null
                  : () async {
                      if (!dialogFormKey.currentState!.validate()) return;
                      setDlgState(() => isCreating = true);
                      final poProv = context.read<PurchaseOrderProvider>();
                      final created = await poProv.createCustomer(
                        customerName: nameCtrl.text.trim(),
                        address: addressCtrl.text.trim(),
                        contactDetails: contactCtrl.text.trim(),
                      );
                      if (context.mounted) {
                        Navigator.pop(ctx);
                        if (created != null) {
                          setState(() => _selectedCustomer = created);
                        }
                      }
                    },
              child: isCreating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Save Customer',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCustomerPickerModal() {
    final searchCtrl = TextEditingController();
    String query = '';
    String searchField = 'all';

    openCpmsSelectionPage(
      context: context,
      title: 'Select customer',
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final customers = context.watch<PurchaseOrderProvider>().customers;
          final filtered = customers.where((c) {
            return [
              if (searchField != 'address') c.customerName,
              if (searchField != 'name') c.address,
            ].any((value) => value.toLowerCase().contains(query.toLowerCase()));
          }).toList();

          return SafeArea(
            child: Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Select Customer / Consignee',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: Colors.black,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: AppTheme.ink,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text(
                            'Add New',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                          onPressed: () {
                            Navigator.pop(ctx);
                            _showAddCustomerDialog();
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                    child: CpmsSearchBar(
                      controller: searchCtrl,
                      hintText: 'Search customers',
                      onChanged: (value) =>
                          setModalState(() => query = value.trim()),
                      filter: CpmsFilterMenu(
                        label: 'Filter customer search',
                        options: const {
                          'all': 'All fields',
                          'name': 'Name',
                          'address': 'Address',
                        },
                        value: searchField,
                        onChanged: (value) =>
                            setModalState(() => searchField = value),
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: AppTheme.softSurface),
                  Flexible(
                    child:
                        context
                            .watch<PurchaseOrderProvider>()
                            .isLoadingCustomers
                        ? const SkeletonRows()
                        : filtered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.business_outlined,
                                  size: 36,
                                  color: AppTheme.strongBorder,
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'No customers found',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.ink,
                                    foregroundColor: Colors.white,
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('Add This Customer'),
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _showAddCustomerDialog();
                                  },
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              color: AppTheme.softSurface,
                            ),
                            itemBuilder: (ctx, i) {
                              final c = filtered[i];
                              final isSelected =
                                  _selectedCustomer?.customerId == c.customerId;
                              return ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? AppTheme.ink
                                        : AppTheme.softSurface,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Icon(
                                    Icons.business,
                                    size: 18,
                                    color: isSelected
                                        ? Colors.white
                                        : AppTheme.secondaryInk,
                                  ),
                                ),
                                title: Text(
                                  c.customerName,
                                  style: TextStyle(
                                    fontWeight: isSelected
                                        ? FontWeight.w800
                                        : FontWeight.w600,
                                    fontSize: 14,
                                    color: Colors.black,
                                  ),
                                ),
                                subtitle: c.address.isNotEmpty
                                    ? Text(
                                        c.address,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.secondaryInk,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    : null,
                                trailing: isSelected
                                    ? const Icon(
                                        Icons.check_circle,
                                        color: Colors.black,
                                      )
                                    : null,
                                onTap: () {
                                  setState(() => _selectedCustomer = c);
                                  Navigator.pop(ctx);
                                },
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  List<PurchaseOrderRoomStock> _availableRoomStock(
    ItemModel item,
    List<StoreRoomModel> rooms, {
    PurchaseOrderItemModel? editing,
  }) {
    final saved =
        widget.existingPo?.items.where((line) => line.itemId == item.itemId) ??
        [];
    final pending = _orderItems.where(
      (line) => line.itemId == item.itemId && line != editing,
    );
    int selectedFrom(Iterable<PurchaseOrderItemModel> lines, String roomId) =>
        lines
            .expand((line) => line.stockAllocations)
            .where((entry) => entry.storeRoomId == roomId)
            .fold(0, (sum, entry) => sum + entry.packets);

    final result = <PurchaseOrderRoomStock>[];
    for (final room in rooms.where((room) => room.isActive)) {
      final available = room.items
          .where((slot) => slot.itemId == item.itemId)
          .fold<int>(0, (sum, slot) => sum + slot.quantity.floor());
      final packets =
          available +
          selectedFrom(saved, room.storeRoomId) -
          selectedFrom(pending, room.storeRoomId);
      if (packets > 0) {
        result.add((
          id: room.storeRoomId,
          name: room.roomName,
          packets: packets,
        ));
      }
    }
    return result;
  }

  int _cartonTotal(
    TextEditingController controller,
    List<PurchaseOrderCartonGroup> groups,
  ) => groups.isEmpty
      ? int.tryParse(controller.text.trim()) ?? 0
      : groups.fold<int>(0, (total, group) => total + group.cartons);

  int _packetsPerCarton(
    TextEditingController controller,
    List<PurchaseOrderCartonGroup> groups,
  ) => groups.isEmpty
      ? int.tryParse(controller.text.trim()) ?? 0
      : groups.first.packetsPerCarton;

  bool _validSplit(List<PurchaseOrderCartonGroup> splits) =>
      splits.every((group) => group.cartons > 0 && group.packetsPerCarton > 0);

  Future<List<PurchaseOrderStockAllocation>?> _pickStock(
    ItemModel item,
    int packetsPerCarton,
    int cartons, {
    PurchaseOrderItemModel? editing,
    required List<PurchaseOrderCartonGroup> splits,
  }) async {
    if (widget.existingPo != null && widget.existingPo!.status != 'DRAFT') {
      return editing?.stockAllocations ?? const [];
    }
    final initial = editing?.itemId == item.itemId
        ? editing!.stockAllocations
        : const <PurchaseOrderStockAllocation>[];
    final inventory = context.read<InventoryProvider>();
    await inventory.loadStoreRooms(silent: true);
    if (!mounted) return null;

    if (inventory.storeRoomsError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not check store room stock. Try again.'),
        ),
      );
      return null;
    }
    final rooms = _availableRoomStock(
      item,
      inventory.storeRooms,
      editing: editing,
    );
    if (rooms.isEmpty) return const [];

    final groups = PurchaseOrderCartonGroup.ordered(
      cartons,
      packetsPerCarton,
      splits,
    );
    return openCpmsPage<List<PurchaseOrderStockAllocation>>(
      context: context,
      builder: (_) => PurchaseOrderStockPicker(
        rooms: rooms,
        packetsPerCarton: packetsPerCarton,
        orderedPackets: PurchaseOrderCartonGroup.totalPackets(groups),
        cartonGroups: groups,
        initial: initial
            .where((entry) => rooms.any((room) => room.id == entry.storeRoomId))
            .toList(),
      ),
    );
  }

  Future<void> _addQuickItemToPo() async {
    if (_quickSelectedItem == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an item from the suggestions'),
        ),
      );
      return;
    }

    final p = _packetsPerCarton(_quickPktPerCtnCtrl, _quickCartonSplits);
    final c = _cartonTotal(_quickCtnsCtrl, _quickCartonSplits);
    if (p <= 0 || c <= 0 || !_validSplit(_quickCartonSplits)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter a positive packet count and carton count for each group',
          ),
        ),
      );
      return;
    }

    final selected = _quickSelectedItem!;
    final stock = await _pickStock(selected, p, c, splits: _quickCartonSplits);
    if (stock == null || !mounted) return;
    if (!mounted) return;

    final qpp = selected.quantity;
    final newItem = PurchaseOrderItemModel(
      itemId: selected.itemId,
      itemName: selected.itemName,
      specification: selected.specification,
      packetPerCarton: p,
      cartons: c,
      stockAllocations: stock,
      cartonSplits: _quickCartonSplits,
      quantityPerPacket: qpp > 0 ? qpp : 1.0,
      unit: selected.measurementUnit,
    );

    setState(() {
      // Newly added items go right to the top of the list so they are immediately visible
      _orderItems.insert(0, newItem);
      _quickSelectedItem = null;
      _quickCartonSplits = const [];
      _quickItemSearchCtrl.clear();
      _itemSearchFilter = '';
      _showItemSuggestions = false;
      _quickPktPerCtnCtrl.text = '10';
      _quickCtnsCtrl.text = '20';
    });

    FocusScope.of(context).unfocus();
  }

  Widget _buildStoreRoomStockBadges(
    ItemModel item,
    InventoryProvider inventory, {
    PurchaseOrderItemModel? editing,
  }) {
    final rooms = _availableRoomStock(
      item,
      inventory.storeRooms,
      editing: editing,
    );
    if (inventory.isLoadingStoreRooms && !inventory.hasLoadedStoreRooms) {
      return const Padding(
        padding: EdgeInsets.only(top: 4),
        child: CpmsSkeleton(width: 140, label: 'Loading store room stock'),
      );
    }
    final labels = switch ((
      inventory.isLoadingStoreRooms,
      inventory.storeRoomsError,
      inventory.hasLoadedStoreRooms,
    )) {
      (_, String(), _) => ['Store room stock unavailable'],
      (_, _, false) => ['Stock not available'],
      _ when rooms.isEmpty => ['No stock in store rooms (0)'],
      _ => [for (final room in rooms) '${room.name}: ${room.packets} packets'],
    };

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final label in labels)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showAddItemModal({PurchaseOrderItemModel? editItem, int? editIndex}) {
    final invProv = context.read<InventoryProvider>();

    ItemModel? selectedCatalogItem;
    if (editItem != null) {
      final match = invProv.items.where((i) => i.itemId == editItem.itemId);
      if (match.isNotEmpty) selectedCatalogItem = match.first;
    }

    final packetCtrl = TextEditingController(
      text: editItem != null ? editItem.packetPerCarton.toString() : '10',
    );
    final cartonCtrl = TextEditingController(
      text: editItem != null ? editItem.cartons.toString() : '20',
    );
    final originalSplits =
        editItem?.cartonSplits ?? const <PurchaseOrderCartonGroup>[];
    final initialGroups = originalSplits.isEmpty
        ? originalSplits
        : editItem!.cartonGroups;
    var groups = initialGroups;
    final po = widget.existingPo;
    final canSplit =
        (po?.canEditCartonSplits ?? true) &&
        (editItem == null ||
            (!editItem.qcPassed &&
                editItem.qcCheckedAt == null &&
                editItem.packedCartons == 0 &&
                editItem.shippedCartons == 0 &&
                (editItem.stockAllocations.isEmpty ||
                    (po?.status == 'DRAFT' && po?.wasMovedToDraft != true))));
    String itemSearchQuery = '';
    String itemCategory = 'ALL';
    final searchCtrl = TextEditingController();

    openCpmsSelectionPage(
      context: context,
      title: editItem != null ? 'Edit order item' : 'Add order item',
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final inventory = context.watch<InventoryProvider>();
          final items = inventory.items;
          final filteredItems = items.where((i) {
            if (itemCategory != 'ALL' && i.itemType != itemCategory)
              return false;
            final q = itemSearchQuery.toLowerCase();
            return q.isEmpty ||
                i.itemName.toLowerCase().contains(q) ||
                i.specification.toLowerCase().contains(q);
          }).toList();

          final int ppc = _packetsPerCarton(packetCtrl, groups);
          final int cartons = _cartonTotal(cartonCtrl, groups);
          final double qpp =
              selectedCatalogItem?.quantity ??
              editItem?.quantityPerPacket ??
              1.0;
          final int previewTotalPackets = _validSplit(groups)
              ? (groups.isEmpty
                    ? cartons * ppc
                    : PurchaseOrderCartonGroup.totalPackets(groups))
              : 0;
          final double previewTotalQty = previewTotalPackets * qpp;
          final unitStr =
              selectedCatalogItem?.measurementUnit.toUpperCase() ?? '';

          return Padding(
            padding: const EdgeInsets.only(top: 16, left: 20, right: 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        editItem != null
                            ? 'Edit Order Item'
                            : 'Add Item to Purchase Order',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 1, color: AppTheme.softSurface),
                  const SizedBox(height: 14),

                  // 1. Item Selector with Search
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'SELECT CATALOG ITEM *',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Refresh item list',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: () async {
                              await invProv.loadItems(silent: true);
                              if (mounted) setModalState(() {});
                            },
                          ),
                          GestureDetector(
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const CreateItemScreen(),
                                ),
                              );
                              if (!mounted) return;
                              await invProv.loadItems(silent: true);
                              if (mounted) setModalState(() {});
                            },
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.add, size: 13, color: Colors.black),
                                SizedBox(width: 3),
                                Text(
                                  'Register New Item',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.ink,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  if (selectedCatalogItem != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppTheme.workspaceBorder),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppTheme.ink,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.inventory_2_outlined,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  selectedCatalogItem!.itemName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  selectedCatalogItem!.specification.isNotEmpty
                                      ? selectedCatalogItem!.specification
                                      : '${selectedCatalogItem!.quantity} ${selectedCatalogItem!.measurementUnit}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.ink,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setModalState(() => selectedCatalogItem = null);
                            },
                            child: const Text(
                              'Change',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    CpmsSearchBar(
                      controller: searchCtrl,
                      hintText: 'Search catalog items',
                      onChanged: (value) =>
                          setModalState(() => itemSearchQuery = value),
                      filter: CpmsFilterMenu(
                        label: 'Filter catalog category',
                        options: {
                          'ALL': 'All categories',
                          for (final category
                              in items.map((item) => item.itemType).toSet())
                            if (category.isNotEmpty)
                              category: category.replaceAll('_', ' '),
                        },
                        value: itemCategory,
                        onChanged: (value) =>
                            setModalState(() => itemCategory = value),
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Scrollable Dropdown List
                    Container(
                      constraints: const BoxConstraints(maxHeight: 180),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppTheme.workspaceBorder),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: inventory.isLoadingItems
                          ? const SkeletonRows()
                          : filteredItems.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      'No items match search',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.secondaryInk,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    TextButton.icon(
                                      onPressed: () async {
                                        await Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                const CreateItemScreen(),
                                          ),
                                        );
                                        if (!mounted) return;
                                        await invProv.loadItems(silent: true);
                                        if (mounted) setModalState(() {});
                                      },
                                      icon: const Icon(
                                        Icons.add,
                                        size: 14,
                                        color: Colors.black,
                                      ),
                                      label: const Text(
                                        'Register New Item',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.ink,
                                          decoration: TextDecoration.underline,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: filteredItems.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: AppTheme.softSurface,
                              ),
                              itemBuilder: (ctx, idx) {
                                final it = filteredItems[idx];
                                return ListTile(
                                  dense: true,
                                  title: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          it.itemName,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.softSurface,
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                          border: Border.all(
                                            color: AppTheme.workspaceBorder,
                                          ),
                                        ),
                                        child: Text(
                                          it.specification,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: AppTheme.ink,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        it.itemType.replaceAll('_', ' '),
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.secondaryInk,
                                        ),
                                      ),
                                      _buildStoreRoomStockBadges(
                                        it,
                                        inventory,
                                        editing: editItem,
                                      ),
                                    ],
                                  ),
                                  onTap: () {
                                    setModalState(() {
                                      selectedCatalogItem = it;
                                    });
                                  },
                                );
                              },
                            ),
                    ),
                  ],

                  const SizedBox(height: 16),

                  // 2. Quantity inputs: Packets Per Carton & Cartons
                  if (groups.isEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'PACKETS PER CARTON *',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.secondaryInk,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: packetCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                                decoration: InputDecoration(
                                  hintText: '10',
                                  filled: true,
                                  fillColor: AppTheme.softSurface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: AppTheme.workspaceBorder,
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                ),
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'CARTONS *',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.secondaryInk,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: cartonCtrl,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                                decoration: InputDecoration(
                                  hintText: '20',
                                  filled: true,
                                  fillColor: AppTheme.softSurface,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: const BorderSide(
                                      color: AppTheme.workspaceBorder,
                                    ),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                ),
                                onChanged: (_) => setModalState(() {}),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),

                  const SizedBox(height: 14),
                  CartonSplitTable(
                    defaultPackets: ppc,
                    splits: groups,
                    onChanged: canSplit
                        ? (value) => setModalState(() => groups = value)
                        : null,
                  ),
                  if (groups.isNotEmpty && !canSplit)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text(
                        'Carton quantities are locked for closed orders and items with QC, packing, or reserved stock.',
                      ),
                    ),
                  const SizedBox(height: 14),

                  // Calculated Packets & Quantity Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppTheme.workspaceBorder),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'TOTAL PACKETS:',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$previewTotalPackets Packets',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'TOTAL QUANTITY:',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${previewTotalQty.toStringAsFixed(previewTotalQty.truncateToDouble() == previewTotalQty ? 0 : 2)} $unitStr',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w900,
                                color: Colors.black,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Confirm Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.ink,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () async {
                        if (selectedCatalogItem == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Please select an item from the catalog',
                              ),
                            ),
                          );
                          return;
                        }

                        final preserveSplit =
                            originalSplits.isNotEmpty &&
                            identical(groups, initialGroups);
                        final p = preserveSplit
                            ? editItem!.packetPerCarton
                            : _packetsPerCarton(packetCtrl, groups);
                        final splits = preserveSplit ? originalSplits : groups;
                        final c = _cartonTotal(cartonCtrl, groups);
                        final qpp = selectedCatalogItem!.quantity;
                        if (p <= 0 || c <= 0 || !_validSplit(groups)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Enter a positive packet count and carton count for each group',
                              ),
                            ),
                          );
                          return;
                        }

                        final stock = await _pickStock(
                          selectedCatalogItem!,
                          p,
                          c,
                          editing: editItem,
                          splits: splits,
                        );
                        if (stock == null || !mounted || !ctx.mounted) return;
                        if (!mounted || !ctx.mounted) return;

                        final newItem = PurchaseOrderItemModel(
                          itemId: selectedCatalogItem!.itemId,
                          itemName: selectedCatalogItem!.itemName,
                          specification: selectedCatalogItem!.specification,
                          packetPerCarton: p,
                          cartons: c,
                          stockAllocations: stock,
                          cartonSplits: splits,
                          quantityPerPacket: qpp > 0 ? qpp : 1.0,
                          unit: selectedCatalogItem!.measurementUnit,
                        );

                        setState(() {
                          if (editIndex != null &&
                              editIndex >= 0 &&
                              editIndex < _orderItems.length) {
                            _orderItems[editIndex] = newItem;
                          } else {
                            _orderItems.insert(0, newItem);
                          }
                        });

                        if (ctx.mounted) Navigator.pop(ctx);
                      },
                      child: Text(
                        editItem != null ? 'Update Item' : 'Add Item to Order',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInlineItemSearchBar() {
    final invProv = context.watch<InventoryProvider>();
    final items = invProv.items;
    final filtered = items
        .where((i) {
          final q = _itemSearchFilter.toLowerCase();
          if (q.isEmpty ||
              (_quickItemCategory != 'ALL' &&
                  i.itemType != _quickItemCategory)) {
            return false;
          }
          return i.itemName.toLowerCase().contains(q) ||
              i.specification.toLowerCase().contains(q);
        })
        .take(10)
        .toList();

    final int ppc = _packetsPerCarton(_quickPktPerCtnCtrl, _quickCartonSplits);
    final int ctns = _cartonTotal(_quickCtnsCtrl, _quickCartonSplits);
    final double qpp = _quickSelectedItem?.quantity ?? 1.0;
    final groups = PurchaseOrderCartonGroup.ordered(
      ctns,
      ppc,
      _quickCartonSplits,
    );
    final int totalPkts = _validSplit(_quickCartonSplits)
        ? PurchaseOrderCartonGroup.totalPackets(groups)
        : 0;
    final double totalQty = totalPkts * qpp;
    final unitStr = _quickSelectedItem?.measurementUnit.toUpperCase() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _quickSelectedItem != null
              ? AppTheme.ink
              : AppTheme.workspaceBorder,
          width: _quickSelectedItem != null ? 1.5 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Search Box Row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Row(
              children: [
                const Icon(Icons.search, size: 20, color: AppTheme.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _quickItemSearchCtrl,
                    focusNode: _quickItemSearchFocusNode,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                    decoration: InputDecoration(
                      hintText: _quickSelectedItem != null
                          ? _quickSelectedItem!.itemName
                          : 'Search item title or specification to add...',
                      hintStyle: TextStyle(
                        fontSize: 13,
                        color: _quickSelectedItem != null
                            ? AppTheme.ink
                            : AppTheme.strongBorder,
                        fontWeight: _quickSelectedItem != null
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      errorBorder: InputBorder.none,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onChanged: (val) {
                      setState(() {
                        _itemSearchFilter = val.trim();
                        _showItemSuggestions = val.trim().isNotEmpty;
                        if (_quickSelectedItem != null &&
                            val.trim() != _quickSelectedItem!.itemName) {
                          _quickSelectedItem = null;
                          _quickCartonSplits = const [];
                        }
                      });
                    },
                    onTap: () {
                      if (_quickItemSearchCtrl.text.trim().isNotEmpty) {
                        setState(() => _showItemSuggestions = true);
                      }
                    },
                  ),
                ),
                CpmsFilterMenu(
                  label: 'Filter item suggestions',
                  options: {
                    'ALL': 'All categories',
                    for (final category
                        in items.map((item) => item.itemType).toSet())
                      if (category.isNotEmpty)
                        category: category.replaceAll('_', ' '),
                  },
                  value: _quickItemCategory,
                  onChanged: (value) => setState(() {
                    _quickItemCategory = value;
                    _showItemSuggestions = _itemSearchFilter.isNotEmpty;
                  }),
                ),
                if (_quickSelectedItem != null ||
                    _quickItemSearchCtrl.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(
                      Icons.clear,
                      size: 18,
                      color: Colors.black,
                    ),
                    splashRadius: 18,
                    onPressed: () {
                      setState(() {
                        _quickSelectedItem = null;
                        _quickCartonSplits = const [];
                        _quickItemSearchCtrl.clear();
                        _itemSearchFilter = '';
                        _showItemSuggestions = false;
                      });
                    },
                  ),
              ],
            ),
          ),

          // 2. Recommendations Dropdown (When typing)
          if (_showItemSuggestions && _itemSearchFilter.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              decoration: const BoxDecoration(
                border: Border(
                  top: BorderSide(color: AppTheme.workspaceBorder),
                ),
                color: Colors.white,
              ),
              child: invProv.isLoadingItems
                  ? const SkeletonRows()
                  : filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 16,
                        horizontal: 16,
                      ),
                      child: Text(
                        'No matching items found',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: AppTheme.softSurface),
                      itemBuilder: (context, idx) {
                        final item = filtered[idx];
                        final isSelected =
                            _quickSelectedItem?.itemId == item.itemId;
                        return InkWell(
                          onTap: () {
                            setState(() {
                              _quickSelectedItem = item;
                              _quickItemSearchCtrl.text = item.itemName;
                              _showItemSuggestions = false;
                              _itemSearchFilter = '';
                            });
                            // Focus on the cartons input for super fast entry
                            _quickCtnsFocusNode.requestFocus();
                          },
                          child: Container(
                            color: isSelected
                                ? AppTheme.softSurface
                                : Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(2),
                                    border: Border.all(color: Colors.black),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    item.itemName.isNotEmpty
                                        ? item.itemName[0].toUpperCase()
                                        : 'I',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                      color: Colors.black,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.itemName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: Colors.black,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.specification.isNotEmpty
                                            ? item.specification
                                            : '${item.quantity} ${item.measurementUnit}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppTheme.muted,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      _buildStoreRoomStockBadges(item, invProv),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_ios,
                                  size: 12,
                                  color: Colors.black54,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),

          // 3. Requirements Inputs (Shown when item is selected)
          if (_quickSelectedItem != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: AppTheme.workspaceBorder),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Selected Item Details Chip
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text(
                          _quickSelectedItem!.itemType.replaceAll('_', ' '),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_quickSelectedItem!.specification.isNotEmpty ? _quickSelectedItem!.specification : "${_quickSelectedItem!.quantity} ${_quickSelectedItem!.measurementUnit}"} per packet',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.black,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  _buildStoreRoomStockBadges(_quickSelectedItem!, invProv),
                  const SizedBox(height: 8),
                  // Inputs row: PKT/CTN, CTNS, Metrics, Add Button
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isNarrow = constraints.maxWidth < 500;
                      return Column(
                        children: [
                          Row(
                            children: [
                              if (_quickCartonSplits.isEmpty) ...[
                                // Packets Per Carton
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'PKT / CTN *',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      TextField(
                                        controller: _quickPktPerCtnCtrl,
                                        focusNode: _quickPktFocusNode,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.black,
                                        ),
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: AppTheme.softSurface,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 10,
                                              ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            borderSide: const BorderSide(
                                              color: AppTheme.workspaceBorder,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            borderSide: const BorderSide(
                                              color: AppTheme.workspaceBorder,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            borderSide: const BorderSide(
                                              color: AppTheme.ink,
                                              width: 1.5,
                                            ),
                                          ),
                                          isDense: true,
                                        ),
                                        onChanged: (_) => setState(() {}),
                                        onSubmitted: (_) =>
                                            _quickCtnsFocusNode.requestFocus(),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),

                                // Cartons
                                Expanded(
                                  flex: 3,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'CARTONS *',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black,
                                          letterSpacing: 0.5,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      TextField(
                                        controller: _quickCtnsCtrl,
                                        focusNode: _quickCtnsFocusNode,
                                        keyboardType: TextInputType.number,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.black,
                                        ),
                                        decoration: InputDecoration(
                                          filled: true,
                                          fillColor: AppTheme.softSurface,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 10,
                                              ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            borderSide: const BorderSide(
                                              color: AppTheme.workspaceBorder,
                                            ),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            borderSide: const BorderSide(
                                              color: AppTheme.workspaceBorder,
                                            ),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            borderSide: const BorderSide(
                                              color: AppTheme.ink,
                                              width: 1.5,
                                            ),
                                          ),
                                          isDense: true,
                                        ),
                                        onChanged: (_) => setState(() {}),
                                        onSubmitted: (_) => _addQuickItemToPo(),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (!isNarrow) ...[
                                const SizedBox(width: 14),
                                // Preview Metric
                                Expanded(
                                  flex: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(2),
                                      border: Border.all(
                                        color: AppTheme.workspaceBorder,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '$totalPkts Packets',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.black,
                                          ),
                                        ),
                                        Text(
                                          '${totalQty.toStringAsFixed(totalQty.truncateToDouble() == totalQty ? 0 : 2)} $unitStr',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                // Add Button
                                SizedBox(
                                  height: 40,
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.ink,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    onPressed: _addQuickItemToPo,
                                    icon: const Icon(Icons.add, size: 16),
                                    label: const Text(
                                      'Add to Table',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),

                          const SizedBox(height: 12),
                          CartonSplitTable(
                            key: ObjectKey(_quickSelectedItem),
                            defaultPackets: ppc,
                            splits: _quickCartonSplits,
                            onChanged:
                                widget.existingPo?.canEditCartonSplits ?? true
                                ? (value) =>
                                      setState(() => _quickCartonSplits = value)
                                : null,
                          ),

                          if (isNarrow) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Total: $totalPkts Pkts • ${totalQty.toStringAsFixed(totalQty.truncateToDouble() == totalQty ? 0 : 2)} $unitStr',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.black,
                                    ),
                                  ),
                                ),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.ink,
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  onPressed: _addQuickItemToPo,
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text(
                                    'Add to Table',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatusOption(String code, String label) {
    final isSelected = _status.toUpperCase() == code;
    return InkWell(
      onTap: () => setState(() => _status = code),
      borderRadius: BorderRadius.circular(2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.black : Colors.white,
          borderRadius: BorderRadius.circular(2),
          border: Border.all(
            color: isSelected ? AppTheme.ink : AppTheme.workspaceBorder,
            width: 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(Icons.check, size: 14, color: Colors.white),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                color: isSelected ? Colors.white : Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit({bool asDraft = false}) async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select or add a Customer / Consignee'),
        ),
      );
      return;
    }

    if (_orderItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one item to the purchase order'),
        ),
      );
      return;
    }

    final isAdmin = context.read<TenantProvider>().isTenantAdmin;
    final targetStatus = asDraft || !isAdmin ? 'DRAFT' : _status;

    setState(() => _isSaving = true);
    final poProv = context.read<PurchaseOrderProvider>();

    bool ok = false;
    if (widget.existingPo != null) {
      ok = await poProv.updatePurchaseOrder(
        poId: widget.existingPo!.poId,
        poNumber: _poNumberCtrl.text.trim().toUpperCase(),
        poDate: _poDate,
        expectedShippingDate: _expectedShippingDate,
        customerId: _selectedCustomer!.customerId,
        customerName: _selectedCustomer!.customerName,
        customerAddress: _selectedCustomer!.address,
        customerContact: _selectedCustomer!.contactDetails,
        items: _orderItems,
        status: isAdmin ? targetStatus : null,
        notes: _notesCtrl.text.trim(),
      );
    } else {
      ok = await poProv.createPurchaseOrder(
        poNumber: _poNumberCtrl.text.trim().toUpperCase(),
        poDate: _poDate,
        expectedShippingDate: _expectedShippingDate,
        customerId: _selectedCustomer!.customerId,
        customerName: _selectedCustomer!.customerName,
        customerAddress: _selectedCustomer!.address,
        customerContact: _selectedCustomer!.contactDetails,
        items: _orderItems,
        status: targetStatus,
        notes: _notesCtrl.text.trim(),
      );
    }

    if (!mounted) return;
    if (!ok) setState(() => _isSaving = false);

    if (ok) {
      if (_orderItems.any((item) => item.stockAllocations.isNotEmpty) ||
          (widget.existingPo?.items.any(
                (item) => item.stockAllocations.isNotEmpty,
              ) ??
              false)) {
        await context.read<InventoryProvider>().loadStoreRooms(silent: true);
        if (!mounted) return;
      }
      final savedDraft = asDraft || (!isAdmin && widget.existingPo == null);
      final successMsg = savedDraft
          ? 'Purchase Order saved as draft!'
          : (widget.existingPo != null
                ? 'Purchase Order updated successfully!'
                : 'Purchase Order created successfully!');
      final onClose = widget.onClose;
      if (onClose != null) {
        final messenger = ScaffoldMessenger.of(context);
        onClose();
        messenger.showSnackBar(SnackBar(content: Text(successMsg)));
        return;
      }
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(poProv.errorMessage ?? 'Failed to save purchase order'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Widget _stockPacketCell(int packets) => Expanded(
    flex: 2,
    child: Text(
      '$packets pkts',
      textAlign: TextAlign.center,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 11),
    ),
  );

  void _closeEditor() {
    final onClose = widget.onClose;
    if (onClose != null) {
      onClose();
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<TenantProvider>().isTenantAdmin;
    final isEditing = widget.existingPo != null;
    final dateFormat = DateFormat('dd/MM/yyyy');

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: kIsWeb ? const Color(0xFF4A154B) : Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        primary: widget.onClose == null,
        leading: IconButton(
          tooltip: 'Back',
          icon: kIsWeb
              ? const BackButtonIcon()
              : const Icon(Icons.arrow_back, color: Colors.black, size: 24),
          onPressed: _isSaving ? null : _closeEditor,
        ),
        title: Text(
          isEditing ? 'Edit Purchase Order' : 'Create Purchase Order',
          style: const TextStyle(
            color: kIsWeb ? Colors.white : Colors.black,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.3,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.softSurface),
        ),

        actions: const [CpmsWebNavActions()],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                AppTheme.pageHorizontalPadding,
                20,
                AppTheme.pageHorizontalPadding,
                100,
              ),
              children: [
                // 1. PO Number
                const Text(
                  'PURCHASE ORDER NUMBER *',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _poNumberCtrl,
                  textCapitalization: TextCapitalization.characters,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. MALTA-PO-2026-01',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.muted,
                    ),
                    filled: true,
                    fillColor: AppTheme.softSurface,
                    prefixIcon: const Icon(
                      Icons.tag,
                      size: 20,
                      color: Colors.black,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.workspaceBorder,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.workspaceBorder,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.ink,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'PO Number is required';
                    }
                    return null;
                  },
                ),

                const SizedBox(height: 18),

                // 2. Dates Row (PO Date & Expected Shipping Date)
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'PO DATE *',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: _selectPoDate,
                            borderRadius: BorderRadius.circular(2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(
                                  color: AppTheme.workspaceBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_outlined,
                                    size: 18,
                                    color: Colors.black,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      dateFormat.format(_poDate),
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SHIPPING DATE',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: Colors.black,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          InkWell(
                            onTap: _selectShippingDate,
                            borderRadius: BorderRadius.circular(2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(
                                  color: AppTheme.workspaceBorder,
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.local_shipping_outlined,
                                    size: 18,
                                    color: Colors.black,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _expectedShippingDate != null
                                          ? dateFormat.format(
                                              _expectedShippingDate!,
                                            )
                                          : 'Select Date',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _expectedShippingDate != null
                                            ? AppTheme.ink
                                            : AppTheme.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 18),

                // 3. Customer / Consignee Selector with Add Option
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'CUSTOMER / CONSIGNEE *',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Colors.black,
                        letterSpacing: 0.5,
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        ManageCustomersModal.show(
                          context,
                          selectedCustomerId: _selectedCustomer?.customerId,
                          onCustomerSelected: (c) {
                            setState(() => _selectedCustomer = c);
                          },
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 2),
                        child: Text(
                          'Manage Customer',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.ink,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                InkWell(
                  onTap: _showCustomerPickerModal,
                  borderRadius: BorderRadius.circular(2),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: AppTheme.workspaceBorder),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.business_outlined,
                          size: 20,
                          color: Colors.black,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child:
                              _selectedCustomer == null &&
                                  context
                                      .watch<PurchaseOrderProvider>()
                                      .isLoadingCustomers
                              ? const CpmsSkeleton(height: 20)
                              : _selectedCustomer != null
                              ? Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      _selectedCustomer!.customerName,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black,
                                      ),
                                    ),
                                    if (_selectedCustomer!.address.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 2),
                                        child: Text(
                                          _selectedCustomer!.address,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.muted,
                                            fontWeight: FontWeight.w500,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                )
                              : const Text(
                                  'Select Consignee / Customer',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: AppTheme.muted,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                        ),
                        const Icon(
                          Icons.swap_horiz,
                          size: 20,
                          color: Colors.black,
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 24),

                // 4. Items & Cartons Table Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ORDER ITEMS & CARTONS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Colors.black,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_orderItems.length} Products • $_totalCartons Total Cartons',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppTheme.secondaryInk,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    GestureDetector(
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const CreateItemScreen(),
                          ),
                        );
                        setState(() {});
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Text(
                          '+ Register Item',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Inline Item Search & Requirements Box
                _buildInlineItemSearchBar(),
                const SizedBox(height: 14),

                // Items Table Card
                if (_orderItems.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 36,
                      horizontal: 20,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: AppTheme.workspaceBorder),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.shopping_cart_outlined,
                          size: 40,
                          color: Colors.black26,
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'No items added yet',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Use the search box above to quickly find and add items.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: AppTheme.muted),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(2),
                      border: Border.all(color: Colors.black, width: 1.0),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        // Black Table Header
                        Container(
                          color: Colors.black,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                          child: const Row(
                            children: [
                              SizedBox(
                                width: 26,
                                child: Text(
                                  'SL.',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 6,
                                child: Text(
                                  'ITEMS',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'PKT / CTN BOX',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 10,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'CTNS',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 10,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'REQUIRED',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 10,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'FROM STOCK',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 10,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  'REMAINING',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 10,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              SizedBox(width: 28),
                            ],
                          ),
                        ),

                        // Table rows
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: _orderItems.length,
                          separatorBuilder: (_, _) => const Divider(
                            height: 1,
                            color: AppTheme.workspaceBorder,
                          ),
                          itemBuilder: (context, idx) {
                            final item = _orderItems[idx];
                            final itemDescription =
                                item.specification.isNotEmpty
                                ? item.specification
                                : PurchaseOrderExportService.formatQtyPerPacketShort(
                                    item.quantityPerPacket,
                                    item.unit,
                                  );
                            return Container(
                              color: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 26,
                                    child: Text(
                                      '${idx + 1}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 6,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.itemName,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 13,
                                            color: Colors.black,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        if (itemDescription.isNotEmpty)
                                          Text(
                                            '$itemDescription per packet',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: AppTheme.muted,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      children: [
                                        for (final group in item.cartonGroups)
                                          Text(
                                            '${group.packetsPerCarton}',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: Colors.black,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      children: [
                                        for (final group in item.cartonGroups)
                                          Text(
                                            '${group.cartons}',
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: Colors.black,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  _stockPacketCell(item.totalPackets),
                                  _stockPacketCell(item.stockPackets),
                                  _stockPacketCell(item.productionPackets),
                                  SizedBox(
                                    width: 28,
                                    child: PopupMenuButton<String>(
                                      icon: const Icon(
                                        Icons.more_vert,
                                        size: 18,
                                        color: Colors.black,
                                      ),
                                      padding: EdgeInsets.zero,
                                      onSelected: (action) {
                                        if (action == 'edit') {
                                          _showAddItemModal(
                                            editItem: item,
                                            editIndex: idx,
                                          );
                                        } else if (action == 'delete') {
                                          setState(
                                            () => _orderItems.removeAt(idx),
                                          );
                                        }
                                      },
                                      itemBuilder: (context) => [
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.edit_outlined,
                                                size: 18,
                                              ),
                                              SizedBox(width: 8),
                                              Text('Edit Item'),
                                            ],
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.delete_outline,
                                                size: 18,
                                                color: Colors.red,
                                              ),
                                              SizedBox(width: 8),
                                              Text(
                                                'Remove',
                                                style: TextStyle(
                                                  color: Colors.red,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),

                        // Table Footer showing TOTAL CARTONS
                        Container(
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            border: Border(
                              top: BorderSide(color: Colors.black, width: 1.0),
                            ),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              const SizedBox(width: 26),
                              const Expanded(
                                flex: 6,
                                child: Text(
                                  'TOTAL CARTONS',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 12,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                              const Expanded(flex: 2, child: SizedBox.shrink()),
                              Expanded(
                                flex: 2,
                                child: Text(
                                  '$_totalCartons',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 15,
                                    color: Colors.black,
                                  ),
                                ),
                              ),
                              _stockPacketCell(_totalPackets),
                              _stockPacketCell(
                                _orderItems.fold(
                                  0,
                                  (total, item) => total + item.stockPackets,
                                ),
                              ),
                              _stockPacketCell(
                                _orderItems.fold(
                                  0,
                                  (total, item) =>
                                      total + item.productionPackets,
                                ),
                              ),
                              const SizedBox(width: 28),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 20),

                if (isAdmin) ...[
                  // 5. Order Status Selection
                  const Text(
                    'ORDER STATUS',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.secondaryInk,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _buildStatusOption('DRAFT', 'Draft'),
                      _buildStatusOption('CONFIRMED', 'Confirmed'),
                      _buildStatusOption('IN_PRODUCTION', 'In Production'),
                      _buildStatusOption('SHIPPED', 'Shipped'),
                      _buildStatusOption('DELIVERED', 'Delivered'),
                      _buildStatusOption('CANCELLED', 'Cancelled'),
                    ],
                  ),

                  const SizedBox(height: 20),
                ],
                // 6. Notes / Remarks
                const Text(
                  'NOTES & PACKAGING INSTRUCTIONS (OPTIONAL)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.black,
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. Temperature controlled -18°C frozen cargo shipping',
                    hintStyle: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.muted,
                    ),
                    filled: true,
                    fillColor: AppTheme.softSurface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.workspaceBorder,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.workspaceBorder,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.ink,
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.workspaceBorder)),
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth:
                    AppTheme.pageMaxWidth - 2 * AppTheme.pageHorizontalPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      if (isAdmin && !isEditing) ...[
                        // Secondary Outline: Save as Draft
                        Expanded(
                          flex: 4,
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppTheme.ink,
                                side: const BorderSide(
                                  color: AppTheme.workspaceBorder,
                                ),
                                shape: const StadiumBorder(),
                              ),
                              onPressed: _isSaving
                                  ? null
                                  : () => _submit(asDraft: true),
                              icon: const Icon(
                                Icons.edit_note_outlined,
                                size: 18,
                              ),
                              label: const Text(
                                'Save Draft',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      // Primary Dark Green: Create or Save Changes
                      Expanded(
                        flex: 6,
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.ink,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: _isSaving
                                ? null
                                : () => _submit(asDraft: false),
                            child: _isSaving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(
                                    isEditing
                                        ? 'Save Changes'
                                        : isAdmin
                                        ? 'Create Purchase Order'
                                        : 'Save Draft',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const AppFooter(topPadding: 12, bottomPadding: 6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
