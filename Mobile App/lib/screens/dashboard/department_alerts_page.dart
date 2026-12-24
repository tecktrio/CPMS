import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../widgets/cpms_export_button.dart';
import '../../core/theme/app_theme.dart';

import 'package:flutter/material.dart';

import '../../providers/inventory_provider.dart';
import '../../widgets/order_split_view.dart';
import 'department_workspace.dart';
import '../items/item_detail_screen.dart';
import '../store_rooms/store_room_detail_screen.dart';
import '../store_rooms/store_rooms_list_screen.dart';

const _ink = AppTheme.ink;
const _soft = AppTheme.muted;
const _line = Color(0xffdbe4ef);
const _canvas = AppTheme.softSurface;

class DepartmentAlertsPage extends StatefulWidget {
  const DepartmentAlertsPage({
    super.key,
    required this.workspace,
    required this.inventory,
    required this.canOpenItems,
    required this.canOpenStoreRooms,
    required this.onRefresh,
  });

  final DepartmentWorkspace? workspace;
  final InventoryProvider inventory;
  final bool canOpenItems;
  final bool canOpenStoreRooms;
  final RefreshCallback onRefresh;

  @override
  State<DepartmentAlertsPage> createState() => _DepartmentAlertsPageState();
}

class _DepartmentAlertsPageState extends State<DepartmentAlertsPage> {
  String _query = '';
  DepartmentWorkspace _selectedDepartment = DepartmentWorkspace.storeRoom;
  bool get _canBrowseDepartments =>
      widget.workspace == DepartmentWorkspace.administrator ||
      widget.workspace == DepartmentWorkspace.productionManager;

  DepartmentWorkspace? get _department =>
      _canBrowseDepartments ? _selectedDepartment : widget.workspace;
  bool _showDepartmentOnMobile = false;
  String? _selectedRoomId;
  final _acknowledged = <(String, double, double)>{};

  (String, double, double) _alertKey(ItemModel item) =>
      (item.itemId, item.totalAvailableStock, item.minimumStockCount);

  bool _belongsToRoom(ItemModel item, StoreRoomModel room) =>
      room.storeRoomId == item.storeRoomId ||
      room.items.any((entry) => entry.itemId == item.itemId);

  StoreRoomModel? get _selectedRoom => widget.inventory.storeRooms
      .where((room) => room.storeRoomId == _selectedRoomId)
      .firstOrNull;

  StoreRoomModel? _roomFor(ItemModel item) =>
      _selectedRoom ??
      widget.inventory.storeRooms
          .where((room) => _belongsToRoom(item, room))
          .firstOrNull;

  void _openRoom(ItemModel item) {
    final room = _roomFor(item);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => room == null
            ? const StoreRoomsListScreen()
            : StoreRoomDetailScreen(room: room),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final alerts = widget.inventory.items
        .where((item) => item.isBelowReorderThreshold)
        .toList();
    final selectedRoom = _selectedRoom;
    final visible = alerts.where(
      (item) =>
          (selectedRoom == null || _belongsToRoom(item, selectedRoom)) &&
          [
            item.itemName,
            item.itemId,
            item.specification,
            for (final room in widget.inventory.storeRooms)
              if (_belongsToRoom(item, room)) room.roomName,
          ].any((value) => value.toLowerCase().contains(_query)),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= OrderSplitView.minimumWidth;
        final inset = wide ? 20.0 : 12.0;
        final details = _departmentPane(wide, inset, visible, selectedRoom);
        if (!_canBrowseDepartments) {
          return ColoredBox(color: _canvas, child: details);
        }
        if (wide) {
          return ColoredBox(
            color: _canvas,
            child: OrderSplitView(
              orders: _departmentListContent(alerts, wide),
              detail: details,
            ),
          );
        }
        final directory = _departmentList(alerts, wide);
        return ColoredBox(
          color: _canvas,
          child: PopScope(
            canPop: !_showDepartmentOnMobile,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) {
                setState(() => _showDepartmentOnMobile = false);
              }
            },
            child: _showDepartmentOnMobile ? details : directory,
          ),
        );
      },
    );
  }

  Widget _departmentListContent(List<ItemModel> alerts, bool wide) {
    final departments = DepartmentWorkspace.values;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Text(
            'Departments',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            primary: false,
            children: [
              for (final department in departments)
                ListTile(
                  selected: wide && department == _department,
                  selectedColor: Colors.white,
                  selectedTileColor: AppTheme.slackPurple,
                  leading: Icon(
                    department.icon,
                    color: wide && department == _department
                        ? Colors.white
                        : const Color(0xFFD8C5DB),
                    size: 24,
                  ),
                  title: Text(
                    department.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  trailing:
                      department == DepartmentWorkspace.storeRoom &&
                          alerts.isNotEmpty
                      ? _badge('${alerts.length}')
                      : null,
                  onTap: () => setState(() {
                    _selectedDepartment = department;
                    _showDepartmentOnMobile = true;
                  }),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _departmentList(List<ItemModel> alerts, bool wide) => Material(
    color: AppTheme.slackAubergine,
    child: Theme(
      data: Theme.of(context).copyWith(
        dividerColor: AppTheme.sidebarDivider,
        textTheme: Theme.of(context).textTheme
            .apply(bodyColor: Colors.white, displayColor: Colors.white),
        iconTheme: const IconThemeData(color: Color(0xFFD8C5DB)),
        listTileTheme: const ListTileThemeData(
          shape: Border(bottom: BorderSide(color: AppTheme.sidebarDivider)),
          iconColor: Color(0xFFD8C5DB),
          textColor: Colors.white,
          selectedColor: Colors.white,
          selectedTileColor: AppTheme.slackPurple,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
          subtitleTextStyle: TextStyle(color: Color(0xFFD8C5DB)),
        ),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white),
        child: _departmentListContent(alerts, wide),
      ),
    ),
  );

  Widget _departmentPane(
    bool wide,
    double inset,
    Iterable<ItemModel> visible,
    StoreRoomModel? selectedRoom,
  ) {
    final showStock = _department == DepartmentWorkspace.storeRoom;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        key: PageStorageKey(_department),
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(inset, wide ? 24 : 16, inset, 32),
        children: [
          Row(
            children: [
              if (!wide && _canBrowseDepartments)
                IconButton(
                  tooltip: 'Back to departments',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () =>
                      setState(() => _showDepartmentOnMobile = false),
                ),
              Expanded(
                child: Text(
                  _department == null
                      ? 'Alerts'
                      : '${_department!.label} alerts',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ),
              if (showStock)
                CpmsExportButton(
                  title: 'Stock Alerts',
                  headers: const ['Item', 'SKU', 'Specification'],
                  rows: [
                    for (final item in visible)
                      [item.itemName, item.itemId, item.specification],
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (showStock) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Row(
                  children: [
                    Expanded(flex: 3, child: _search()),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child:
                          widget.inventory.isLoadingStoreRooms &&
                              widget.inventory.storeRooms.isEmpty
                          ? const CpmsSkeleton(height: 42)
                          : _storeRoomFilter(selectedRoom),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (final item in visible) ...[
              _alert(item),
              const SizedBox(height: 8),
            ],
            if (widget.inventory.isLoadingItems)
              const SkeletonRows()
            else
              _PendingAlertsPanel(
                searching: _query.isNotEmpty || selectedRoom != null,
                hasResults: visible.isNotEmpty,
              ),
          ] else
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No alerts for this department',
                  style: TextStyle(color: _ink),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _storeRoomFilter(StoreRoomModel? selectedRoom) {
    final rooms = widget.inventory.storeRooms;
    return PopupMenuButton<String>(
      tooltip: 'Filter by store room',
      enabled: rooms.isNotEmpty,
      initialValue: selectedRoom?.storeRoomId ?? '',
      onSelected: (value) =>
          setState(() => _selectedRoomId = value.isEmpty ? null : value),
      itemBuilder: (_) => [
        const PopupMenuItem(value: '', child: Text('All store rooms')),
        for (final room in rooms)
          PopupMenuItem(value: room.storeRoomId, child: Text(room.roomName)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: AppTheme.softSurface,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            const Icon(Icons.filter_list, size: 18, color: _soft),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                selectedRoom?.roomName ?? 'All store rooms',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _ink, fontSize: 14),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18, color: _soft),
          ],
        ),
      ),
    );
  }

  Widget _search() => TextFormField(
    style: const TextStyle(fontSize: 15),
    initialValue: _query,
    onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
    decoration: InputDecoration(
      hintText: 'Search alerts or SKU...',
      hintStyle: const TextStyle(color: _soft, fontSize: 15),
      prefixIcon: const Icon(Icons.search, size: 20, color: _soft),
      isDense: true,
      filled: true,
      fillColor: AppTheme.softSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: _line),
      ),
    ),
  );

  Widget _alert(ItemModel item) {
    final stock = _quantity(item.totalAvailableStock);
    final minimum = _quantity(item.minimumStockCount);
    final shortage = _quantity(item.reorderShortfallQuantity);
    final location = _roomFor(item)?.roomName ?? 'Store Room';
    final key = _alertKey(item);
    final acknowledged = _acknowledged.contains(key);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(11),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: widget.canOpenItems
                  ? () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => ItemDetailScreen(item: item),
                      ),
                    )
                  : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                item.itemName,
                                style: const TextStyle(
                                  color: _ink,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (item.specification.isNotEmpty)
                                _badge(item.specification),
                            ],
                          ),
                        ),
                        if (widget.canOpenItems)
                          const Icon(Icons.chevron_right, color: _soft),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        _fact('Current: ', 'Stock: $stock'),
                        const Text('•', style: TextStyle(color: _soft)),
                        if (widget.inventory.isLoadingStoreRooms &&
                            _roomFor(item) == null)
                          const CpmsSkeleton(width: 90)
                        else
                          _fact('Location: ', location),
                        _fact('Min threshold: ', '$minimum units'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              decoration: const BoxDecoration(
                color: AppTheme.softSurface,
                border: Border(top: BorderSide(color: AppTheme.softSurface)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _procedure('STANDARD RESOLUTION PROCEDURE', ''),
                  const SizedBox(height: 6),
                  _procedure(
                    'Audit Physical Inventory: ',
                    'Verify the physical count in $location against the system count of $stock units.',
                  ),
                  _procedure(
                    'Initiate Inward Transfer or Purchase: ',
                    'Request restocking or a transfer of at least $shortage units.',
                  ),
                  _procedure(
                    'Assign Stock to Bay / Rack: ',
                    'Allocate the incoming stock to the designated storage division or shelf.',
                  ),
                  _procedure(
                    'Acknowledge & Close Trigger: ',
                    'Verify that stock has reached the minimum threshold of $minimum units.',
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: const BoxDecoration(
                color: _canvas,
                border: Border(top: BorderSide(color: AppTheme.softSurface)),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 2,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(fontSize: 14),
                      foregroundColor: _ink,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: _line),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: acknowledged
                        ? null
                        : () => setState(() => _acknowledged.add(key)),
                    child: Text(acknowledged ? 'Acknowledged' : 'Acknowledge'),
                  ),
                  if (widget.canOpenStoreRooms)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        textStyle: const TextStyle(fontSize: 14),
                        backgroundColor: AppTheme.ink,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => _openRoom(item),
                      icon: const Icon(Icons.warehouse_outlined, size: 18),
                      label: const Text('Fix Alert (Store Room)'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(
    String text, {
    Color color = AppTheme.softSurface,
    Color ink = AppTheme.ink,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Text(
        text,
        style: TextStyle(color: ink, fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
  );

  Widget _fact(String label, String value) => Text.rich(
    TextSpan(
      style: const TextStyle(color: _soft, fontSize: 14),
      children: [
        TextSpan(text: label),
        TextSpan(
          text: value,
          style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );

  Widget _procedure(String heading, String description) => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(right: 11),
          child: Text('•', style: TextStyle(color: _soft)),
        ),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: const TextStyle(
                color: AppTheme.secondaryInk,
                fontSize: 13,
                height: 1.4,
              ),
              children: [
                TextSpan(
                  text: heading,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                TextSpan(text: description),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  String _quantity(double value) => value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toString();
}

class _PendingAlertsPanel extends StatelessWidget {
  const _PendingAlertsPanel({
    required this.searching,
    required this.hasResults,
  });
  final bool searching;
  final bool hasResults;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _DashedAlertBorder(),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          CircleAvatar(
            radius: 21,
            backgroundColor: AppTheme.softSurface,
            child: Icon(
              searching ? Icons.search : Icons.check,
              color: _soft,
              size: 20,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            searching && !hasResults
                ? 'No matching alerts'
                : 'No additional pending issues',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppTheme.secondaryInk,
              fontSize: 17,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (!searching)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Threshold triggers will appear automatically as telemetry updates.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _soft, fontSize: 13),
              ),
            ),
        ],
      ),
    ),
  );
}

class _DashedAlertBorder extends CustomPainter {
  const _DashedAlertBorder();

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = (Offset.zero & size).deflate(.5);
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(bounds, const Radius.circular(10)));
    final pen = Paint()
      ..color = _line
      ..style = PaintingStyle.stroke;
    for (final metric in path.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 7) {
        canvas.drawPath(metric.extractPath(start, start + 4), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedAlertBorder oldDelegate) => false;
}
