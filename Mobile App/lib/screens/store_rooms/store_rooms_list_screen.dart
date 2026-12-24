import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_filter_menu.dart';
import '../../widgets/cpms_export_button.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';

import 'package:provider/provider.dart';

import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/cpms_skeleton.dart';
import '../../widgets/app_footer.dart';
import '../../widgets/order_split_view.dart';
import 'create_store_room_screen.dart';
import 'store_room_detail_screen.dart';

class StoreRoomsListScreen extends StatefulWidget {
  const StoreRoomsListScreen({super.key, this.embedded = false});

  final bool embedded;
  @override
  State<StoreRoomsListScreen> createState() => _StoreRoomsListScreenState();
}

class _StoreRoomsListScreenState extends State<StoreRoomsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _roomFilter = 'all';

  List<StoreRoomModel> _matchingRooms(InventoryProvider inventory) {
    final query = _searchQuery.toLowerCase();
    return inventory.storeRooms.where((room) {
      final matchesQuery = [
        room.roomName,
        room.roomCode,
        room.temperatureLabel ?? '',
      ].any((value) => value.toLowerCase().contains(query));
      return matchesQuery &&
          switch (_roomFilter) {
            'occupied' => room.currentOccupancyUnits > 0,
            'empty' => room.currentOccupancyUnits == 0,
            _ => true,
          };
    }).toList();
  }

  Widget _roomSearch({bool dark = false}) => CpmsSearchBar(
    controller: _searchController,
    hintText: 'Search store rooms',
    dark: dark,
    accentColor: AppTheme.adminStorage,
    onChanged: (value) => setState(() => _searchQuery = value.trim()),
    filter: CpmsFilterMenu(
      label: 'Filter store rooms',
      options: const {
        'all': 'All rooms',
        'occupied': 'Occupied',
        'empty': 'Empty',
      },
      value: _roomFilter,
      onChanged: (value) => setState(() => _roomFilter = value),
    ),
  );

  String? _selectedRoomId;
  bool _creatingRoom = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<InventoryProvider>().loadStoreRooms();
      context.read<InventoryProvider>().loadItems();
    });
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final tenant = context.watch<TenantProvider>();
    final canCreate =
        tenant.isTenantAdmin ||
        tenant.hasPermission(AppPermissions.storeroomCreate);

    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    final isWideSplit =
        MediaQuery.of(context).size.width >= OrderSplitView.minimumWidth;

    final createRoom = FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: AppTheme.adminStorage),
      icon: const Icon(Icons.add_rounded),
      label: const Text('Create store room'),
      onPressed: () async {
        if (isWideSplit) {
          setState(() {
            _creatingRoom = true;
            _selectedRoomId = null;
          });
          return;
        }
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CreateStoreRoomScreen()),
        );
        if (context.mounted) await inventory.loadStoreRooms();
      },
    );

    final itemsById = <String, ItemModel>{
      for (final item in inventory.items) item.itemId: item,
    };

    final filteredRooms = _matchingRooms(inventory);

    return Scaffold(
      backgroundColor: AppTheme.adminCanvas,
      appBar: AppBar(
        primary: !widget.embedded,
        automaticallyImplyLeading: !widget.embedded,
        backgroundColor: kIsWeb
            ? const Color(0xFF4A154B)
            : AppTheme.adminCanvas,
        foregroundColor: kIsWeb ? Colors.white : AppTheme.adminInk,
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
                        color: AppTheme.adminInk,
                        size: 24,
                      ),
                onPressed: () => Navigator.pop(context),
              ),
        titleSpacing: widget.embedded ? null : 0,
        title: const CpmsPageTitle(
          'Store Rooms',
          icon: Icons.warehouse_outlined,
          accent: AppTheme.adminStorage,
        ),
        actions: [
          CpmsExportButton(
            title: 'Store Rooms',
            headers: const [
              'Room',
              'Code',
              'Temperature',
              'Capacity',
              'Occupied units',
            ],
            rows: [
              for (final room in filteredRooms)
                [
                  room.roomName,
                  room.roomCode,
                  room.temperatureLabel ?? '',
                  '${room.totalCapacityUnits}',
                  '${room.currentOccupancyUnits}',
                ],
            ],
          ),
          CpmsToolbarAction(
            label: 'Refresh',
            icon: const Icon(
              Icons.refresh,
              color: kIsWeb ? Colors.white : Colors.black,
              size: 22,
            ),
            tooltip: 'Refresh',
            onPressed: () {
              inventory.loadStoreRooms();
              inventory.loadItems();
            },
          ),
          if (!CpmsWebNavActions.usesTopNav(context) && !widget.embedded)
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: UserProfileAvatar(),
            ),
          const CpmsWebNavActions(),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.softSurface),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= OrderSplitView.minimumWidth) {
            return _buildSplitView(
              context,
              inventory,
              canCreate,
              createRoom,
              itemsById,
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: AppTheme.pageMaxWidth,
              ),
              child: Column(
                children: [
                  if (canCreate)
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        AppTheme.pageHorizontalPadding,
                        12,
                        AppTheme.pageHorizontalPadding,
                        0,
                      ),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: createRoom,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      12,
                      AppTheme.pageHorizontalPadding,
                      0,
                    ),
                    child: _roomSearch(),
                  ),
                  // Summary Metrics Row (Total Store Rooms, Active Rooms, Unique Items)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      16,
                      AppTheme.pageHorizontalPadding,
                      4,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TOTAL ROOMS',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.muted,
                                    letterSpacing: 0.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (inventory.isLoadingStoreRooms &&
                                        inventory.storeRooms.isEmpty)
                                      const CpmsSkeleton(width: 44, height: 26)
                                    else
                                      Text(
                                        '${inventory.storeRooms.length}',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black,
                                          height: 1.0,
                                        ),
                                      ),
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: AppTheme.adminStorageTint,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: AppTheme.softSurface,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.warehouse_outlined,
                                        color: AppTheme.adminStorage,
                                        size: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'ACTIVE ROOMS',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.muted,
                                    letterSpacing: 0.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (inventory.isLoadingStoreRooms &&
                                        inventory.storeRooms.isEmpty)
                                      const CpmsSkeleton(width: 44, height: 26)
                                    else
                                      Text(
                                        '${inventory.storeRooms.where((r) => r.isActive).length}',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black,
                                          height: 1.0,
                                        ),
                                      ),
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: AppTheme.adminStorageTint,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: AppTheme.softSurface,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.meeting_room_outlined,
                                        color: AppTheme.adminStorage,
                                        size: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'STORED ITEMS',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.muted,
                                    letterSpacing: 0.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (inventory.isLoadingStoreRooms &&
                                        inventory.storeRooms.isEmpty)
                                      const CpmsSkeleton(width: 44, height: 26)
                                    else
                                      Text(
                                        '${inventory.storeRooms.expand((r) => r.items.map((it) => it.itemId)).where((id) => id.isNotEmpty).toSet().length}',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.black,
                                          height: 1.0,
                                        ),
                                      ),
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: AppTheme.adminStorageTint,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: AppTheme.softSurface,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.inventory_2_outlined,
                                        color: AppTheme.adminStorage,
                                        size: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: AppTheme.ink,
                      onRefresh: () async {
                        await Future.wait([
                          inventory.loadStoreRooms(),
                          inventory.loadItems(),
                        ]);
                      },
                      child:
                          inventory.isLoadingStoreRooms &&
                              inventory.storeRooms.isEmpty
                          ? const SkeletonRows()
                          : filteredRooms.isEmpty
                          ? Center(
                              child: SingleChildScrollView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.meeting_room_outlined,
                                      size: 64,
                                      color: Colors.grey.shade300,
                                    ),
                                    const SizedBox(height: 14),
                                    const Text(
                                      'No matching store rooms',
                                      style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Try a different search or filter.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: AppTheme.secondaryInk,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : Column(
                              children: [
                                _buildDriveStoreRoomTableHeader(isWide: isWide),
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: AppTheme.workspaceBorder,
                                ),
                                Expanded(
                                  child: ListView.separated(
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.only(bottom: 96),
                                    itemCount: filteredRooms.length + 1,
                                    separatorBuilder: (_, _) => const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: AppTheme.softSurface,
                                    ),
                                    itemBuilder: (context, index) {
                                      if (index == filteredRooms.length) {
                                        return const AppFooter(
                                          topPadding: 16,
                                          bottomPadding: 24,
                                        );
                                      }

                                      return _buildDriveRowStoreRoom(
                                        context,
                                        filteredRooms[index],
                                        itemsById: itemsById,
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
          );
        },
      ),
    );
  }

  Widget _buildSplitView(
    BuildContext context,
    InventoryProvider inventory,
    bool canCreate,
    Widget createRoom,
    Map<String, ItemModel> itemsById,
  ) {
    final filteredRooms = _matchingRooms(inventory);
    if (_selectedRoomId == null && filteredRooms.isNotEmpty) {
      _selectedRoomId = filteredRooms.first.storeRoomId;
    }
    final selectedRoom = inventory.storeRooms
        .where((r) => r.storeRoomId == _selectedRoomId)
        .firstOrNull;
    const accent = AppTheme.adminStorage;

    return OrderSplitView(
      emptyMessage: 'Select a store room to view its details.',
      orders: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _roomSearch(dark: true),
                if (canCreate) ...[const SizedBox(height: 8), createRoom],
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: inventory.isLoadingStoreRooms && inventory.storeRooms.isEmpty
                ? const SkeletonRows()
                : RefreshIndicator(
                    color: accent,
                    onRefresh: () async {
                      await Future.wait([
                        inventory.loadStoreRooms(),
                        inventory.loadItems(),
                      ]);
                    },
                    child: filteredRooms.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  'No store rooms match the search and filters.',
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: filteredRooms.length,
                            itemBuilder: (context, index) {
                              final room = filteredRooms[index];
                              final selected =
                                  room.storeRoomId == selectedRoom?.storeRoomId;
                              return ListTile(
                                selected: selected,
                                selectedColor: Colors.white,
                                selectedTileColor: Colors.white.withValues(
                                  alpha: 0.08,
                                ),
                                leading: Icon(
                                  Icons.folder_outlined,
                                  color: const Color(0xFFD8C5DB),
                                ),
                                title: Text(
                                  room.roomName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                onTap: () => setState(() {
                                  _creatingRoom = false;
                                  _selectedRoomId = room.storeRoomId;
                                }),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
      detail: _creatingRoom
          ? CreateStoreRoomScreen(
              embedded: true,
              onClose: () {
                setState(() => _creatingRoom = false);
                inventory.loadStoreRooms();
              },
            )
          : selectedRoom == null
          ? null
          : StoreRoomDetailScreen(
              key: ValueKey(selectedRoom.storeRoomId),
              room: selectedRoom,
              embedded: true,
              onDeleted: () => setState(() => _selectedRoomId = null),
            ),
    );
  }

  Widget _buildDriveStoreRoomTableHeader({required bool isWide}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 20 : 12, vertical: 10),
      color: AppTheme.softSurface,
      child: Row(
        children: [
          // Store Room Name Header
          Expanded(
            flex: isWide ? 4 : 5,
            child: Row(
              children: const [
                Text(
                  'Name',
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
            // Divisions Header
            const SizedBox(
              width: 120,
              child: Text(
                'Divisions',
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
              width: 110,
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
          ],
          // Stored items count header
          SizedBox(
            width: isWide ? 100 : 80,
            child: Text(
              'Items',
              textAlign: isWide ? TextAlign.left : TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.secondaryInk,
                letterSpacing: 0.2,
              ),
            ),
          ),
          // Trailing action spacer
          const SizedBox(
            width: 36,
            child: Icon(Icons.more_vert, size: 16, color: Colors.transparent),
          ),
        ],
      ),
    );
  }

  List<({String label, double quantity, String unit})> _aggregateRoomItems(
    StoreRoomModel room,
    Map<String, ItemModel> itemsById,
  ) {
    final totals = <String, double>{};
    final order = <String>[];
    for (final entry in room.items) {
      if (entry.itemId.isEmpty) continue;
      if (!totals.containsKey(entry.itemId)) {
        order.add(entry.itemId);
      }
      totals[entry.itemId] = (totals[entry.itemId] ?? 0) + entry.quantity;
    }
    return order.map((id) {
      final item = itemsById[id];
      final name = (item != null && item.itemName.isNotEmpty)
          ? item.itemName
          : id;
      final unit = item?.measurementUnit ?? '';
      return (label: name, quantity: totals[id] ?? 0, unit: unit);
    }).toList();
  }

  String _formatQty(double qty) {
    return qty == qty.truncateToDouble()
        ? qty.toInt().toString()
        : qty.toStringAsFixed(1);
  }

  String _formatContentPreviewText(
    StoreRoomModel room,
    Map<String, ItemModel> itemsById, {
    int maxItems = 3,
  }) {
    final entries = _aggregateRoomItems(room, itemsById);
    if (entries.isEmpty) {
      if (room.divisions.isNotEmpty) {
        final divs = room.divisions.take(2).join(', ');
        final extra = room.divisions.length > 2
            ? ' +${room.divisions.length - 2}'
            : '';
        return 'Empty · Divisions: $divs$extra';
      }
      return 'Empty folder';
    }
    final shown = entries
        .take(maxItems)
        .map((e) {
          final unitSuffix = e.unit.isNotEmpty ? ' ${e.unit}' : '';
          return '${e.label} (${_formatQty(e.quantity)}$unitSuffix)';
        })
        .join(', ');
    final remaining = entries.length - maxItems;
    return remaining > 0 ? '$shown +$remaining more' : shown;
  }

  Widget _buildFolderContentPreview(
    StoreRoomModel room,
    Map<String, ItemModel> itemsById,
  ) {
    final entries = _aggregateRoomItems(room, itemsById);
    if (entries.isEmpty) {
      return Text(
        _formatContentPreviewText(room, itemsById),
        style: const TextStyle(
          fontSize: 11,
          fontStyle: FontStyle.italic,
          color: AppTheme.muted,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    const maxChips = 3;
    final visible = entries.take(maxChips).toList();
    final remaining = entries.length - visible.length;

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final entry in visible)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.softSurface,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Text(
              '${entry.label} · ${_formatQty(entry.quantity)}${entry.unit.isNotEmpty ? ' ${entry.unit}' : ''}',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (remaining > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: AppTheme.adminStorageTint,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '+$remaining more',
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.adminStorage,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDriveRowStoreRoom(
    BuildContext context,
    StoreRoomModel room, {
    required Map<String, ItemModel> itemsById,
    required bool isWide,
  }) {
    final uniqueItemCount = room.items
        .map((it) => it.itemId)
        .where((id) => id.isNotEmpty)
        .toSet()
        .length;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        hoverColor: AppTheme.softSurface,
        splashColor: AppTheme.workspaceBorder,
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => StoreRoomDetailScreen(room: room),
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
              // Leading Folder Icon + Room Name & Description
              Expanded(
                flex: isWide ? 4 : 5,
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppTheme.softSurface,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.folder,
                        size: 20,
                        color: AppTheme.muted, // Google Drive folder grey
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            room.roomName,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (room.description.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              room.description,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                color: AppTheme.secondaryInk,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                          const SizedBox(height: 5),
                          _buildFolderContentPreview(room, itemsById),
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
                          color: AppTheme.ink,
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

                // Divisions Column
                SizedBox(
                  width: 120,
                  child: Text(
                    '${room.divisions.length} divisions',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.ink,
                    ),
                  ),
                ),

                // Status Column
                SizedBox(
                  width: 110,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: room.isActive
                              ? AppTheme.softSurface
                              : AppTheme.softSurface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: room.isActive
                                ? AppTheme.workspaceBorder
                                : AppTheme.workspaceBorder,
                          ),
                        ),
                        child: Text(
                          room.isActive ? 'Active' : 'Inactive',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: room.isActive
                                ? AppTheme.ink
                                : AppTheme.secondaryInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Stored Items Count Column
              SizedBox(
                width: isWide ? 100 : 80,
                child: Text(
                  '$uniqueItemCount items',
                  textAlign: isWide ? TextAlign.left : TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Trailing Actions Menu Icon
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
                        builder: (_) => StoreRoomDetailScreen(room: room),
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
