import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../widgets/cpms_filter_menu.dart';

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_page_title.dart';

import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../widgets/user_profile_avatar.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/app_footer.dart';
import 'manage_item_categories_modal.dart';
import 'manage_packaging_materials_modal.dart';

class CreateItemScreen extends StatefulWidget {
  final bool embedded;
  final VoidCallback? onClose;

  const CreateItemScreen({super.key, this.embedded = false, this.onClose});

  @override
  State<CreateItemScreen> createState() => _CreateItemScreenState();
}

class _CreateItemScreenState extends State<CreateItemScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _quantityController = TextEditingController(text: '1');
  final _descriptionController = TextEditingController();
  final _ingredientSearchController = TextEditingController();
  final _customPackageMaterialController = TextEditingController();

  static const List<String> _packageMaterialOptions = [
    'Duplex',
    'Rider',
    'Pouches with rider',
    'Pouches',
    'Bucket',
    'Tub',
    'Custom',
  ];
  String _selectedPackageMaterial = _packageMaterialOptions.first;

  bool _hasIngredients = false;
  final List<String> _selectedIngredientIds = [];
  final Map<String, TextEditingController> _qtyControllers = {};
  String _ingredientSearchQuery = '';
  String _ingredientFilter = 'all';

  String _selectedItemType = 'RAW_MATERIAL';
  String _selectedUnit = 'KILOGRAM';
  bool _isSubmitting = false;

  XFile? _selectedImage;
  Uint8List? _selectedImageBytes;

  final List<String> _units = [
    'KILOGRAM',
    'GRAM',
    'LITRE',
    'MILLILITRE',
    'PIECE',
  ];

  @override
  void initState() {
    super.initState();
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
          _selectedImage = picked;
          _selectedImageBytes = bytes;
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

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final inventory = context.read<InventoryProvider>();

    String? uploadedImageUrl;
    if (_selectedImageBytes != null && _selectedImage != null) {
      uploadedImageUrl = await inventory.uploadItemImage(
        _selectedImageBytes!,
        _selectedImage!.name,
      );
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
      setState(() => _isSubmitting = false);
      return;
    }

    final success = await inventory.createItem(
      itemName: finalItemName,
      itemType: _selectedItemType,
      measurementUnit: _selectedUnit,
      packingMaterial: packingMaterial,
      quantity: double.tryParse(_quantityController.text.trim()) ?? 1.0,
      reorderThreshold: 0.0,
      description: _descriptionController.text.trim(),
      hasIngredients: _hasIngredients,
      ingredients: _hasIngredients ? ingredientsPayload : [],
      imageUrl: uploadedImageUrl,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      if (widget.embedded) {
        widget.onClose?.call();
      } else {
        Navigator.pop(context);
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(inventory.errorMessage ?? 'Failed to create item.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Widget _buildFieldLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: AppTheme.secondaryInk,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  InputDecoration _buildInputDecoration({
    String? hintText,
    required Widget prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: const TextStyle(
        color: AppTheme.muted,
        fontSize: 14,
        fontWeight: FontWeight.w400,
      ),
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AppTheme.softSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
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
        borderSide: const BorderSide(color: Colors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Colors.red, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
              widget.onClose?.call();
            } else {
              Navigator.pop(context);
            }
          },
        ),
        titleSpacing: 0,
        title: const CpmsPageTitle(
          'Register item',
          icon: Icons.inventory_2_outlined,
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
              20,
              AppTheme.pageHorizontalPadding,
              32,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Add Item Image Card (Dashed Border Box)
                  Center(
                    child: InkWell(
                      onTap: _pickImage,
                      borderRadius: BorderRadius.circular(4),
                      child: CustomPaint(
                        painter: DashedBorderPainter(
                          color: AppTheme.strongBorder,
                          strokeWidth: 1.5,
                          radius: 16,
                          dash: 6,
                          gap: 4,
                        ),
                        child: Container(
                          width: 220,
                          padding: const EdgeInsets.symmetric(
                            vertical: 22,
                            horizontal: 16,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: _selectedImageBytes != null
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: Image.memory(
                                        _selectedImageBytes!,
                                        width: 80,
                                        height: 80,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Change Photo',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.black,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _selectedImage = null;
                                          _selectedImageBytes = null;
                                        });
                                      },
                                      child: const Text(
                                        'Remove',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFFDC2626),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 48,
                                      height: 48,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppTheme.softSurface,
                                      ),
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.camera_alt_outlined,
                                        color: Colors.black,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    const Text(
                                      'Add Item Image',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.black,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      '(Optional)',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.muted,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'JPEG, PNG, WEBP',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: AppTheme.muted,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Item Name
                  _buildFieldLabel(
                    _selectedItemType == 'PACKAGING'
                        ? 'ITEM NAME (PACKING MATERIAL) *'
                        : 'ITEM NAME *',
                  ),
                  TextFormField(
                    controller: _nameController,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                    decoration: _buildInputDecoration(
                      prefixIcon: const Icon(
                        Icons.local_offer_outlined,
                        size: 20,
                        color: AppTheme.muted,
                      ),
                    ),
                    validator: (val) {
                      if (_selectedItemType == 'PACKAGING') {
                        if (_selectedPackageMaterial == 'Custom' &&
                            _customPackageMaterialController.text
                                .trim()
                                .isEmpty &&
                            (val == null || val.trim().isEmpty)) {
                          return 'Custom packing material name is required';
                        }
                        return null;
                      }
                      if (val == null || val.trim().isEmpty) {
                        return 'Item name is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 18),

                  // Description
                  _buildFieldLabel('DESCRIPTION'),
                  TextFormField(
                    controller: _descriptionController,
                    maxLines: 3,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.black,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: AppTheme.softSurface,
                      contentPadding: const EdgeInsets.all(14),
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

                  const SizedBox(height: 18),

                  // Item Type / Category
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildFieldLabel('ITEM TYPE / CATEGORY *'),
                      Consumer<TenantProvider>(
                        builder: (context, tenant, _) {
                          final canManage =
                              tenant.isTenantAdmin ||
                              tenant.hasPermission(
                                AppPermissions.itemCategoryManage,
                              );
                          if (!canManage) return const SizedBox.shrink();
                          return InkWell(
                            onTap: () =>
                                ManageItemCategoriesModal.show(context),
                            borderRadius: BorderRadius.circular(4),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.settings_outlined,
                                    size: 14,
                                    color: AppTheme.ink,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Manage Categories',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  Consumer<InventoryProvider>(
                    builder: (context, inventory, _) {
                      if (inventory.isLoadingItemCategories)
                        return const CpmsSkeleton(height: 46);
                      final categoryOptions = <Map<String, String>>[];
                      if (inventory.itemCategories.isNotEmpty) {
                        for (final c in inventory.itemCategories) {
                          categoryOptions.add({
                            'code': c.code,
                            'label': c.label,
                          });
                        }
                      } else {
                        categoryOptions.addAll([
                          {'code': 'RAW_MATERIAL', 'label': 'Raw Materials'},
                          {'code': 'FINISHED_GOOD', 'label': 'Finished Goods'},
                          {'code': 'PACKAGING', 'label': 'Packing Materials'},
                        ]);
                      }

                      // Ensure current selection exists in options
                      if (!categoryOptions.any(
                        (c) => c['code'] == _selectedItemType,
                      )) {
                        _selectedItemType = categoryOptions.first['code']!;
                      }

                      return DropdownButtonFormField<String>(
                        key: ValueKey('item_type_$_selectedItemType'),
                        initialValue: _selectedItemType,
                        icon: const Icon(
                          Icons.keyboard_arrow_down,
                          color: AppTheme.secondaryInk,
                        ),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: AppTheme.softSurface,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 14,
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
                        items: categoryOptions
                            .map(
                              (type) => DropdownMenuItem(
                                value: type['code']!,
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
                                        _customPackageMaterialController.text
                                            .trim();
                                  }
                                } else {
                                  _nameController.text =
                                      _selectedPackageMaterial;
                                }
                              }
                            });
                          }
                        },
                      );
                    },
                  ),

                  const SizedBox(height: 18),

                  // Packaging Material Row (Dropdown below category)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildFieldLabel('PACKING MATERIAL'),
                      Consumer<TenantProvider>(
                        builder: (context, tenant, _) {
                          final canManage =
                              tenant.isTenantAdmin ||
                              tenant.hasPermission(
                                AppPermissions.packagingMaterialManage,
                              ) ||
                              tenant.hasPermission(
                                AppPermissions.itemCategoryManage,
                              );
                          if (!canManage) return const SizedBox.shrink();
                          return InkWell(
                            onTap: () =>
                                ManagePackagingMaterialsModal.show(context),
                            borderRadius: BorderRadius.circular(4),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.settings_outlined,
                                    size: 14,
                                    color: AppTheme.ink,
                                  ),
                                  SizedBox(width: 4),
                                  Text(
                                    'Manage Materials',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.ink,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  Consumer<InventoryProvider>(
                    builder: (context, inventory, _) {
                      if (inventory.isLoadingPackagingMaterials)
                        return const CpmsSkeleton(height: 46);
                      final materialOptions = <String>[];
                      if (inventory.packagingMaterials.isNotEmpty) {
                        for (final m in inventory.packagingMaterials) {
                          if (!materialOptions.contains(m.name)) {
                            materialOptions.add(m.name);
                          }
                        }
                      } else {
                        materialOptions.addAll([
                          'Duplex',
                          'Rider',
                          'Pouches with rider',
                          'Pouches',
                          'Bucket',
                          'Tub',
                        ]);
                      }
                      if (!materialOptions.contains('Custom')) {
                        materialOptions.add('Custom');
                      }

                      if (!materialOptions.contains(_selectedPackageMaterial)) {
                        _selectedPackageMaterial = materialOptions.first;
                      }

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DropdownButtonFormField<String>(
                            key: ValueKey('pkg_mat_$_selectedPackageMaterial'),
                            initialValue: _selectedPackageMaterial,
                            icon: const Icon(
                              Icons.keyboard_arrow_down,
                              color: AppTheme.secondaryInk,
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.black,
                            ),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: AppTheme.softSurface,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 14,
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
                            items: materialOptions
                                .map(
                                  (opt) => DropdownMenuItem(
                                    value: opt,
                                    child: Text(opt),
                                  ),
                                )
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() {
                                  _selectedPackageMaterial = val;
                                  if (_selectedItemType == 'PACKAGING') {
                                    if (val == 'Custom') {
                                      _nameController.text =
                                          _customPackageMaterialController.text
                                              .trim();
                                    } else {
                                      _nameController.text = val;
                                    }
                                  } else if (_nameController.text
                                      .trim()
                                      .isEmpty) {
                                    if (val != 'Custom') {
                                      _nameController.text = val;
                                    }
                                  }
                                });
                              }
                            },
                          ),
                          if (_selectedPackageMaterial == 'Custom') ...[
                            const SizedBox(height: 14),
                            _buildFieldLabel('CUSTOM PACKING MATERIAL *'),
                            TextFormField(
                              controller: _customPackageMaterialController,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.black,
                              ),
                              decoration: _buildInputDecoration(
                                prefixIcon: const Icon(
                                  Icons.edit_note_outlined,
                                  size: 20,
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
                        ],
                      );
                    },
                  ),

                  const SizedBox(height: 18),

                  // Quantity & Unit Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFieldLabel('QUANTITY *'),
                            TextFormField(
                              controller: _quantityController,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: Colors.black,
                              ),
                              decoration: _buildInputDecoration(
                                prefixIcon: const Icon(
                                  Icons.scale_outlined,
                                  size: 20,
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
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 1,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildFieldLabel('UNIT *'),
                            DropdownButtonFormField<String>(
                              isExpanded: true,
                              key: ValueKey('unit_$_selectedUnit'),
                              initialValue: _selectedUnit,
                              icon: const Icon(
                                Icons.keyboard_arrow_down,
                                color: AppTheme.secondaryInk,
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Colors.black,
                              ),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: AppTheme.softSurface,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 14,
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
                                    color: Colors.black,
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              items: _units
                                  .map(
                                    (unit) => DropdownMenuItem(
                                      value: unit,
                                      child: Text(unit),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _selectedUnit = val);
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // Storage Allocation Note
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: AppTheme.workspaceBorder),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Icon(
                          Icons.storefront_outlined,
                          size: 20,
                          color: AppTheme.secondaryInk,
                        ),
                        SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Store Room Allocation',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.black,
                                ),
                              ),
                              SizedBox(height: 3),
                              Text(
                                'Items are registered independently in the catalog. You can search and assign this item to any store room and division directly from within Store Rooms.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.secondaryInk,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 18),

                  // Ingredients Checkbox
                  Ink(
                    decoration: BoxDecoration(
                      color: AppTheme.softSurface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: _hasIngredients
                            ? AppTheme.ink
                            : AppTheme.workspaceBorder,
                        width: _hasIngredients ? 1.5 : 1.0,
                      ),
                    ),
                    child: CheckboxListTile(
                      value: _hasIngredients,
                      activeColor: Colors.black,
                      checkColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(4),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 2,
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                        'Ingredients',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      subtitle: const Text(
                        'Check to select raw material items used as ingredients',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                      onChanged: (val) {
                        setState(() {
                          _hasIngredients = val ?? false;
                        });
                      },
                    ),
                  ),

                  // On Checking Ingredients: Raw items search and list
                  if (_hasIngredients) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppTheme.workspaceBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'SELECT RAW MATERIAL INGREDIENTS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.secondaryInk,
                                  letterSpacing: 0.5,
                                ),
                              ),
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
                                  '${_selectedIngredientIds.length} Selected',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ink,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // Search Bar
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
                              onChanged: (value) =>
                                  setState(() => _ingredientFilter = value),
                            ),
                            onChanged: (val) {
                              setState(() => _ingredientSearchQuery = val);
                            },
                            onClear: () {
                              _ingredientSearchController.clear();
                              setState(() => _ingredientSearchQuery = '');
                            },
                          ),
                          const SizedBox(height: 10),

                          // Raw Material Items Selection List
                          Builder(
                            builder: (context) {
                              final inventory = context
                                  .watch<InventoryProvider>();
                              final rawItems = inventory.items.where((i) {
                                final isRaw = i.itemType == 'RAW_MATERIAL';
                                final q = _ingredientSearchQuery.toLowerCase();
                                final matches =
                                    q.isEmpty ||
                                    i.itemName.toLowerCase().contains(q) ||
                                    i.specification.toLowerCase().contains(q);
                                final matchesSelection =
                                    _ingredientFilter == 'all' ||
                                    _selectedIngredientIds.contains(i.itemId) ==
                                        (_ingredientFilter == 'selected');
                                return isRaw && matches && matchesSelection;
                              }).toList();

                              if (inventory.isLoadingItems)
                                return const SkeletonRows(count: 2);
                              if (rawItems.isEmpty) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 20,
                                  ),
                                  child: Center(
                                    child: Text(
                                      _ingredientSearchQuery.isNotEmpty
                                          ? 'No matching raw materials found.'
                                          : 'No raw material items found in inventory.',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.secondaryInk,
                                      ),
                                    ),
                                  ),
                                );
                              }

                              return ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxHeight: 260,
                                ),
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: rawItems.length,
                                  separatorBuilder: (_, _) => const Divider(
                                    height: 1,
                                    color: AppTheme.softSurface,
                                  ),
                                  itemBuilder: (context, idx) {
                                    final raw = rawItems[idx];
                                    final isChecked = _selectedIngredientIds
                                        .contains(raw.itemId);

                                    return Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          SizedBox(
                                            width: 32,
                                            height: 32,
                                            child: Checkbox(
                                              value: isChecked,
                                              activeColor: Colors.black,
                                              checkColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              onChanged: (checked) {
                                                setState(() {
                                                  if (checked == true) {
                                                    _selectedIngredientIds.add(
                                                      raw.itemId,
                                                    );
                                                    _qtyControllers.putIfAbsent(
                                                      raw.itemId,
                                                      () =>
                                                          TextEditingController(
                                                            text: '1',
                                                          ),
                                                    );
                                                  } else {
                                                    _selectedIngredientIds
                                                        .remove(raw.itemId);
                                                  }
                                                });
                                              },
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: InkWell(
                                              onTap: () {
                                                setState(() {
                                                  if (!isChecked) {
                                                    _selectedIngredientIds.add(
                                                      raw.itemId,
                                                    );
                                                    _qtyControllers.putIfAbsent(
                                                      raw.itemId,
                                                      () =>
                                                          TextEditingController(
                                                            text: '1',
                                                          ),
                                                    );
                                                  } else {
                                                    _selectedIngredientIds
                                                        .remove(raw.itemId);
                                                  }
                                                });
                                              },
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    raw.itemName,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      fontWeight: isChecked
                                                          ? FontWeight.w800
                                                          : FontWeight.w600,
                                                      color: Colors.black,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    raw.specification.isNotEmpty
                                                        ? raw.specification
                                                        : '${raw.quantity} ${raw.measurementUnit}',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color:
                                                          AppTheme.secondaryInk,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (isChecked) ...[
                                            const SizedBox(width: 8),
                                            SizedBox(
                                              width: 105,
                                              height: 38,
                                              child: TextFormField(
                                                controller: _qtyControllers
                                                    .putIfAbsent(
                                                      raw.itemId,
                                                      () =>
                                                          TextEditingController(
                                                            text: '1',
                                                          ),
                                                    ),
                                                keyboardType:
                                                    const TextInputType.numberWithOptions(
                                                      decimal: true,
                                                    ),
                                                textAlign: TextAlign.center,
                                                style: const TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.black,
                                                ),
                                                decoration: InputDecoration(
                                                  isDense: true,
                                                  suffixText:
                                                      raw
                                                              .measurementUnit
                                                              .length >
                                                          3
                                                      ? raw.measurementUnit
                                                            .substring(0, 2)
                                                            .toUpperCase()
                                                      : raw.measurementUnit
                                                            .toUpperCase(),
                                                  suffixStyle: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w800,
                                                    color:
                                                        AppTheme.secondaryInk,
                                                  ),
                                                  filled: true,
                                                  fillColor:
                                                      AppTheme.softSurface,
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 8,
                                                      ),
                                                  border: OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          14,
                                                        ),
                                                    borderSide:
                                                        const BorderSide(
                                                          color: AppTheme
                                                              .workspaceBorder,
                                                        ),
                                                  ),
                                                  enabledBorder: OutlineInputBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          14,
                                                        ),
                                                    borderSide:
                                                        const BorderSide(
                                                          color: AppTheme
                                                              .workspaceBorder,
                                                        ),
                                                  ),
                                                  focusedBorder:
                                                      OutlineInputBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              14,
                                                            ),
                                                        borderSide:
                                                            const BorderSide(
                                                              color:
                                                                  AppTheme.ink,
                                                              width: 1.5,
                                                            ),
                                                      ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],

                  const AppFooter(topPadding: 16, bottomPadding: 24),
                ],
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AppTheme.softSurface)),
          ),
          child: Center(
            heightFactor: 1.0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth:
                    AppTheme.pageMaxWidth - 2 * AppTheme.pageHorizontalPadding,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.adminItems,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: _isSubmitting ? null : _submit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check, size: 20, color: Colors.white),
                              SizedBox(width: 8),
                              Text(
                                'Save & Register Item',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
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
