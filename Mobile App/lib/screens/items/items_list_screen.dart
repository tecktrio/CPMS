import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';
import 'package:provider/provider.dart';
import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/cpms_shimmer.dart';
import '../../widgets/app_footer.dart';
import '../../widgets/order_split_view.dart';
import '../../services/data_export_service.dart';
import '../../widgets/export_options_dialog.dart';
import 'create_item_screen.dart';
import 'item_detail_screen.dart';
import 'manage_item_categories_modal.dart';

class ItemsListScreen extends StatefulWidget {
  final bool manageMode;
  const ItemsListScreen({super.key, this.manageMode = false});

  @override
  State<ItemsListScreen> createState() => _ItemsListScreenState();
}

class _ItemsListScreenState extends State<ItemsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _categorySearchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  String _categorySearchQuery = '';
  String _selectedCategory = 'ALL';
  String? _splitCategoryCode;
  String? _selectedItemId;
  bool _creatingItem = false;

  // Infinite Scroll Pagination state
  int _displayedCount = 30;
  static const int _pageSize = 20;
  bool _isLoadingMore = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<InventoryProvider>().loadItems();
      context.read<InventoryProvider>().loadItemCategories(silent: true);
    });
  }

  void _onScroll() {
    if (!_scrollController.hasClients || _isLoadingMore) return;
    final maxScroll = _scrollController.position.maxScrollExtent;
    final currentScroll = _scrollController.position.pixels;
    // Trigger when user is within 250 pixels of the bottom
    if (maxScroll - currentScroll <= 250) {
      _loadMoreItems();
    }
  }

  void _loadMoreItems() {
    final inventory = context.read<InventoryProvider>();
    final allItems = inventory.items;
    final filteredCount = allItems.where((item) {
      final matchesSearch = item.itemName
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()) ||
          item.specification.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCat =
          _selectedCategory == 'ALL' || item.itemType == _selectedCategory;
      return matchesSearch && matchesCat;
    }).length;

    if (_displayedCount < filteredCount) {
      setState(() {
        _isLoadingMore = true;
      });
      // Brief debounce / smooth UI transition
      Future.delayed(const Duration(milliseconds: 150), () {
        if (mounted) {
          setState(() {
            _displayedCount = (_displayedCount + _pageSize).clamp(0, filteredCount);
            _isLoadingMore = false;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _searchController.dispose();
    _categorySearchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final tenant = context.watch<TenantProvider>();
    final isAdmin = tenant.isTenantAdmin;
    final canCreate = isAdmin || tenant.hasPermission(AppPermissions.itemCreate);
    final canUpdate = isAdmin || tenant.hasPermission(AppPermissions.itemUpdate);
    final canDelete = isAdmin || tenant.hasPermission(AppPermissions.itemDelete);

    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    final allItems = inventory.items;

    final filteredItems = allItems.where((item) {
      final matchesSearch = item.itemName
              .toLowerCase()
              .contains(_searchQuery.toLowerCase()) ||
          item.specification.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCat =
          _selectedCategory == 'ALL' || item.itemType == _selectedCategory;
      return matchesSearch && matchesCat;
    }).toList();

    final totalFiltered = filteredItems.length;
    final displayLimit = _displayedCount.clamp(0, totalFiltered);
    final pagedItems = filteredItems.take(displayLimit).toList();
    final hasMore = displayLimit < totalFiltered;

    String pageTitle = 'Items & Materials';
    if (widget.manageMode) {
      if (canUpdate && !canDelete) {
        pageTitle = 'Update Items';
      } else if (!canUpdate && canDelete) {
        pageTitle = 'Delete Items';
      } else {
        pageTitle = 'Manage Items';
      }
    }

    final isWideSplit =
        MediaQuery.of(context).size.width >= OrderSplitView.minimumWidth;

    final registerItem = FilledButton.icon(
      style: FilledButton.styleFrom(backgroundColor: AppTheme.adminItems),
      icon: const Icon(Icons.add_rounded),
      label: const Text('Register item'),
      onPressed: () {
        if (isWideSplit) {
          setState(() {
            _creatingItem = true;
            _selectedItemId = null;
          });
          return;
        }
        Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const CreateItemScreen()),
        );
      },
    );

    return Scaffold(
      backgroundColor: AppTheme.adminCanvas,
      appBar: AppBar(
        backgroundColor: AppTheme.adminCanvas,
        foregroundColor: AppTheme.adminInk,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.adminInk, size: 24),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: CpmsPageTitle(pageTitle, icon: Icons.inventory_2_outlined, accent: AppTheme.adminItems),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: IconButton(
              icon: const Icon(Icons.file_download_outlined, color: Colors.black, size: 22),
              tooltip: 'Export Items',
              onPressed: () {
                ExportOptionsDialog.show(
                  context,
                  title: 'Export Items List',
                  subtitle: 'Export ${filteredItems.length} item(s) as PDF, CSV, or print.',
                  baseFileName: 'CPMS-Items-${DateTime.now().millisecondsSinceEpoch}',
                  onGeneratePdf: () => DataExportService.generateItemsPdf(
                    filteredItems,
                    filterLabel: _selectedCategory == 'ALL' ? null : _selectedCategory,
                  ),
                  onGenerateCsv: () async =>
                      DataExportService.generateItemsCsvBytes(filteredItems),
                );
              },
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: UserProfileAvatar(),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= OrderSplitView.minimumWidth) {
            return _buildSplitView(
              context: context,
              inventory: inventory,
              tenant: tenant,
              allItems: allItems,
              canCreate: canCreate,
              registerItem: registerItem,
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(isWide ? 24 : 16, 12, isWide ? 24 : 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (isWide && canCreate)
                      Row(
                        children: [
                          Expanded(child: _buildSearchBar()),
                          const SizedBox(width: 12),
                          registerItem,
                        ],
                      )
                    else ...[
                      _buildSearchBar(),
                      if (canCreate) ...[
                        const SizedBox(height: 10),
                        registerItem,
                      ],
                    ],
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: _buildCategoryChipsRow(),
                    ),
                  ],
                ),
              ),

              // Summary Metric (Total Items Only - Uber Style)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isWide ? 24 : 16,
                  0,
                  isWide ? 24 : 16,
                  12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.workspaceBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'TOTAL ITEMS',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF71717A),
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment:
                                  MainAxisAlignment.spaceBetween,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${allItems.length}',
                                  style: const TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.black,
                                    height: 1.0,
                                  ),
                                ),
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(2),
                                    border: Border.all(
                                        color: const Color(0xFFF1F5F9)),
                                  ),
                                  child: const Icon(
                                    Icons.inventory_2_outlined,
                                    color: Colors.black87,
                                    size: 18,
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

              // Items Content
              Expanded(
                child: RefreshIndicator(
                  color: Colors.black,
                  onRefresh: () async {
                    await Future.wait([
                      inventory.loadItems(),
                      inventory.loadStoreRooms(),
                    ]);
                  },
                  child: inventory.isLoading
                      ? const CpmsShimmerList(itemCount: 7)
                      : filteredItems.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: [
                                SizedBox(
                                  height:
                                      MediaQuery.of(context).size.height * 0.45,
                                  child: Center(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.inventory_2_outlined,
                                          size: 54,
                                          color: Colors.grey.shade400,
                                        ),
                                        const SizedBox(height: 12),
                                        const Text(
                                          'No Items Found',
                                          style: TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.black,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Create item master records to begin managing inventory.',
                                          style: TextStyle(
                                            color: Color(0xFF64748B),
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            )
                          : Column(
                              children: [
                                _buildDriveTableHeader(isWide: isWide),
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: AppTheme.workspaceBorder,
                                ),
                                Expanded(
                                  child: ListView.separated(
                                    controller: _scrollController,
                                    physics:
                                        const AlwaysScrollableScrollPhysics(),
                                    padding: const EdgeInsets.only(bottom: 96),
                                    itemCount: pagedItems.length +
                                        (hasMore
                                            ? 1
                                            : (totalFiltered > 0 ? 1 : 0)),
                                    separatorBuilder: (context, index) =>
                                        const Divider(
                                      height: 1,
                                      thickness: 1,
                                      color: Color(0xFFF1F5F9),
                                    ),
                                    itemBuilder: (context, index) {
                                      if (index < pagedItems.length) {
                                        return _buildDriveRowItem(
                                          pagedItems[index],
                                          isWide: isWide,
                                        );
                                      }
                                      if (hasMore) {
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 20),
                                          child: Center(
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const SizedBox(
                                                  width: 18,
                                                  height: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: Color(0xFF14532D),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Text(
                                                  'Loading more (${pagedItems.length} of $totalFiltered)...',
                                                  style: const TextStyle(
                                                    fontSize: 13,
                                                    fontWeight:
                                                        FontWeight.w600,
                                                    color: Color(0xFF64748B),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 20),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'All $totalFiltered items loaded',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Color(0xFF94A3B8),
                                              ),
                                            ),
                                            const AppFooter(topPadding: 16, bottomPadding: 16),
                                          ],
                                        ),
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

  Widget _buildSplitView({
    required BuildContext context,
    required InventoryProvider inventory,
    required TenantProvider tenant,
    required List<ItemModel> allItems,
    required bool canCreate,
    required Widget registerItem,
  }) {
    const accent = AppTheme.adminItems;
    final canManage =
        tenant.isTenantAdmin ||
        tenant.hasPermission(AppPermissions.itemCategoryManage);

    final categories = <Map<String, String>>[
      {'code': 'ALL', 'label': 'All Materials'},
      if (inventory.itemCategories.isNotEmpty)
        for (final c in inventory.itemCategories)
          {'code': c.code, 'label': c.label}
      else ...[
        {'code': 'RAW_MATERIAL', 'label': 'Raw Materials'},
        {'code': 'FINISHED_GOOD', 'label': 'Finished Goods'},
        {'code': 'PACKAGING', 'label': 'Packing Materials'},
      ],
    ];

    final catQuery = _categorySearchQuery.toLowerCase();
    final filteredCategories = categories.where((c) {
      if (catQuery.isEmpty) return true;
      return c['label']!.toLowerCase().contains(catQuery) ||
          c['code']!.toLowerCase().contains(catQuery);
    }).toList();

    final selectedCategory = categories
        .where((c) => c['code'] == _splitCategoryCode)
        .firstOrNull;
    final selectedItem = allItems
        .where((i) => i.itemId == _selectedItemId)
        .firstOrNull;

    Widget? detailPane;
    if (_creatingItem) {
      detailPane = CreateItemScreen(
        embedded: true,
        onClose: () {
          setState(() => _creatingItem = false);
          inventory.loadItems();
        },
      );
    } else if (selectedCategory != null) {
      final catCode = selectedCategory['code']!;
      final catLabel = selectedCategory['label']!;
      if (selectedItem != null) {
        detailPane = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: AppTheme.adminCanvas,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => _selectedItemId = null),
                      icon: const Icon(Icons.arrow_back, size: 18),
                      label: Text('Back to $catLabel'),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ItemDetailScreen(
                key: ValueKey(selectedItem.itemId),
                item: selectedItem,
                embedded: true,
                onDeleted: () => setState(() => _selectedItemId = null),
              ),
            ),
          ],
        );
      } else {
        final categoryItems = allItems.where((item) {
          final matchesCat = catCode == 'ALL' || item.itemType == catCode;
          if (!matchesCat) return false;
          if (_searchQuery.isEmpty) return true;
          final q = _searchQuery.toLowerCase();
          return item.itemName.toLowerCase().contains(q) ||
              item.specification.toLowerCase().contains(q);
        }).toList();
        final limit = _displayedCount.clamp(0, categoryItems.length);
        final visibleItems = categoryItems.take(limit).toList();
        final catHasMore = limit < categoryItems.length;

        detailPane = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              catLabel,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(
                                    color: AppTheme.adminInk,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${categoryItems.length} ${categoryItems.length == 1 ? 'item' : 'items'}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      if (canCreate) registerItem,
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildSearchBar(),
                ],
              ),
            ),
            _buildDriveTableHeader(isWide: true),
            const Divider(
              height: 1,
              thickness: 1,
              color: AppTheme.workspaceBorder,
            ),
            Expanded(
              child: RefreshIndicator(
                color: accent,
                onRefresh: () async {
                  await Future.wait([
                    inventory.loadItems(),
                    inventory.loadStoreRooms(),
                  ]);
                },
                child: inventory.isLoading && allItems.isEmpty
                    ? const CpmsShimmerList(itemCount: 7)
                    : categoryItems.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Center(
                              child: Text(
                                _searchQuery.isEmpty
                                    ? 'No items in $catLabel.'
                                    : 'No items matching "$_searchQuery".',
                                style: const TextStyle(
                                  color: Color(0xFF64748B),
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        controller: _scrollController,
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.only(bottom: 48),
                        itemCount: visibleItems.length + (catHasMore ? 1 : 0),
                        separatorBuilder: (_, _) => const Divider(
                          height: 1,
                          thickness: 1,
                          color: Color(0xFFF1F5F9),
                        ),
                        itemBuilder: (context, index) {
                          if (index >= visibleItems.length) {
                            return Padding(
                              padding: const EdgeInsets.all(16),
                              child: Center(
                                child: Text(
                                  'Loading more (${visibleItems.length} of ${categoryItems.length})...',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            );
                          }
                          final item = visibleItems[index];
                          return _buildDriveRowItem(
                            item,
                            isWide: true,
                            onTap: () =>
                                setState(() => _selectedItemId = item.itemId),
                          );
                        },
                      ),
              ),
            ),
          ],
        );
      }
    }

    return PopScope(
      canPop: _selectedItemId == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selectedItemId != null) {
          setState(() => _selectedItemId = null);
        }
      },
      child: OrderSplitView(
        emptyMessage: 'Select an item type to view its items.',
        orders: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CpmsSearchBar(
                    controller: _categorySearchController,
                    hintText: 'Search item types',
                    accentColor: accent,
                    height: 44,
                    onChanged: (val) =>
                        setState(() => _categorySearchQuery = val.trim()),
                    onClear: () {
                      _categorySearchController.clear();
                      setState(() => _categorySearchQuery = '');
                    },
                  ),
                  if (canManage) ...[
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => ManageItemCategoriesModal.show(context),
                      icon: const Icon(Icons.settings_outlined, size: 16),
                      label: const Text('Manage categories'),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: RefreshIndicator(
                color: accent,
                onRefresh: () async {
                  await Future.wait([
                    inventory.loadItems(),
                    inventory.loadItemCategories(silent: true),
                  ]);
                },
                child: filteredCategories.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('No matching item types.'),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: filteredCategories.length,
                        itemBuilder: (context, index) {
                          final cat = filteredCategories[index];
                          final code = cat['code']!;
                          final label = cat['label']!;
                          final count = code == 'ALL'
                              ? allItems.length
                              : allItems
                                  .where((i) => i.itemType == code)
                                  .length;
                          final selected = _splitCategoryCode == code;
                          return ListTile(
                            selected: selected,
                            selectedColor: accent,
                            selectedTileColor: accent.withValues(alpha: 0.10),
                            leading: Icon(
                              Icons.category_outlined,
                              color: selected ? accent : null,
                            ),
                            title: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '$count ${count == 1 ? 'item' : 'items'}',
                            ),
                            onTap: () {
                              _searchController.clear();
                              setState(() {
                                _splitCategoryCode = code;
                                _selectedCategory = code;
                                _selectedItemId = null;
                                _creatingItem = false;
                                _searchQuery = '';
                                _displayedCount = 30;
                              });
                            },
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
        detail: detailPane,
      ),
    );
  }

  Widget _buildSearchBar() {
    return CpmsSearchBar(
      accentColor: AppTheme.adminItems,
      controller: _searchController,
      hintText: 'Search items or materials...',
      onChanged: (val) {
        setState(() {
          _searchQuery = val.trim();
          _displayedCount = 30;
        });
      },
      onClear: () {
        _searchController.clear();
        setState(() {
          _searchQuery = '';
          _displayedCount = 30;
        });
      },
    );
  }

  Widget _buildCategoryChipsRow() {
    final inventory = context.watch<InventoryProvider>();
    final tenant = context.watch<TenantProvider>();
    final canManage = tenant.isTenantAdmin ||
        tenant.hasPermission(AppPermissions.itemCategoryManage);

    final categories = <Map<String, String>>[
      {'code': 'ALL', 'label': 'All Materials'},
    ];

    if (inventory.itemCategories.isNotEmpty) {
      for (final c in inventory.itemCategories) {
        categories.add({'code': c.code, 'label': c.label});
      }
    } else {
      categories.addAll([
        {'code': 'RAW_MATERIAL', 'label': 'Raw Materials'},
        {'code': 'FINISHED_GOOD', 'label': 'Finished Goods'},
        {'code': 'PACKAGING', 'label': 'Packing Materials'},
      ]);
    }

    return Row(
      children: [
        ...categories.map((cat) {
          final code = cat['code']!;
          final label = cat['label']!;
          final isSelected = _selectedCategory == code;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () {
                setState(() {
                  _selectedCategory = code;
                  _displayedCount = 30;
                });
              },
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? AppTheme.adminItems : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected ? Colors.black : const Color(0xFFE5E5E5),
                  ),
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected ? Colors.white : Colors.black,
                  ),
                ),
              ),
            ),
          );
        }),
        if (canManage)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => ManageItemCategoriesModal.show(context),
              borderRadius: BorderRadius.circular(16),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.adminItemsTint,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: const Color(0xFF99F6E4),
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.settings_outlined,
                      size: 14,
                      color: Color(0xFF0F766E),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Manage Categories',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDriveTableHeader({required bool isWide}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: isWide ? 20 : 12,
        vertical: 10,
      ),
      color: const Color(0xFFF8FAFC),
      child: Row(
        children: [
          // Name Header
          Expanded(
            flex: isWide ? 4 : 6,
            child: Row(
              children: const [
                Text(
                  'Name',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF475569),
                    letterSpacing: 0.2,
                  ),
                ),
                SizedBox(width: 4),
                Icon(Icons.arrow_downward, size: 13, color: Color(0xFF64748B)),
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
                  color: Color(0xFF475569),
                  letterSpacing: 0.2,
                ),
              ),
            ),
            // Category Header
            const SizedBox(
              width: 130,
              child: Text(
                'Category',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                  letterSpacing: 0.2,
                ),
              ),
            ),
            // Spec / Pack Size Header
            const SizedBox(
              width: 110,
              child: Text(
                'Pack Size',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF475569),
                  letterSpacing: 0.2,
                ),
              ),
            ),
          ],
          // Stock / Quantity Header
          SizedBox(
            width: isWide ? 110 : 90,
            child: Text(
              'Stock',
              textAlign: isWide ? TextAlign.left : TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF475569),
                letterSpacing: 0.2,
              ),
            ),
          ),
          // Action icon header placeholder
          const SizedBox(
            width: 36,
            child: Icon(Icons.more_vert, size: 16, color: Colors.transparent),
          ),
        ],
      ),
    );
  }

  Widget _buildDriveRowItem(
    ItemModel item, {
    required bool isWide,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        hoverColor: const Color(0xFFF1F5F9),
        splashColor: const Color(0xFFE2E8F0),
        onTap:
            onTap ??
            () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ItemDetailScreen(item: item),
                ),
              );
            },
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isWide ? 20 : 12,
            vertical: 10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Leading Icon / Thumbnail + Name
              Expanded(
                flex: isWide ? 4 : 6,
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                          ? Image.network(
                              ApiConstants.resolveImageUrl(item.imageUrl)!,
                              width: 26,
                              height: 26,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  _buildItemMiniThumbnail(item),
                            )
                          : _buildItemMiniThumbnail(item),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.itemName,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF202124),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (!isWide) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${item.itemType.replaceAll('_', ' ')} • ${item.specification}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w400,
                                color: Color(0xFF64748B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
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
                          color: Color(0xFF202124),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(Icons.person, size: 13, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'me',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF3C4043),
                        ),
                      ),
                    ],
                  ),
                ),

                // Category Column
                SizedBox(
                  width: 130,
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          item.itemType == 'PACKAGING'
                              ? 'Packing'
                              : item.itemType.replaceAll('_', ' '),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF334155),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                // Spec / Pack size Column
                SizedBox(
                  width: 110,
                  child: Text(
                    item.specification.isNotEmpty ? item.specification : '-',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],

              // Stock / Qty Column
              SizedBox(
                width: isWide ? 110 : 90,
                child: Text(
                  '${item.quantity.toStringAsFixed(item.quantity.truncateToDouble() == item.quantity ? 0 : 2)} ${item.measurementUnit}',
                  textAlign: isWide ? TextAlign.left : TextAlign.right,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Trailing Action Icon (Google Drive 3-dots)
              SizedBox(
                width: 36,
                child: IconButton(
                  icon: const Icon(Icons.more_vert, size: 18, color: Color(0xFF64748B)),
                  splashRadius: 18,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ItemDetailScreen(item: item),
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

  Widget _buildItemMiniThumbnail(ItemModel item) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.insert_drive_file_outlined,
        size: 16,
        color: Color(0xFF5F6368),
      ),
    );
  }
}
