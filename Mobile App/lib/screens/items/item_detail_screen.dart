import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../widgets/cpms_skeleton.dart';
import '../../widgets/cpms_export_button.dart';
import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_page_route.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';

import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/app_footer.dart';
import 'edit_item_screen.dart';

class ItemDetailScreen extends StatefulWidget {
  final ItemModel item;
  final bool embedded;
  final VoidCallback? onBack;
  final VoidCallback? onDeleted;

  const ItemDetailScreen({
    super.key,
    required this.item,
    this.embedded = false,
    this.onBack,
    this.onDeleted,
  });

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  bool _isUploadingImage = false;
  bool _editing = false;

  Future<void> _updateItemImage(String itemId) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      final filename = picked.name;

      if (!mounted) return;
      final inventory = context.read<InventoryProvider>();

      setState(() => _isUploadingImage = true);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              SizedBox(width: 12),
              Text('Uploading item image to AWS S3...'),
            ],
          ),
          duration: Duration(seconds: 2),
        ),
      );

      final ok = await inventory.updateItemImage(itemId, bytes, filename);
      if (mounted) {
        setState(() => _isUploadingImage = false);
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Item image updated successfully!'),
              backgroundColor: AppTheme.ink,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(inventory.errorMessage ?? 'Image update failed'),
              backgroundColor: Colors.red.shade700,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingImage = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to select image: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  void _confirmDelete(ItemModel item) {
    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: Text(
          'Delete Item: ${item.itemName}?',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.black,
          ),
        ),
        content: Text(
          'Are you sure you want to permanently delete "${item.itemName}"? The item can only be deleted if no other records reference it.',
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.secondaryInk,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'Cancel',
              style: TextStyle(
                color: AppTheme.secondaryInk,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final inventory = context.read<InventoryProvider>();
              final ok = await inventory.deleteItem(item.itemId);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Item deleted successfully'
                          : (inventory.errorMessage ?? 'Delete failed'),
                    ),
                    backgroundColor: ok ? AppTheme.ink : Colors.red.shade700,
                  ),
                );
                if (ok) {
                  if (widget.embedded) {
                    widget.onDeleted?.call();
                  } else {
                    Navigator.pop(context);
                  }
                }
              }
            },
            child: const Text(
              'Delete',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  String _resolveItemType(ItemModel item) {
    if (item.itemType == 'FINISHED_GOOD') return 'Finished Unit';
    if (item.itemType == 'RAW_MATERIAL') return 'Raw Material';
    if (item.itemType == 'PACKAGING') return 'Packing Material';
    return item.itemType.replaceAll('_', ' ');
  }

  String _resolveQuantity(ItemModel item) {
    return item.quantity.toStringAsFixed(
      item.quantity.truncateToDouble() == item.quantity ? 0 : 2,
    );
  }

  String _resolveUnit(ItemModel item) {
    return item.measurementUnit.replaceAll('_', ' ');
  }

  String _resolvePackingMaterial(ItemModel item) {
    final material = item.resolvedPackingMaterial;
    return material.isEmpty ? '-' : material;
  }

  Widget _buildMetaStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.muted,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppTheme.ink,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final tenant = context.watch<TenantProvider>();
    final isAdmin = tenant.isTenantAdmin;
    final canUpdate =
        isAdmin || tenant.hasPermission(AppPermissions.itemUpdate);
    final canDelete =
        isAdmin || tenant.hasPermission(AppPermissions.itemDelete);

    final currentItem = inventory.items.firstWhere(
      (i) => i.itemId == widget.item.itemId,
      orElse: () => widget.item,
    );

    if (widget.embedded && _editing) {
      return EditItemScreen(
        item: currentItem,
        embedded: true,
        onClose: (updated) {
          setState(() => _editing = false);
          if (updated) inventory.loadItems(silent: true);
        },
      );
    }

    final hasImage =
        currentItem.imageUrl != null && currentItem.imageUrl!.isNotEmpty;

    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    // Photo Box Widget
    final photoBox = hasImage
        ? Container(
            width: isWide ? 160 : double.infinity,
            height: 160,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Stack(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: Image.network(
                    ApiConstants.resolveImageUrl(currentItem.imageUrl)!,
                    width: double.infinity,
                    frameBuilder: CpmsSkeleton.imageFrame(double.infinity),
                    height: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) => const Center(
                      child: Icon(
                        Icons.broken_image_outlined,
                        color: AppTheme.muted,
                        size: 36,
                      ),
                    ),
                  ),
                ),
                if (canUpdate)
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: _isUploadingImage
                            ? null
                            : () => _updateItemImage(currentItem.itemId),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.camera_alt,
                                color: Colors.white,
                                size: 12,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Edit',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          )
        : InkWell(
            onTap: canUpdate && !_isUploadingImage
                ? () => _updateItemImage(currentItem.itemId)
                : null,
            borderRadius: BorderRadius.circular(14),
            child: CustomPaint(
              painter: DashedBorderPainter(
                color: AppTheme.strongBorder,
                strokeWidth: 1.5,
                radius: 14,
              ),
              child: Container(
                width: isWide ? 160 : double.infinity,
                height: 160,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 20,
                ),
                alignment: Alignment.center,
                child: _isUploadingImage
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.softSurface,
                            ),
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.camera_alt_outlined,
                              color: AppTheme.secondaryInk,
                              size: 20,
                            ),
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Add Item Photo',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.ink,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'JPEG, PNG up to 10MB',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.muted,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          );

    // Metadata Stats Row Widget
    final statsRow = isWide
        ? Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildMetaStat('ITEM TYPE', _resolveItemType(currentItem)),
              _buildMetaStat('QUANTITY', _resolveQuantity(currentItem)),
              _buildMetaStat('UNIT', _resolveUnit(currentItem)),
              _buildMetaStat(
                'PACKING MATERIAL',
                _resolvePackingMaterial(currentItem),
              ),
            ],
          )
        : Wrap(
            spacing: 24,
            runSpacing: 14,
            children: [
              _buildMetaStat('ITEM TYPE', _resolveItemType(currentItem)),
              _buildMetaStat('QUANTITY', _resolveQuantity(currentItem)),
              _buildMetaStat('UNIT', _resolveUnit(currentItem)),
              _buildMetaStat(
                'PACKING MATERIAL',
                _resolvePackingMaterial(currentItem),
              ),
            ],
          );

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
        leading: widget.onBack != null
            ? BackButton(onPressed: widget.onBack)
            : widget.embedded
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
        title: CpmsPageTitle(
          currentItem.itemName,
          icon: Icons.inventory_2_outlined,
          accent: AppTheme.adminItems,
        ),
        actions: [
          CpmsExportButton(
            title: currentItem.itemName,
            headers: const [
              'Item',
              'Type',
              'Specification',
              'Unit',
              'Available stock',
            ],
            rows: [
              [
                currentItem.itemName,
                _resolveItemType(currentItem),
                currentItem.specification,
                _resolveUnit(currentItem),
                '${currentItem.totalAvailableStock}',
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
              inventory.loadItems();
              inventory.loadStoreRooms();
            },
          ),
          const CpmsWebNavActions(),
        ],
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: AppTheme.softSurface),
        ),
      ),
      body: RefreshIndicator(
        color: Colors.black,
        onRefresh: () async {
          await Future.wait([
            inventory.loadItems(),
            inventory.loadStoreRooms(),
            inventory.loadStockBatches(),
          ]);
        },
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppTheme.pageHorizontalPadding,
                vertical: 24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 1. Top Hero Card
                  Container(
                    key: const ValueKey('item-overview'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.workspaceBorder),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              photoBox,
                              const SizedBox(width: 28),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      currentItem.itemName,
                                      style: const TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.ink,
                                        letterSpacing: -0.5,
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    statsRow,
                                  ],
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Center(child: photoBox),
                              const SizedBox(height: 20),
                              Text(
                                currentItem.itemName,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.ink,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              const SizedBox(height: 18),
                              statsRow,
                            ],
                          ),
                  ),

                  const SizedBox(height: 16),

                  // 2. Description Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.workspaceBorder),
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
                        const Row(
                          children: [
                            Icon(
                              Icons.description_outlined,
                              size: 18,
                              color: AppTheme.secondaryInk,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'DESCRIPTION',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.ink,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Text(
                          currentItem.description.isNotEmpty
                              ? currentItem.description
                              : 'No description provided.',
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.5,
                            color: currentItem.description.isNotEmpty
                                ? AppTheme.ink
                                : AppTheme.muted,
                            fontWeight: currentItem.description.isNotEmpty
                                ? FontWeight.w500
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 3. Ingredients Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.workspaceBorder),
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
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.science_outlined,
                                  size: 18,
                                  color: AppTheme.secondaryInk,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'INGREDIENTS',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ink,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ],
                            ),
                            if (currentItem.hasIngredients)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.softSurface,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: AppTheme.workspaceBorder,
                                  ),
                                ),
                                child: Text(
                                  '${currentItem.ingredients.length} ${currentItem.ingredients.length == 1 ? 'Raw Material' : 'Raw Materials'}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ink,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (!currentItem.hasIngredients)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: AppTheme.softSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: const Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.info_outline,
                                  size: 20,
                                  color: AppTheme.muted,
                                ),
                                SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'This item does not contain ingredients (Standalone / Raw Material).',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.secondaryInk,
                                        ),
                                      ),
                                      SizedBox(height: 3),
                                      Text(
                                        'No bill of materials (BOM) or ingredient formulations are attached to this item profile.',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w400,
                                          color: AppTheme.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (currentItem.ingredients.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.softSurface,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: const Text(
                              'No raw materials assigned as ingredients yet. Tap Edit Item Details to select ingredients.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.secondaryInk,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          )
                        else
                          ...currentItem.ingredients.map((ing) {
                            final match = inventory.items.where(
                              (i) => i.itemId == ing.itemId,
                            );
                            final ingItem = match.isNotEmpty
                                ? match.first
                                : null;
                            final ingName = ingItem != null
                                ? ingItem.itemName
                                : 'Unknown Raw Material';
                            final ingType = ingItem != null
                                ? ingItem.itemType.replaceAll('_', ' ')
                                : 'RAW MATERIAL';
                            final ingSpecification =
                                ingItem?.specification ?? '';
                            final ingUnit = ing.unit.isNotEmpty
                                ? ing.unit.toUpperCase()
                                : (ingItem != null
                                      ? ingItem.measurementUnit.toUpperCase()
                                      : '');
                            final formattedQty = ing.quantity.toStringAsFixed(
                              ing.quantity.truncateToDouble() == ing.quantity
                                  ? 0
                                  : 2,
                            );

                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFAFAFA),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppTheme.softSurface),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: AppTheme.workspaceBorder,
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(
                                      Icons.eco_outlined,
                                      size: 18,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ingName,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.black,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          ingSpecification.isNotEmpty
                                              ? '$ingType • $ingSpecification'
                                              : ingType,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.secondaryInk,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: AppTheme.workspaceBorder,
                                      ),
                                    ),
                                    child: Text(
                                      '$formattedQty $ingUnit',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 4. Management Actions
                  if (canUpdate || canDelete) ...[
                    const Text(
                      'MANAGEMENT ACTIONS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.secondaryInk,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Buttons Row Aligned to Right
                    Wrap(
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            if (canUpdate)
                              ElevatedButton.icon(
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 16,
                                  color: Colors.white,
                                ),
                                label: const Text(
                                  'Edit Item Details',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.adminItems,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 14,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () async {
                                  if (widget.embedded) {
                                    setState(() => _editing = true);
                                    return;
                                  }
                                  final inv = context.read<InventoryProvider>();
                                  final updated = await Navigator.push<bool>(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          EditItemScreen(item: currentItem),
                                    ),
                                  );
                                  if (updated == true) {
                                    inv.loadItems(silent: true);
                                  }
                                },
                              ),
                            if (canDelete)
                              OutlinedButton.icon(
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 16,
                                  color: Color(0xFFEF4444),
                                ),
                                label: const Text(
                                  'Delete Item',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFEF4444),
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFFEF4444),
                                  elevation: 0,
                                  side: const BorderSide(
                                    color: Color(0xFFFECACA),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 14,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () => _confirmDelete(currentItem),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],
                  const AppFooter(topPadding: 16, bottomPadding: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double gap;
  final double dash;
  final double radius;

  DashedBorderPainter({
    this.color = AppTheme.strongBorder,
    this.strokeWidth = 1.5,
    this.dash = 6,
    this.gap = 4,
    this.radius = 16,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(
        strokeWidth / 2,
        strokeWidth / 2,
        size.width - strokeWidth,
        size.height - strokeWidth,
      ),
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);

    final metrics = path.computeMetrics();
    for (final metric in metrics) {
      double distance = 0.0;
      while (distance < metric.length) {
        final len = (distance + dash <= metric.length)
            ? dash
            : metric.length - distance;
        final extractPath = metric.extractPath(distance, distance + len);
        canvas.drawPath(extractPath, paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant DashedBorderPainter oldDelegate) =>
      color != oldDelegate.color || radius != oldDelegate.radius;
}
