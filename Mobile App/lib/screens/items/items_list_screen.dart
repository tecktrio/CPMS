import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_filter_menu.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';

import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/cpms_skeleton.dart';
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
  final TextEditingController _categorySearchController =
      TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  String _categorySearchQuery = '';
  bool _stockedCategoriesOnly = false;
  String _selectedCategory = 'ALL';
  String? _splitCategoryCode = 'ALL';
  String? _selectedItemId;
  bool _creatingItem = false;

  // Infinite Scroll Pagination state
  int _displayedCount = 30;
  static const int _pageSize = 20;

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
    if (!_scrollController.hasClients) return;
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
      final matchesSearch =
          item.itemName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          item.specification.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesCat =
          _selectedCategory == 'ALL' || item.itemType == _selectedCategory;
      return matchesSearch && matchesCat;
    }).length;

    if (_displayedCount < filteredCount) {
      setState(() {
        _displayedCount = (_displayedCount + _pageSize).clamp(0, filteredCount);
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
    final canCreate =
        isAdmin || tenant.hasPermission(AppPermissions.itemCreate);
    final canUpdate =
        isAdmin || tenant.hasPermission(AppPermissions.itemUpdate);
    final canDelete =
        isAdmin || tenant.hasPermission(AppPermissions.itemDelete);

    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    final allItems = inventory.items;

    final filteredItems = allItems.where((item) {
      final matchesSearch =
          item.itemName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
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
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.primaryActionGreen,
        foregroundColor: Colors.white,
      ),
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
        backgroundColor: kIsWeb
            ? const Color(0xFF111317)
            : AppTheme.adminCanvas,
        foregroundColor: kIsWeb ? Colors.white : AppTheme.adminInk,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: kIsWeb
              ? const BackButtonIcon()
              : const Icon(
                  Icons.arrow_back,
                  color: AppTheme.adminInk,
                  size: 24,
                ),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: CpmsPageTitle(
          pageTitle,
          icon: Icons.inventory_2_outlined,
          accent: AppTheme.adminItems,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: CpmsToolbarAction(
              label: 'Export',
              icon: const Icon(
                Icons.file_download_outlined,
                color: kIsWeb ? Colors.white : Color(0xFFF3F4F6),
                size: 22,
              ),
              tooltip: 'Export Items',
              onPressed: filteredItems.isEmpty
                  ? null
                  : () {
                      ExportOptionsDialog.show(
                        context,
                        title: 'Export Items List',
                        subtitle:
                            'Export ${filteredItems.length} item(s) as PDF, CSV, or print.',
                        baseFileName:
                            'CPMS-Items-${DateTime.now().millisecondsSinceEpoch}',
                        onGeneratePdf: () => DataExportService.generateItemsPdf(
                          filteredItems,
                          filterLabel: _selectedCategory == 'ALL'
                              ? null
                              : _selectedCategory,
                        ),
                        onGenerateCsv: () async =>
                            DataExportService.generateItemsCsvBytes(
                              filteredItems,
                            ),
                      );
                    },
            ),
          ),

          const CpmsWebNavActions(),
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
              constraints: const BoxConstraints(
                maxWidth: AppTheme.pageMaxWidth,
              ),
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      12,
                      AppTheme.pageHorizontalPadding,
                      12,
                    ),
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
                        if (isAdmin ||
                            tenant.hasPermission(
                              AppPermissions.itemCategoryManage,
                            )) ...[
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () =>
                                ManageItemCategoriesModal.show(context),
                            icon: const Icon(Icons.settings_outlined, size: 16),
                            label: const Text('Manage Categories'),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Summary Metric (Total Items Only - Uber Style)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      AppTheme.pageHorizontalPadding,
                      0,
                      AppTheme.pageHorizontalPadding,
                      12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Color(0xFF20242B),
                              borderRadius: AppTheme.componentCorners,
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'TOTAL ITEMS',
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
                                    if (inventory.isLoadingItems)
                                      const CpmsSkeleton(width: 44, height: 26)
                                    else
                                      Text(
                                        '${allItems.length}',
                                        style: const TextStyle(
                                          fontSize: 26,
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
                                        borderRadius: AppTheme.componentCorners,
                                        border: Border.all(
                                          color: AppTheme.softSurface,
                                        ),
                                      ),
                                      child: const Icon(
                                        Icons.inventory_2_outlined,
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
                      ],
                    ),
                  ),

                  // Items Content
                  Expanded(
                    child: RefreshIndicator(
                      color: Color(0xFFF3F4F6),
                      onRefresh: () async {
                        await Future.wait([
                          inventory.loadItems(),
                          inventory.loadStoreRooms(),
                        ]);
                      },
                      child: inventory.isLoadingItems
                          ? const SkeletonRows()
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
                                            color: Color(0xFFF3F4F6),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Create item master records to begin managing inventory.',
                                          style: TextStyle(
                                            color: AppTheme.secondaryInk,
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
                                    itemCount:
                                        pagedItems.length +
                                        (hasMore
                                            ? 1
                                            : (totalFiltered > 0 ? 1 : 0)),
                                    separatorBuilder: (context, index) =>
                                        const Divider(
                                          height: 1,
                                          thickness: 1,
                                          color: AppTheme.softSurface,
                                        ),
                                    itemBuilder: (context, index) {
                                      if (index < pagedItems.length) {
                                        return _buildDriveRowItem(
                                          pagedItems[index],
                                          isWide: isWide,
                                        );
                                      }
                                      if (hasMore) {
                                        return const SkeletonRows(count: 1);
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 20,
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'All $totalFiltered items loaded',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: AppTheme.muted,
                                              ),
                                            ),
                                            const AppFooter(
                                              topPadding: 16,
                                              bottomPadding: 16,
                                            ),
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

    final categoryCounts = <String, int>{};
    for (final item in allItems) {
      categoryCounts.update(
        item.itemType,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    final catQuery = _categorySearchQuery.toLowerCase();
    final filteredCategories = categories.where((c) {
      final code = c['code']!;
      if (_stockedCategoriesOnly &&
          !allItems.any((item) => code == 'ALL' || item.itemType == code))
        return false;
      return c['label']!.toLowerCase().contains(catQuery) ||
          code.toLowerCase().contains(catQuery);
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
        detailPane = ItemDetailScreen(
          key: ValueKey(selectedItem.itemId),
          item: selectedItem,
          embedded: true,
          onDeleted: () => setState(() => _selectedItemId = null),
          onBack: () => setState(() => _selectedItemId = null),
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
              padding: const EdgeInsets.fromLTRB(AppTheme.pageHorizontalPadding, 16, AppTheme.pageHorizontalPadding, 12),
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
                            if (inventory.isLoadingItems)
                              const CpmsSkeleton(width: 60)
                            else
                              Text(
                                '${categoryItems.length} ${categoryItems.length == 1 ? 'item' : 'items'}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: AppTheme.secondaryInk),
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
                child: inventory.isLoadingItems
                    ? const SkeletonRows()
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
                                  color: AppTheme.secondaryInk,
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
                          color: AppTheme.softSurface,
                        ),
                        itemBuilder: (context, index) {
                          if (index >= visibleItems.length) {
                            return const SkeletonRows(count: 1);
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
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Material types',
                          style: TextStyle(
                            color: AppTheme.ink,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        '${categories.length - 1}',
                        style: const TextStyle(
                          color: AppTheme.secondaryInk,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  CpmsSearchBar(
                    controller: _categorySearchController,
                    hintText: 'Search item types',
                    dark: true,
                    filter: CpmsFilterMenu(
                      label: 'Filter item types',
                      options: const {
                        false: 'All categories',
                        true: 'Categories with items',
                      },
                      value: _stockedCategoriesOnly,
                      onChanged: (value) =>
                          setState(() => _stockedCategoriesOnly = value),
                    ),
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
                      style: OutlinedButton.styleFrom(
          backgroundColor: AppTheme.primaryActionGreen,
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.strongBorder),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppTheme.componentCorners,
                        ),
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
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
                child: inventory.isLoadingItemCategories
                    ? const SkeletonRows()
                    : filteredCategories.isEmpty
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
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
                        itemCount: filteredCategories.length,
                        itemBuilder: (context, index) {
                          final cat = filteredCategories[index];
                          final code = cat['code']!;
                          final label = cat['label']!;
                          final selected = _splitCategoryCode == code;
                          final count = code == 'ALL'
                              ? allItems.length
                              : categoryCounts[code] ?? 0;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: ListTile(
                              minTileHeight: 48,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              minLeadingWidth: 24,
                              horizontalTitleGap: 10,
                              shape: RoundedRectangleBorder(
                                borderRadius: AppTheme.componentCorners,
                                side: BorderSide(
                                  color: selected
                                      ? AppTheme.strongBorder
                                      : Colors.transparent,
                                ),
                              ),
                              selected: selected,
                              selectedColor: AppTheme.ink,
                              selectedTileColor: AppTheme.slackPurple,
                              leading: SizedBox(
                                width: 24,
                                child: Icon(
                                  _materialCategoryIcon(code, label),
                                  size: 21,
                                  color: selected
                                      ? AppTheme.ink
                                      : AppTheme.secondaryInk,
                                ),
                              ),
                              title: Text(
                                label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: AppTheme.ink,
                                ),
                              ),
                              trailing: Text(
                                '$count',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: selected
                                      ? AppTheme.ink
                                      : AppTheme.secondaryInk,
                                ),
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
                            ),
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

  IconData _materialCategoryIcon(String code, String label) {
    final name = '$code $label'.toLowerCase().replaceAll('_', ' ');
    if (code == 'ALL') return Icons.grid_view_rounded;
    if (code == 'RAW_MATERIAL' ||
        name.contains('raw material') ||
        name.contains('ingredient'))
      return Icons.grass_outlined;
    if (code == 'FINISHED_GOOD' ||
        name.contains('finished good') ||
        name.contains('finished product'))
      return Icons.inventory_2_outlined;
    if (code == 'PACKAGING' ||
        name.contains('packag') ||
        name.contains('packing'))
      return Icons.all_inbox_outlined;
    if (name.contains('clean') || name.contains('sanit'))
      return Icons.cleaning_services_outlined;
    if (name.contains('chemical') || name.contains('liquid'))
      return Icons.science_outlined;
    if (name.contains('spare') ||
        name.contains('tool') ||
        name.contains('machine'))
      return Icons.build_outlined;
    if (name.contains('frozen') || name.contains('chilled'))
      return Icons.ac_unit_outlined;
    if (name.contains('work in progress') || name.contains('semi finished'))
      return Icons.precision_manufacturing_outlined;
    if (name.contains('consumable')) return Icons.shopping_basket_outlined;
    if (name.contains('waste') || name.contains('scrap'))
      return Icons.recycling_outlined;
    return Icons.label_outline_rounded;
  }

  Widget _buildSearchBar() {
    final categories = context.watch<InventoryProvider>().itemCategories;
    return CpmsSearchBar(
      filter: CpmsFilterMenu(
        label: 'Filter items by category',
        options: {
          'ALL': 'All materials',
          if (categories.isEmpty) ...{
            'RAW_MATERIAL': 'Raw Materials',
            'FINISHED_GOOD': 'Finished Goods',
            'PACKAGING': 'Packing Materials',
          },
          for (final category in categories) category.code: category.label,
        },
        value: _selectedCategory,
        onChanged: (value) => setState(() {
          _selectedCategory = value;
          if (_splitCategoryCode != null) _splitCategoryCode = value;
          _displayedCount = 30;
        }),
      ),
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

  Widget _buildDriveTableHeader({required bool isWide}) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isWide ? 20 : 12, vertical: 10),
      color: AppTheme.softSurface,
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
            // Category Header
            const SizedBox(
              width: 130,
              child: Text(
                'Category',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.secondaryInk,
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
                  color: AppTheme.secondaryInk,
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
                color: AppTheme.secondaryInk,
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
        hoverColor: AppTheme.softSurface,
        splashColor: AppTheme.workspaceBorder,
        onTap:
            onTap ??
            () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item)),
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
                      borderRadius: AppTheme.componentCorners,
                      child:
                          (item.imageUrl != null && item.imageUrl!.isNotEmpty)
                          ? Image.network(
                              ApiConstants.resolveImageUrl(item.imageUrl)!,
                              width: 26,
                              frameBuilder: CpmsSkeleton.imageFrame(26),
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
                              color: AppTheme.ink,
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
                                color: AppTheme.secondaryInk,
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

                // Category Column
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
                          color: AppTheme.softSurface,
                          borderRadius: AppTheme.componentCorners,
                        ),
                        child: Text(
                          item.itemType == 'PACKAGING'
                              ? 'Packing'
                              : item.itemType.replaceAll('_', ' '),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.ink,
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
                      color: AppTheme.secondaryInk,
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
                    color: AppTheme.ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              // Trailing Action Icon (Google Drive 3-dots)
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
        color: AppTheme.softSurface,
        borderRadius: AppTheme.componentCorners,
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.insert_drive_file_outlined,
        size: 16,
        color: AppTheme.muted,
      ),
    );
  }
}
