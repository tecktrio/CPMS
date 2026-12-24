import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../widgets/cpms_filter_menu.dart';
import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_page_route.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/cpms_search_bar.dart';
import 'manage_item_categories_modal.dart';
import 'manage_packaging_materials_modal.dart';

class EditItemScreen extends StatefulWidget {
  final ItemModel item;
  final bool embedded;
  final ValueChanged<bool>? onClose;

  const EditItemScreen({
    super.key,
    required this.item,
    this.embedded = false,
    this.onClose,
  });

  @override
  State<EditItemScreen> createState() => _EditItemScreenState();
}

class _EditItemScreenState extends State<EditItemScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _quantityController;
  late final TextEditingController _descriptionController;
  final TextEditingController _ingredientSearchController =
      TextEditingController();
  late final TextEditingController _customPackageMaterialController;

  static const List<String> _packageMaterialOptions = [
    'Duplex',
    'Rider',
    'Pouches with rider',
    'Pouches',
    'Bucket',
    'Tub',
    'Custom',
  ];
  late String _selectedPackageMaterial;
  bool _hasMatchedAsyncMaterials = false;

  late bool _hasIngredients;
  late List<String> _selectedIngredientIds;
  final Map<String, TextEditingController> _qtyControllers = {};
  String _ingredientSearchQuery = '';
  String _ingredientFilter = 'all';

  late String _selectedItemType;
  late String _selectedUnit;
  bool _isSaving = false;

  XFile? _newPickedImage;
  Uint8List? _newPickedImageBytes;
  bool _imageMarkedForRemoval = false;

  final List<Map<String, String>> _itemTypes = [
    {'value': 'FINISHED_GOOD', 'label': 'Finished Goods'},
    {'value': 'RAW_MATERIAL', 'label': 'Raw Materials'},
    {'value': 'PACKAGING', 'label': 'Packing Materials'},
  ];

  final List<Map<String, String>> _units = [
    {'value': 'GRAM', 'label': 'GRAM (G)', 'abbr': 'G'},
    {'value': 'KILOGRAM', 'label': 'KILOGRAM (KG)', 'abbr': 'KG'},
    {'value': 'LITRE', 'label': 'LITRE (L)', 'abbr': 'L'},
    {'value': 'MILLILITRE', 'label': 'MILLILITRE (ML)', 'abbr': 'ML'},
    {'value': 'PIECE', 'label': 'PIECE (PC)', 'abbr': 'PC'},
  ];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.item.itemName);
    final q = widget.item.quantity;
    _quantityController = TextEditingController(
      text: q.toStringAsFixed(q.truncateToDouble() == q ? 0 : 2),
    );
    _descriptionController = TextEditingController(
      text: widget.item.description,
    );
    _hasIngredients = widget.item.hasIngredients;
    _selectedIngredientIds = widget.item.ingredients
        .map((i) => i.itemId)
        .toList();
    for (final ing in widget.item.ingredients) {
      final qtyStr = ing.quantity.toStringAsFixed(
        ing.quantity.truncateToDouble() == ing.quantity ? 0 : 2,
      );
      _qtyControllers[ing.itemId] = TextEditingController(text: qtyStr);
    }

    // Normalizing item type
    _selectedItemType = widget.item.itemType;
    if (!_itemTypes.any((t) => t['value'] == _selectedItemType)) {
      _itemTypes.add({
        'value': _selectedItemType,
        'label': _selectedItemType.replaceAll('_', ' ').toUpperCase(),
      });
    }

    // Normalizing unit
    _selectedUnit = widget.item.measurementUnit.toUpperCase();
    if (_selectedUnit == 'KG') _selectedUnit = 'KILOGRAM';
    if (_selectedUnit == 'L') _selectedUnit = 'LITRE';
    if (_selectedUnit == 'PC') _selectedUnit = 'PIECE';
    if (!_units.any((u) => u['value'] == _selectedUnit)) {
      _units.add({
        'value': _selectedUnit,
        'label': _selectedUnit,
        'abbr': _selectedUnit,
      });
    }

    final packingMaterial = widget.item.resolvedPackingMaterial;
    final matchedPreset = _packageMaterialOptions
        .where((opt) => opt != 'Custom')
        .firstWhere(
          (opt) => opt.toLowerCase() == packingMaterial.toLowerCase(),
          orElse: () => '',
        );

    _selectedPackageMaterial = matchedPreset;
    if (packingMaterial.isNotEmpty && matchedPreset.isEmpty) {
      _selectedPackageMaterial = 'Custom';
    }
    _customPackageMaterialController = TextEditingController(
      text: packingMaterial,
    );
    _hasMatchedAsyncMaterials = packingMaterial.isEmpty;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final inv = context.read<InventoryProvider>();
      inv.loadItemCategories(silent: true);
      inv.loadPackagingMaterials(silent: true);
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _quantityController.dispose();
    _descriptionController.dispose();
    _ingredientSearchController.dispose();
    _customPackageMaterialController.dispose();
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        setState(() {
          _newPickedImage = picked;
          _newPickedImageBytes = bytes;
          _imageMarkedForRemoval = false;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to select image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _saveChanges() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);
    final inventory = context.read<InventoryProvider>();

    try {
      String? finalImageUrl;

      // Handle image update or removal
      if (_newPickedImageBytes != null && _newPickedImage != null) {
        finalImageUrl = await inventory.uploadItemImage(
          _newPickedImageBytes!,
          _newPickedImage!.name,
        );
      } else if (_imageMarkedForRemoval) {
        finalImageUrl = '';
      }

      final ingredientsPayload = _selectedIngredientIds.map((id) {
        final ctrl = _qtyControllers[id];
        final qty = (ctrl != null)
            ? (double.tryParse(ctrl.text.trim()) ?? 1.0)
            : 1.0;
        return ItemIngredientModel(itemId: id, quantity: qty);
      }).toList();

      final packingMaterial = _selectedPackageMaterial == 'Custom'
          ? _customPackageMaterialController.text.trim()
          : _selectedPackageMaterial;
      String finalItemName = _nameController.text.trim();
      if ((_selectedItemType == 'PACKAGING' || finalItemName.isEmpty) &&
          packingMaterial.isNotEmpty) {
        finalItemName = packingMaterial;
      }

      if (finalItemName.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please provide an item name or select a packing material.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        setState(() => _isSaving = false);
        return;
      }

      final ok = await inventory.updateItem(
        itemId: widget.item.itemId,
        itemName: finalItemName,
        itemType: _selectedItemType,
        measurementUnit: _selectedUnit,
        packingMaterial: packingMaterial,
        quantity: double.tryParse(_quantityController.text.trim()) ?? 1.0,
        reorderThreshold: widget.item.reorderThresholdQuantity,
        description: _descriptionController.text.trim(),
        hasIngredients: _hasIngredients,
        ingredients: _hasIngredients ? ingredientsPayload : [],
        imageUrl: finalImageUrl,
      );

      if (!mounted) return;
      setState(() => _isSaving = false);

      if (ok) {
        if (widget.embedded) {
          widget.onClose?.call(true);
        } else {
          Navigator.pop(context, true);
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(inventory.errorMessage ?? 'Failed to update item.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving changes: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _confirmDelete() {
    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: Text(
          'Delete Item: ${widget.item.itemName}?',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          'Are you sure you want to permanently delete "${widget.item.itemName}"? The item can only be deleted if no other records reference it.',
          style: const TextStyle(fontSize: 14, color: AppTheme.secondaryInk),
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
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final inventory = context.read<InventoryProvider>();
              final ok = await inventory.deleteItem(widget.item.itemId);
              if (mounted) {
                if (ok) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Item deleted successfully'),
                      backgroundColor: AppTheme.ink,
                    ),
                  );
                  if (widget.embedded) {
                    widget.onClose?.call(true);
                  } else {
                    Navigator.pop(context, true);
                  }
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        inventory.errorMessage ?? 'Failed to delete item',
                      ),
                      backgroundColor: Colors.red,
                    ),
                  );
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

  Widget _buildFieldLabel(
    String label, {
    bool isRequired = false,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        children: [
          RichText(
            text: TextSpan(
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppTheme.secondaryInk,
                letterSpacing: 0.5,
              ),
              children: [
                TextSpan(text: label),
                if (isRequired)
                  const TextSpan(
                    text: ' *',
                    style: TextStyle(
                      color: Color(0xFFEF4444),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    String? hintText,
    Widget? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: AppTheme.strongBorder,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AppTheme.softSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.workspaceBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.workspaceBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: AppTheme.ink, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFEF4444)),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Color(0xFFEF4444), width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasExistingImage =
        widget.item.imageUrl != null && widget.item.imageUrl!.isNotEmpty;
    final showImage =
        (_newPickedImageBytes != null) ||
        (hasExistingImage && !_imageMarkedForRemoval);

    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    final initialLetter = widget.item.itemName.trim().isNotEmpty
        ? widget.item.itemName.trim()[0].toUpperCase()
        : 'A';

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
        leading: IconButton(
          icon: kIsWeb
              ? const BackButtonIcon()
              : const Icon(
                  Icons.arrow_back,
                  color: AppTheme.adminInk,
                  size: 24,
                ),
          onPressed: () {
            if (widget.embedded) {
              widget.onClose?.call(false);
            } else {
              Navigator.pop(context);
            }
          },
        ),
        titleSpacing: 0,
        title: const CpmsPageTitle(
          'Edit item',
          icon: Icons.edit_outlined,
          accent: AppTheme.adminItems,
        ),
        actions: [
          if (!kIsWeb && !widget.embedded)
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppTheme.pageMaxWidth),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AppTheme.pageHorizontalPadding,
              24,
              AppTheme.pageHorizontalPadding,
              32,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Page Header Title & Subtitle
                  const Text(
                    'Edit Item',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.ink,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Update item master specifications, packaging configurations, and units.',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.secondaryInk,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Main Card Container
                  Container(
                    width: double.infinity,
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Top Section: Avatar Box & Item Name / Category Row
                              if (isWide)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildAvatarBadge(showImage, initialLetter),
                                    const SizedBox(width: 24),
                                    Expanded(
                                      child: _buildNameAndCategoryFields(),
                                    ),
                                  ],
                                )
                              else
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Center(
                                      child: _buildAvatarBadge(
                                        showImage,
                                        initialLetter,
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    _buildNameAndCategoryFields(),
                                  ],
                                ),

                              const SizedBox(height: 18),

                              // Description Field
                              _buildFieldLabel('DESCRIPTION'),
                              TextFormField(
                                controller: _descriptionController,
                                maxLines: 2,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: AppTheme.ink,
                                ),
                                decoration: _buildInputDecoration(
                                  hintText: 'Enter item description...',
                                ),
                              ),

                              const SizedBox(height: 18),

                              _buildPackagingMaterialFields(isWide),

                              const SizedBox(height: 18),

                              // Quantity & Unit Row
                              if (isWide)
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: _buildQuantityField()),
                                    const SizedBox(width: 16),
                                    Expanded(child: _buildUnitDropdown()),
                                  ],
                                )
                              else
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildQuantityField(),
                                    const SizedBox(height: 16),
                                    _buildUnitDropdown(),
                                  ],
                                ),

                              const SizedBox(height: 18),

                              // Ingredients Checkbox Card
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppTheme.workspaceBorder,
                                  ),
                                ),
                                child: InkWell(
                                  onTap: () {
                                    setState(() {
                                      _hasIngredients = !_hasIngredients;
                                      if (!_hasIngredients) {
                                        _selectedIngredientIds.clear();
                                      }
                                    });
                                  },
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: 24,
                                        height: 24,
                                        child: Checkbox(
                                          value: _hasIngredients,
                                          activeColor: AppTheme.ink,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          onChanged: (val) {
                                            setState(() {
                                              _hasIngredients = val ?? false;
                                              if (!_hasIngredients) {
                                                _selectedIngredientIds.clear();
                                              }
                                            });
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: const [
                                            Text(
                                              'Ingredients',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.ink,
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Check to select raw material items used as ingredients',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w400,
                                                color: AppTheme.secondaryInk,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Ingredients Expansion Selection Area
                              if (_hasIngredients) ...[
                                const SizedBox(height: 16),
                                _buildIngredientsSelector(),
                              ],
                            ],
                          ),
                        ),

                        // Card Bottom Actions Divider & Row
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 16,
                          ),
                          decoration: const BoxDecoration(
                            border: Border(
                              top: BorderSide(color: AppTheme.softSurface),
                            ),
                          ),
                          child: Wrap(
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            children: [
                              // Delete Item Button
                              InkWell(
                                onTap: _confirmDelete,
                                borderRadius: BorderRadius.circular(6),
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 8,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                        color: Color(0xFFEF4444),
                                      ),
                                      SizedBox(width: 6),
                                      Text(
                                        'Delete Item',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFEF4444),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),

                              // Cancel and Save Changes Buttons
                              Wrap(
                                runSpacing: 8,
                                alignment: WrapAlignment.end,
                                children: [
                                  OutlinedButton(
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppTheme.ink,
                                      elevation: 0,
                                      side: const BorderSide(
                                        color: AppTheme.workspaceBorder,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 14,
                                      ),
                                      shape: const StadiumBorder(),
                                    ),
                                    onPressed: () {
                                      if (widget.embedded) {
                                        widget.onClose?.call(false);
                                      } else {
                                        Navigator.pop(context);
                                      }
                                    },
                                    child: const Text(
                                      'Cancel',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  ElevatedButton(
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
                                    onPressed: _isSaving ? null : _saveChanges,
                                    child: _isSaving
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Icons.check,
                                                size: 16,
                                                color: Colors.white,
                                              ),
                                              SizedBox(width: 6),
                                              Text(
                                                'Save Changes',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Page Footer
                  const Center(
                    child: Text(
                      'Developed by Bigburry Hypersystems',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.muted,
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

  Widget _buildAvatarBadge(bool showImage, String initialLetter) {
    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppTheme.softSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.workspaceBorder),
              ),
              alignment: Alignment.center,
              child: showImage
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: _newPickedImageBytes != null
                          ? Image.memory(
                              _newPickedImageBytes!,
                              width: 88,
                              height: 88,
                              fit: BoxFit.cover,
                            )
                          : Image.network(
                              ApiConstants.resolveImageUrl(
                                widget.item.imageUrl,
                              )!,
                              width: 88,
                              frameBuilder: CpmsSkeleton.imageFrame(88),
                              height: 88,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Text(
                                    initialLetter,
                                    style: const TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                            ),
                    )
                  : Text(
                      initialLetter,
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.ink,
                      ),
                    ),
            ),
            Positioned(
              bottom: -4,
              right: -4,
              child: GestureDetector(
                onTap: _pickImage,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppTheme.ink,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 4,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(Icons.edit, size: 13, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Click badge to update photo',
          style: TextStyle(
            fontSize: 11,
            color: AppTheme.secondaryInk,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildNameAndCategoryFields() {
    final screenWidth = MediaQuery.of(context).size.width;
    final isWide = screenWidth >= 700;

    final nameField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel('ITEM NAME', isRequired: true),
        TextFormField(
          controller: _nameController,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: _buildInputDecoration(
            prefixIcon: const Icon(
              Icons.local_offer_outlined,
              size: 18,
              color: AppTheme.muted,
            ),
          ),
          validator: (val) {
            if (val == null || val.trim().isEmpty) {
              return 'Item name is required';
            }
            return null;
          },
        ),
      ],
    );

    final categoryField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel(
          'ITEM TYPE / CATEGORY',
          isRequired: true,
          trailing: Consumer<TenantProvider>(
            builder: (context, tenant, _) {
              final canManage =
                  tenant.isTenantAdmin ||
                  tenant.hasPermission(AppPermissions.itemCategoryManage);
              if (!canManage) return const SizedBox.shrink();
              return InkWell(
                onTap: () => ManageItemCategoriesModal.show(context),
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.settings_outlined,
                        size: 13,
                        color: AppTheme.secondaryInk,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Manage Categories',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Consumer<InventoryProvider>(
          builder: (context, inventory, _) {
            if (inventory.isLoadingItemCategories)
              return const CpmsSkeleton(height: 46);
            final categoryOptions = <Map<String, String>>[];
            if (inventory.itemCategories.isNotEmpty) {
              for (final c in inventory.itemCategories) {
                categoryOptions.add({'value': c.code, 'label': c.label});
              }
            } else {
              categoryOptions.addAll(_itemTypes);
            }

            if (!categoryOptions.any((c) => c['value'] == _selectedItemType)) {
              categoryOptions.insert(0, {
                'value': _selectedItemType,
                'label': _selectedItemType.replaceAll('_', ' ').toUpperCase(),
              });
            }

            return DropdownButtonFormField<String>(
              key: ValueKey('edit_item_type_$_selectedItemType'),
              initialValue: _selectedItemType,
              icon: const Icon(
                Icons.keyboard_arrow_down,
                color: AppTheme.secondaryInk,
              ),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.ink,
              ),
              decoration: _buildInputDecoration(),
              items: categoryOptions
                  .map(
                    (type) => DropdownMenuItem(
                      value: type['value'],
                      child: Text(type['label']!),
                    ),
                  )
                  .toList(),
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _selectedItemType = val;
                    if (val == 'PACKAGING') {
                      if (_selectedPackageMaterial == 'Custom') {
                        if (_customPackageMaterialController.text
                            .trim()
                            .isNotEmpty) {
                          _nameController.text =
                              _customPackageMaterialController.text.trim();
                        }
                      } else if (_selectedPackageMaterial.isNotEmpty) {
                        _nameController.text = _selectedPackageMaterial;
                      }
                    }
                  });
                }
              },
            );
          },
        ),
      ],
    );

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: nameField),
          const SizedBox(width: 16),
          Expanded(child: categoryField),
        ],
      );
    } else {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [nameField, const SizedBox(height: 16), categoryField],
      );
    }
  }

  Widget _buildPackagingMaterialFields(bool isWide) {
    return Consumer<InventoryProvider>(
      builder: (context, inventory, _) {
        if (inventory.isLoadingPackagingMaterials)
          return const CpmsSkeleton(height: 46);
        final materialOptions = <String>[''];
        if (inventory.packagingMaterials.isNotEmpty) {
          for (final m in inventory.packagingMaterials) {
            if (!materialOptions.contains(m.name)) {
              materialOptions.add(m.name);
            }
          }
        } else {
          materialOptions.addAll(_packageMaterialOptions);
        }
        if (!materialOptions.contains('Custom')) {
          materialOptions.add('Custom');
        }

        if (!_hasMatchedAsyncMaterials &&
            inventory.packagingMaterials.isNotEmpty) {
          final currentName = widget.item.resolvedPackingMaterial.toLowerCase();
          final match = inventory.packagingMaterials.firstWhere(
            (m) => m.name.toLowerCase() == currentName,
            orElse: () => PackagingMaterialModel(
              materialId: '',
              name: '',
              isPreset: false,
            ),
          );
          if (match.name.isNotEmpty) {
            _selectedPackageMaterial = match.name;
          }
          _hasMatchedAsyncMaterials = true;
        }

        if (!materialOptions.contains(_selectedPackageMaterial)) {
          _customPackageMaterialController.text = _selectedPackageMaterial;
          _selectedPackageMaterial = 'Custom';
        }

        final dropdown = _buildPackagingMaterialDropdown(materialOptions);
        final showCustomField = _selectedPackageMaterial == 'Custom';
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: dropdown),
              if (showCustomField) ...[
                const SizedBox(width: 16),
                Expanded(child: _buildCustomPackagingMaterialField()),
              ],
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            dropdown,
            if (showCustomField) ...[
              const SizedBox(height: 16),
              _buildCustomPackagingMaterialField(),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPackagingMaterialDropdown(List<String> materialOptions) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel(
          'PACKING MATERIAL',
          trailing: Consumer<TenantProvider>(
            builder: (context, tenant, _) {
              final canManage =
                  tenant.isTenantAdmin ||
                  tenant.hasPermission(
                    AppPermissions.packagingMaterialManage,
                  ) ||
                  tenant.hasPermission(AppPermissions.itemCategoryManage);
              if (!canManage) return const SizedBox.shrink();
              return InkWell(
                onTap: () => ManagePackagingMaterialsModal.show(context),
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.settings_outlined,
                        size: 13,
                        color: AppTheme.secondaryInk,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'Manage Materials',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        DropdownButtonFormField<String>(
          key: ValueKey('edit_pkg_mat_$_selectedPackageMaterial'),
          initialValue: _selectedPackageMaterial,
          icon: const Icon(
            Icons.keyboard_arrow_down,
            color: AppTheme.secondaryInk,
          ),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: _buildInputDecoration(),
          items: materialOptions
              .map(
                (opt) => DropdownMenuItem(
                  value: opt,
                  child: Text(opt.isEmpty ? 'None' : opt),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedPackageMaterial = val;
                _hasMatchedAsyncMaterials = true;
                if (_selectedItemType == 'PACKAGING') {
                  if (val == 'Custom') {
                    _nameController.text = _customPackageMaterialController.text
                        .trim();
                  } else if (val.isNotEmpty) {
                    _nameController.text = val;
                  }
                } else if (_nameController.text.trim().isEmpty) {
                  if (val != 'Custom') {
                    _nameController.text = val;
                  }
                }
              });
            }
          },
        ),
      ],
    );
  }

  Widget _buildCustomPackagingMaterialField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel('CUSTOM PACKING MATERIAL', isRequired: true),
        TextFormField(
          controller: _customPackageMaterialController,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: _buildInputDecoration(
            prefixIcon: const Icon(
              Icons.notes,
              size: 18,
              color: AppTheme.muted,
            ),
          ),
          onChanged: (text) {
            if (_selectedPackageMaterial == 'Custom' &&
                _selectedItemType == 'PACKAGING') {
              _nameController.text = text.trim();
            }
          },
          validator: (val) {
            if (_selectedPackageMaterial == 'Custom' &&
                (val == null || val.trim().isEmpty)) {
              return 'Packing material name is required';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildQuantityField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel('QUANTITY', isRequired: true),
        TextFormField(
          controller: _quantityController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: _buildInputDecoration(
            prefixIcon: const Icon(
              Icons.scale_outlined,
              size: 18,
              color: AppTheme.muted,
            ),
          ),
          validator: (val) {
            if (val == null || val.trim().isEmpty) {
              return 'Quantity required';
            }
            final n = double.tryParse(val.trim());
            if (n == null || n <= 0) {
              return 'Must be > 0';
            }
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildUnitDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildFieldLabel('UNIT', isRequired: true),
        DropdownButtonFormField<String>(
          key: ValueKey('edit_unit_$_selectedUnit'),
          initialValue: _selectedUnit,
          icon: const Icon(
            Icons.keyboard_arrow_down,
            color: AppTheme.secondaryInk,
          ),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.ink,
          ),
          decoration: _buildInputDecoration(),
          items: _units
              .map(
                (u) => DropdownMenuItem(
                  value: u['value'],
                  child: Text(u['label']!),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) setState(() => _selectedUnit = val);
          },
        ),
      ],
    );
  }

  Widget _buildIngredientsSelector() {
    final inventory = context.watch<InventoryProvider>();
    final rawMaterials = inventory.items
        .where(
          (i) =>
              i.itemType == 'RAW_MATERIAL' &&
              i.itemId != widget.item.itemId &&
              i.isActive,
        )
        .toList();

    final filtered = rawMaterials.where((item) {
      if (_ingredientFilter != 'all' &&
          _selectedIngredientIds.contains(item.itemId) !=
              (_ingredientFilter == 'selected'))
        return false;
      if (_ingredientSearchQuery.isEmpty) return true;
      final q = _ingredientSearchQuery.toLowerCase();
      return item.itemName.toLowerCase().contains(q);
    }).toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.softSurface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.workspaceBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'FORMULATION INGREDIENTS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.secondaryInk,
                  letterSpacing: 0.5,
                ),
              ),
              Text(
                '${_selectedIngredientIds.length} Selected',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Search Field
          CpmsSearchBar(
            accentColor: AppTheme.adminItems,
            controller: _ingredientSearchController,
            hintText: 'Search raw materials by name...',
            filter: CpmsFilterMenu(
              label: 'Filter ingredients',
              options: const {
                'all': 'All ingredients',
                'selected': 'Selected',
                'unselected': 'Unselected',
              },
              value: _ingredientFilter,
              onChanged: (value) => setState(() => _ingredientFilter = value),
            ),
            onChanged: (val) =>
                setState(() => _ingredientSearchQuery = val.trim()),
            onClear: () {
              _ingredientSearchController.clear();
              setState(() => _ingredientSearchQuery = '');
            },
          ),
          const SizedBox(height: 12),

          if (inventory.isLoadingItems)
            const SkeletonRows(count: 2)
          else if (rawMaterials.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No raw materials registered yet in inventory.',
                  style: TextStyle(fontSize: 13, color: AppTheme.muted),
                ),
              ),
            )
          else if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No matching raw materials found.',
                  style: TextStyle(fontSize: 13, color: AppTheme.muted),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, idx) {
                final rm = filtered[idx];
                final isSelected = _selectedIngredientIds.contains(rm.itemId);
                final qtyCtrl = _qtyControllers[rm.itemId] ??=
                    TextEditingController(text: '1.0');

                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? AppTheme.ink
                          : AppTheme.workspaceBorder,
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Checkbox(
                        value: isSelected,
                        activeColor: AppTheme.ink,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(4),
                        ),
                        onChanged: (val) {
                          setState(() {
                            if (val == true) {
                              _selectedIngredientIds.add(rm.itemId);
                            } else {
                              _selectedIngredientIds.remove(rm.itemId);
                            }
                          });
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              rm.itemName,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.ink,
                              ),
                            ),
                            Text(
                              'Stock: ${rm.totalAvailableStock} ${rm.measurementUnit}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.secondaryInk,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isSelected)
                        SizedBox(
                          width: 90,
                          height: 38,
                          child: TextFormField(
                            controller: qtyCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            decoration: InputDecoration(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              suffixText: rm.measurementUnit.toLowerCase(),
                              suffixStyle: const TextStyle(
                                fontSize: 10,
                                color: AppTheme.secondaryInk,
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
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
