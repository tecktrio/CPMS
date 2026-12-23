import 'pending_reads.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';

class StoreRoomDivisionModel {
  final String divisionId;
  final String name;

  StoreRoomDivisionModel({
    required this.divisionId,
    required this.name,
  });

  StoreRoomDivisionModel copyWith({
    String? divisionId,
    String? name,
  }) {
    return StoreRoomDivisionModel(
      divisionId: divisionId ?? this.divisionId,
      name: name ?? this.name,
    );
  }

  Map<String, dynamic> toJson() => {
        'division_id': divisionId,
        'name': name,
      };

  factory StoreRoomDivisionModel.fromJson(dynamic json) {
    if (json is Map) {
      final id = json['division_id']?.toString() ??
          json['divisionId']?.toString() ??
          '';
      final rawName = json['name']?.toString() ??
          json['division']?.toString() ??
          'section 1';
      final clean = rawName.trim();
      return StoreRoomDivisionModel(
        divisionId: id.isNotEmpty
            ? id
            : 'div_${clean.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}',
        name: clean,
      );
    }
    final clean = json.toString().trim();
    return StoreRoomDivisionModel(
      divisionId:
          'div_${clean.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}',
      name: clean,
    );
  }
}

class StoreRoomItemModel {
  final String itemId;
  final String divisionId;
  final String division;
  final double quantity;
  final double minCount;

  StoreRoomItemModel({
    required this.itemId,
    this.divisionId = '',
    this.division = '',
    this.quantity = 0.0,
    this.minCount = 0.0,
  });

  StoreRoomItemModel copyWith({
    String? itemId,
    String? divisionId,
    String? division,
    double? quantity,
    double? minCount,
  }) {
    return StoreRoomItemModel(
      itemId: itemId ?? this.itemId,
      divisionId: divisionId ?? this.divisionId,
      division: division ?? this.division,
      quantity: quantity ?? this.quantity,
      minCount: minCount ?? this.minCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'item_id': itemId,
        'division_id': divisionId,
        'division': division,
        'quantity': quantity,
        'min_count': minCount,
      };

  factory StoreRoomItemModel.fromJson(Map<String, dynamic> json) {
    return StoreRoomItemModel(
      itemId: json['item_id']?.toString() ?? '',
      divisionId: json['division_id']?.toString() ??
          json['divisionId']?.toString() ??
          '',
      division: json['division']?.toString() ?? '',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 0.0,
      minCount: (json['min_count'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class StoreRoomModel {
  final String storeRoomId;
  final String tenantId;
  final String roomCode;
  final String roomName;
  final String description;
  final double? temperature;

  String? get temperatureLabel {
    final value = temperature;
    if (value == null) return null;
    final degrees = value.toString().replaceFirst(RegExp(r'\.0$'), '');
    return '$degrees °C';
  }

  final double totalCapacityUnits;
  final double currentOccupancyUnits;
  final double capacityUtilizationPercentage;
  final int activeBatchesCount;
  final List<String> divisions;
  final List<StoreRoomDivisionModel> divisionObjects;
  final List<StoreRoomItemModel> items;
  final bool isActive;

  StoreRoomModel({
    required this.storeRoomId,
    required this.tenantId,
    required this.roomCode,
    required this.roomName,
    this.description = '',
    this.temperature,
    this.totalCapacityUnits = 0.0,
    this.currentOccupancyUnits = 0.0,
    this.capacityUtilizationPercentage = 0.0,
    this.activeBatchesCount = 0,
    this.divisions = const [],
    this.divisionObjects = const [],
    this.items = const [],
    required this.isActive,
  });

  List<StoreRoomDivisionModel> get configuredDivisions => divisionObjects.isNotEmpty
      ? divisionObjects
      : divisions.map(StoreRoomDivisionModel.fromJson).toList();

  StoreRoomDivisionModel? divisionForItem(StoreRoomItemModel item) {
    final options = configuredDivisions;
    final matchById = options.where((division) => division.divisionId == item.divisionId).firstOrNull;
    if (matchById != null || item.division.trim().isEmpty) return matchById;
    final name = item.division.trim().toLowerCase();
    final exact = options.where((division) => division.name.trim().toLowerCase() == name).firstOrNull;
    return exact ?? options.where((division) =>
        division.name.trim().toLowerCase() == 'division - $name' ||
        name == 'division - ${division.name.trim().toLowerCase()}',
    ).firstOrNull;
  }

  int itemsInDivision(String divisionId) => items.where(
    (item) => divisionForItem(item)?.divisionId == divisionId,
  ).length;

  String getDivisionName(String divisionId, {String fallback = ''}) {
    if (divisionId.isNotEmpty) {
      final match = divisionObjects.firstWhere(
        (d) => d.divisionId == divisionId,
        orElse: () => StoreRoomDivisionModel(divisionId: '', name: ''),
      );
      if (match.name.isNotEmpty) return match.name;
    }
    if (fallback.isNotEmpty) {
      final matchByName = divisionObjects.firstWhere(
        (d) => d.name.toLowerCase() == fallback.toLowerCase(),
        orElse: () => StoreRoomDivisionModel(divisionId: '', name: ''),
      );
      if (matchByName.name.isNotEmpty) return matchByName.name;
      return fallback;
    }
    return divisions.isNotEmpty ? divisions.first : '';
  }

  String getDivisionId(String name) {
    final clean = name.trim().toLowerCase();
    if (clean.isEmpty) return '';
    final match = divisionObjects.firstWhere(
      (d) => d.name.toLowerCase() == clean,
      orElse: () => StoreRoomDivisionModel(divisionId: '', name: ''),
    );
    if (match.divisionId.isNotEmpty) return match.divisionId;
    return 'div_${clean.replaceAll(RegExp(r'[^a-z0-9]'), '_')}';
  }

  String displayDivisionName(StoreRoomItemModel item) {
    final name = divisionForItem(item)?.name ?? item.division;
    return name.trim().isEmpty ? 'No Section' : name;
  }

  StoreRoomModel copyWith({
    String? storeRoomId,
    String? tenantId,
    String? roomCode,
    String? roomName,
    String? description,
    double? temperature,
    bool clearTemperature = false,
    double? totalCapacityUnits,
    double? currentOccupancyUnits,
    double? capacityUtilizationPercentage,
    int? activeBatchesCount,
    List<String>? divisions,
    List<StoreRoomDivisionModel>? divisionObjects,
    List<StoreRoomItemModel>? items,
    bool? isActive,
  }) {
    return StoreRoomModel(
      storeRoomId: storeRoomId ?? this.storeRoomId,
      tenantId: tenantId ?? this.tenantId,
      roomCode: roomCode ?? this.roomCode,
      roomName: roomName ?? this.roomName,
      description: description ?? this.description,
      temperature: clearTemperature ? null : temperature ?? this.temperature,
      totalCapacityUnits: totalCapacityUnits ?? this.totalCapacityUnits,
      currentOccupancyUnits: currentOccupancyUnits ?? this.currentOccupancyUnits,
      capacityUtilizationPercentage:
          capacityUtilizationPercentage ?? this.capacityUtilizationPercentage,
      activeBatchesCount: activeBatchesCount ?? this.activeBatchesCount,
      divisions: divisions ?? this.divisions,
      divisionObjects: divisionObjects ?? this.divisionObjects,
      items: items ?? this.items,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toJson() => {
        'store_room_id': storeRoomId,
        'tenant_id': tenantId,
        'room_code': roomCode,
        'room_name': roomName,
        'description': description,
        'temperature': temperature,
        'total_capacity_units': totalCapacityUnits,
        'current_occupancy_units': currentOccupancyUnits,
        'capacity_utilization_percentage': capacityUtilizationPercentage,
        'active_batches_count': activeBatchesCount,
        'divisions': divisionObjects.isNotEmpty
            ? divisionObjects.map((d) => d.toJson()).toList()
            : divisions,
        'items': items.map((i) => i.toJson()).toList(),
        'is_active': isActive,
      };

  factory StoreRoomModel.fromJson(Map<String, dynamic> json) {
    final parsedDivisionObjects = (json['divisions'] as List<dynamic>?)
            ?.map((e) => StoreRoomDivisionModel.fromJson(e))
            .toList() ??
        const [];
    final parsedDivisionStrings = (json['divisions'] as List<dynamic>?)
            ?.map((e) => (e is Map ? (e['name'] ?? e['division'] ?? '') : e).toString())
            .toList() ??
        const [];

    return StoreRoomModel(
      storeRoomId: json['store_room_id'] ?? '',
      tenantId: json['tenant_id'] ?? '',
      roomCode: json['room_code'] ?? '',
      roomName: json['room_name'] ?? '',
      description: json['description']?.toString() ?? '',
      temperature: (json['temperature'] as num?)?.toDouble(),
      totalCapacityUnits: (json['total_capacity_units'] as num?)?.toDouble() ?? 0.0,
      currentOccupancyUnits:
          (json['current_occupancy_units'] as num?)?.toDouble() ?? 0.0,
      capacityUtilizationPercentage:
          (json['capacity_utilization_percentage'] as num?)?.toDouble() ?? 0.0,
      activeBatchesCount: json['active_batches_count'] ?? 0,
      divisions: parsedDivisionStrings,
      divisionObjects: parsedDivisionObjects,
      items: (json['items'] as List<dynamic>?)
              ?.map((e) => StoreRoomItemModel.fromJson(
                  Map<String, dynamic>.from(e as Map)))
              .toList() ??
          const [],
      isActive: json['is_active'] ?? true,
    );
  }
}

class ItemIngredientModel {
  final String itemId;
  final double quantity;
  final String unit;

  ItemIngredientModel({
    required this.itemId,
    this.quantity = 1.0,
    this.unit = '',
  });

  Map<String, dynamic> toJson() => {
        'item_id': itemId,
        'quantity': quantity,
        'unit': unit,
      };

  factory ItemIngredientModel.fromJson(dynamic json) {
    if (json is String) {
      return ItemIngredientModel(itemId: json, quantity: 1.0);
    }
    if (json is Map) {
      return ItemIngredientModel(
        itemId: json['item_id']?.toString() ?? '',
        quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
        unit: json['unit']?.toString() ?? '',
      );
    }
    return ItemIngredientModel(itemId: json?.toString() ?? '', quantity: 1.0);
  }
}

class ItemModel {
  final String itemId;
  final String tenantId;
  final String itemName;
  final String? countryCode;
  final String itemType;
  final String measurementUnit;
  final String? packingMaterial;
  final double quantity;
  final double reorderThresholdQuantity;
  final double minimumStockCount;
  final double totalAvailableStock;
  final bool isBelowReorderThreshold;
  final double reorderShortfallQuantity;
  final String? storeRoomId;
  final String? locationCode;
  final String? division;
  final String? imageUrl;
  final bool isActive;
  final String description;
  final bool hasIngredients;
  final List<ItemIngredientModel> ingredients;

  ItemModel({
    required this.itemId,
    required this.tenantId,
    required this.itemName,
    this.countryCode,
    required this.itemType,
    required this.measurementUnit,
    this.packingMaterial,
    this.quantity = 1.0,
    required this.reorderThresholdQuantity,
    double? minimumStockCount,
    required this.totalAvailableStock,
    required this.isBelowReorderThreshold,
    required this.reorderShortfallQuantity,
    this.storeRoomId,
    this.locationCode,
    this.division,
    this.imageUrl,
    required this.isActive,
    this.description = '',
    this.hasIngredients = false,
    this.ingredients = const [],
  }) : minimumStockCount = minimumStockCount ?? reorderThresholdQuantity;

  ItemModel copyWith({
    String? itemId,
    String? tenantId,
    String? itemName,
    String? itemType,
    String? measurementUnit,
    String? packingMaterial,
    double? quantity,
    double? reorderThresholdQuantity,
    double? minimumStockCount,
    double? totalAvailableStock,
    bool? isBelowReorderThreshold,
    double? reorderShortfallQuantity,
    String? storeRoomId,
    String? locationCode,
    String? division,
    String? imageUrl,
    bool? isActive,
    String? description,
    bool? hasIngredients,
    List<ItemIngredientModel>? ingredients,
    bool clearStoreRoom = false,
  }) {
    final newStock = totalAvailableStock ?? this.totalAvailableStock;
    final newThreshold = reorderThresholdQuantity ?? this.reorderThresholdQuantity;
    final newMinimumStock = minimumStockCount ??
        (reorderThresholdQuantity ?? this.minimumStockCount);
    final below = newStock < newMinimumStock;
    final shortfall = below ? (newMinimumStock - newStock) : 0.0;

    return ItemModel(
      itemId: itemId ?? this.itemId,
      tenantId: tenantId ?? this.tenantId,
      itemName: itemName ?? this.itemName,
      countryCode: countryCode,
      itemType: itemType ?? this.itemType,
      measurementUnit: measurementUnit ?? this.measurementUnit,
      packingMaterial: packingMaterial ?? this.packingMaterial,
      quantity: quantity ?? this.quantity,
      reorderThresholdQuantity: newThreshold,
      minimumStockCount: newMinimumStock,
      totalAvailableStock: newStock,
      isBelowReorderThreshold: isBelowReorderThreshold ?? below,
      reorderShortfallQuantity: reorderShortfallQuantity ?? shortfall,
      storeRoomId: clearStoreRoom ? null : (storeRoomId ?? this.storeRoomId),
      locationCode: clearStoreRoom ? null : (locationCode ?? this.locationCode),
      division: clearStoreRoom ? null : (division ?? this.division),
      imageUrl: imageUrl ?? this.imageUrl,
      isActive: isActive ?? this.isActive,
      description: description ?? this.description,
      hasIngredients: hasIngredients ?? this.hasIngredients,
      ingredients: ingredients ?? this.ingredients,
    );
  }

  String get resolvedPackingMaterial {
    if (packingMaterial != null) return packingMaterial!;
    if (itemType == 'PACKAGING') {
      return itemName;
    }
    final regex = RegExp(r'Packing Material:\s*([^\r\n•,]+)', caseSensitive: false);
    final match = regex.firstMatch(description);
    if (match != null && match.group(1) != null) {
      return match.group(1)!.trim();
    }
    // Check if itemName contains known materials in parentheses or words
    final knownMaterials = [
      'Pouches with rider',
      'Pouches',
      'Duplex',
      'Rider',
      'Bucket',
      'Tub',
    ];
    for (final mat in knownMaterials) {
      if (itemName.toLowerCase().contains(mat.toLowerCase())) {
        return mat;
      }
    }
    return '';
  }

  String get specification {
    final qtyStr = quantity.toStringAsFixed(quantity.truncateToDouble() == quantity ? 0 : 2);
    return '$qtyStr ${measurementUnit.toUpperCase()}';
  }

  String get displayNameWithSpec => '$itemName ($specification)';

  Map<String, dynamic> toJson() => {
        'item_id': itemId,
        'tenant_id': tenantId,
        'item_name': itemName,
        if (countryCode != null) 'country_code': countryCode,
        'item_type': itemType,
        'measurement_unit': measurementUnit,
        'packing_material': packingMaterial,
        'quantity': quantity,
        'reorder_threshold_quantity': reorderThresholdQuantity,
        'minimum_stock_count': minimumStockCount,
        'total_available_stock': totalAvailableStock,
        'is_below_reorder_threshold': isBelowReorderThreshold,
        'reorder_shortfall_quantity': reorderShortfallQuantity,
        'image_url': imageUrl,
        'is_active': isActive,
        'description': description,
        'has_ingredients': hasIngredients,
        'ingredients': ingredients.map((i) => i.toJson()).toList(),
      };

  factory ItemModel.fromJson(Map<String, dynamic> json) {
    String? sId;
    String? lCode;
    String? div;
    if (json['storage_location_details'] is Map) {
      sId = json['storage_location_details']['store_room_id']?.toString();
      lCode = json['storage_location_details']['location_code']?.toString();
      div = json['storage_location_details']['division']?.toString();
    }

    final stock = (json['total_available_stock'] as num?)?.toDouble() ??
        (json['current_stock_quantity'] as num?)?.toDouble() ??
        (json['stock_quantity'] as num?)?.toDouble() ??
        0.0;
    final minimumStock =
        (json['minimum_stock_count'] as num?)?.toDouble() ??
        (json['reorder_threshold_quantity'] as num?)?.toDouble() ??
        0.0;

    List<ItemIngredientModel> parsedIngredients = [];
    if (json['ingredients'] is List) {
      parsedIngredients = (json['ingredients'] as List)
          .map((e) => ItemIngredientModel.fromJson(e))
          .toList();
    }

    return ItemModel(
      itemId: json['item_id'] ?? '',
      tenantId: json['tenant_id'] ?? '',
      itemName: json['item_name'] ?? '',
      countryCode: json['country_code'] as String?,
      itemType: json['item_type'] ?? 'RAW_MATERIAL',
      measurementUnit: json['measurement_unit'] ?? 'KILOGRAM',
      packingMaterial: json['packing_material'] as String?,
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
      reorderThresholdQuantity:
          (json['reorder_threshold_quantity'] as num?)?.toDouble() ?? 0.0,
      minimumStockCount: minimumStock,
      totalAvailableStock: stock,
      isBelowReorderThreshold: stock < minimumStock,
      reorderShortfallQuantity:
          (json['reorder_shortfall_quantity'] as num?)?.toDouble() ?? 0.0,
      storeRoomId: sId,
      locationCode: lCode,
      division: div,
      imageUrl: json['image_url'],
      isActive: json['is_active'] ?? true,
      description: json['description'] ?? '',
      hasIngredients: json['has_ingredients'] == true,
      ingredients: parsedIngredients,
    );
  }
}

class StockBatchModel {
  final String batchId;
  final String tenantId;
  final String itemId;
  final String? itemName;
  final String batchNumber;
  final String storeRoomId;
  final String? storeRoomCode;
  final String storageLocationId;
  final double availableQuantity;
  final DateTime? manufacturingDate;
  final DateTime? expiryDate;
  final String batchStatus;
  final int daysUntilExpiry;

  StockBatchModel({
    required this.batchId,
    required this.tenantId,
    required this.itemId,
    this.itemName,
    required this.batchNumber,
    required this.storeRoomId,
    this.storeRoomCode,
    required this.storageLocationId,
    required this.availableQuantity,
    this.manufacturingDate,
    this.expiryDate,
    required this.batchStatus,
    this.daysUntilExpiry = 0,
  });

  factory StockBatchModel.fromJson(Map<String, dynamic> json) {
    DateTime? mDate;
    if (json['manufacturing_date'] != null) {
      mDate = DateTime.tryParse(json['manufacturing_date']);
    }
    DateTime? eDate;
    if (json['expiry_date'] != null) {
      eDate = DateTime.tryParse(json['expiry_date']);
    }

    return StockBatchModel(
      batchId: json['batch_id'] ?? '',
      tenantId: json['tenant_id'] ?? '',
      itemId: json['item_id'] ?? '',
      itemName: json['item_name'],
      batchNumber: json['batch_number'] ?? '',
      storeRoomId: json['store_room_id'] ?? '',
      storeRoomCode: json['store_room_code'],
      storageLocationId: json['storage_location_id'] ?? '',
      availableQuantity:
          (json['available_quantity'] as num?)?.toDouble() ?? 0.0,
      manufacturingDate: mDate,
      expiryDate: eDate,
      batchStatus: json['batch_status'] ?? 'ACTIVE',
      daysUntilExpiry: json['days_until_expiry'] ?? 0,
    );
  }
}

class FefoSuggestedBatch {
  final String batchId;
  final String batchNumber;
  final double availableStock;
  final double suggestedDeductionQuantity;
  double operatorConfirmedQuantity;
  final DateTime? expiryDate;
  final String storeRoomId;

  FefoSuggestedBatch({
    required this.batchId,
    required this.batchNumber,
    required this.availableStock,
    required this.suggestedDeductionQuantity,
    required this.operatorConfirmedQuantity,
    this.expiryDate,
    required this.storeRoomId,
  });

  factory FefoSuggestedBatch.fromJson(Map<String, dynamic> json) {
    final suggested =
        (json['suggested_deduction_quantity'] as num?)?.toDouble() ?? 0.0;
    return FefoSuggestedBatch(
      batchId: json['batch_id'] ?? '',
      batchNumber: json['batch_number'] ?? '',
      availableStock: (json['available_stock'] as num?)?.toDouble() ?? 0.0,
      suggestedDeductionQuantity: suggested,
      operatorConfirmedQuantity: suggested,
      expiryDate: json['expiry_date'] != null
          ? DateTime.tryParse(json['expiry_date'])
          : null,
      storeRoomId: json['store_room_id'] ?? '',
    );
  }
}

class FefoAllocationResult {
  final String itemId;
  final double requestedQuantity;
  final double totalAllocatedQuantity;
  final double shortfallQuantity;
  final bool hasShortfall;
  final List<FefoSuggestedBatch> suggestedBatches;

  FefoAllocationResult({
    required this.itemId,
    required this.requestedQuantity,
    required this.totalAllocatedQuantity,
    required this.shortfallQuantity,
    required this.hasShortfall,
    required this.suggestedBatches,
  });

  factory FefoAllocationResult.fromJson(Map<String, dynamic> json) {
    return FefoAllocationResult(
      itemId: json['item_id'] ?? '',
      requestedQuantity:
          (json['requested_quantity'] as num?)?.toDouble() ?? 0.0,
      totalAllocatedQuantity:
          (json['total_allocated_quantity'] as num?)?.toDouble() ?? 0.0,
      shortfallQuantity:
          (json['shortfall_quantity'] as num?)?.toDouble() ?? 0.0,
      hasShortfall: json['has_shortfall'] == true,
      suggestedBatches: (json['suggested_batches'] as List<dynamic>?)
              ?.map((item) => FefoSuggestedBatch.fromJson(item))
              .toList() ??
          [],
    );
  }
}

class ItemCategoryModel {
  final String categoryId;
  final String code;
  final String label;
  final bool isPreset;
  final bool isActive;

  ItemCategoryModel({
    required this.categoryId,
    required this.code,
    required this.label,
    this.isPreset = false,
    this.isActive = true,
  });

  factory ItemCategoryModel.fromJson(Map<String, dynamic> json) {
    return ItemCategoryModel(
      categoryId: json['category_id']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      isPreset: json['is_preset'] == true,
      isActive: json['is_active'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'category_id': categoryId,
        'code': code,
        'label': label,
        'is_preset': isPreset,
        'is_active': isActive,
      };
}

class PackagingMaterialModel {
  final String materialId;
  final String name;
  final bool isPreset;
  final bool isActive;

  PackagingMaterialModel({
    required this.materialId,
    required this.name,
    this.isPreset = false,
    this.isActive = true,
  });

  factory PackagingMaterialModel.fromJson(Map<String, dynamic> json) {
    return PackagingMaterialModel(
      materialId: json['material_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      isPreset: json['is_preset'] == true,
      isActive: json['is_active'] != false,
    );
  }

  Map<String, dynamic> toJson() => {
        'material_id': materialId,
        'name': name,
        'is_preset': isPreset,
        'is_active': isActive,
      };
}

class InventoryProvider extends ChangeNotifier with PendingReads {
  final ApiClient apiClient;

  List<StoreRoomModel> _storeRooms = [];
  List<ItemModel> _items = [];
  List<ItemCategoryModel> _itemCategories = [];
  List<PackagingMaterialModel> _packagingMaterials = [];
  List<StockBatchModel> _stockBatches = [];
  List<StockBatchModel> _expiringSoonBatches = [];

  bool _isLoading = false;
  String? _errorMessage;

  InventoryProvider({required this.apiClient});

  List<StoreRoomModel> get storeRooms => _storeRooms;
  bool get isLoadingStoreRooms => _isLoadingStoreRooms;
  String? get storeRoomsError => _storeRoomsError;
  bool get hasLoadedStoreRooms => _hasLoadedStoreRooms;
  List<ItemModel> get items => _items;
  List<ItemCategoryModel> get itemCategories => _itemCategories;
  List<PackagingMaterialModel> get packagingMaterials => _packagingMaterials;
  List<StockBatchModel> get stockBatches => _stockBatches;
  List<StockBatchModel> get expiringSoonBatches => _expiringSoonBatches;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void clear() {
    _storeRoomsRequest++;
    _isLoadingStoreRooms = false;
    _hasLoadedStoreRooms = false;
    _storeRoomsError = null;
    _itemsRequest++;
    _isLoading = false;
    _storeRooms = [];
    _items = [];
    _itemCategories = [];
    _packagingMaterials = [];
    _stockBatches = [];
    _expiringSoonBatches = [];
    _errorMessage = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Store Rooms
  // ---------------------------------------------------------------------------

  Future<bool> _saveInventory(
    Future<dynamic> Function() write, {
    bool refreshItems = false,
    bool refreshRooms = false,
  }) async {
    final tenant = apiClient.activeTenantId;
    final token = apiClient.authToken;
    bool isCurrent() =>
        tenant == apiClient.activeTenantId && token == apiClient.authToken;
    _errorMessage = null;
    try {
      await write();
    } catch (error) {
      if (isCurrent()) {
        _errorMessage = error.toString();
        notifyListeners();
      }
      return false;
    }
    if (isCurrent()) {
      await Future.wait([
        if (refreshItems) loadItems(silent: true),
        if (refreshRooms) loadStoreRooms(silent: true),
      ]);
    }
    return true;
  }

  int _storeRoomsRequest = 0;
  bool _isLoadingStoreRooms = false;
  bool _hasLoadedStoreRooms = false;
  String? _storeRoomsError;

  Future<void> loadStoreRooms({bool silent = false}) async {
    final request = ++_storeRoomsRequest;
    final tenant = apiClient.activeTenantId;
    final token = apiClient.authToken;
    bool isCurrent() =>
        request == _storeRoomsRequest &&
        tenant == apiClient.activeTenantId &&
        token == apiClient.authToken;

    _isLoadingStoreRooms = true;
    _storeRoomsError = null;
    if (!silent && _storeRooms.isEmpty) {
      _setLoading(true);
    } else {
      notifyListeners();
    }
    try {
      final data = await apiClient.get(ApiConstants.storeRooms)
          .timeout(const Duration(seconds: 12));
      if (!isCurrent()) return;
      _storeRooms = (data as List)
          .map((item) => StoreRoomModel.fromJson(item))
          .where((room) => room.isActive)
          .toList();
      _hasLoadedStoreRooms = true;
      _errorMessage = null;
    } catch (error) {
      if (!isCurrent()) return;
      _storeRooms = [];
      _hasLoadedStoreRooms = false;
      _storeRoomsError = error.toString();
      _errorMessage = _storeRoomsError;
    } finally {
      if (isCurrent()) {
        _isLoadingStoreRooms = false;
        _setLoading(false);
      }
    }
  }

  Future<bool> createStoreRoom({
    required String roomName,
    String? description,
    double? temperature,
    double totalCapacityUnits = 0.0,
    List<String>? divisions,
  }) async {
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final suffix = Random.secure().nextInt(1 << 30).toRadixString(36);
    final roomCode = 'ROOM-$timestamp-$suffix'.toUpperCase();
    final body = <String, dynamic>{
      'room_code': roomCode,
      'room_name': roomName.trim(),
    };
    if (description != null && description.trim().isNotEmpty) {
      body['description'] = description.trim();
    }
    if (totalCapacityUnits > 0) body['total_capacity_units'] = totalCapacityUnits;
    if (temperature != null) body['temperature'] = temperature;
    if (divisions != null && divisions.isNotEmpty) body['divisions'] = divisions;

    return _saveInventory(
      () => apiClient.post(ApiConstants.storeRooms, body: body),
      refreshRooms: true,
    );
  }

  Future<bool> updateStoreRoom({
    required String storeRoomId,
    String? roomCode,
    String? roomName,
    String? description,
    double? temperature,
    bool clearTemperature = false,
    double? totalCapacityUnits,
    List<String>? divisions,
    List<StoreRoomDivisionModel>? divisionObjects,
  }) async {
    _errorMessage = null;
    final index = _storeRooms.indexWhere((r) => r.storeRoomId == storeRoomId);
    var nextDivisions = divisionObjects?.map((division) =>
        StoreRoomDivisionModel.fromJson(division.toJson())).toList();
    if (index != -1) {
      final existing = _storeRooms[index];
      if (nextDivisions == null && divisions != null) {
        nextDivisions = divisions.map((name) {
          final candidate = StoreRoomDivisionModel.fromJson(name);
          return existing.configuredDivisions.where(
            (division) => division.name.toLowerCase() == candidate.name.toLowerCase(),
          ).firstOrNull ?? candidate;
        }).toList();
      }
      if (nextDivisions != null) {
        final byId = {for (final division in nextDivisions) division.divisionId: division};
        if (byId.length != nextDivisions.length ||
            nextDivisions.map((division) => division.name.toLowerCase()).toSet().length != nextDivisions.length) {
          _errorMessage = 'Division names must be unique within a store room.';
          return false;
        }
        for (final item in existing.items) {
          final source = existing.divisionForItem(item);
          final target = source == null ? null : byId[source.divisionId];
          if (source != null && target == null) {
            _errorMessage = 'Reassign all items in "${source.name}" before deleting the division.';
            return false;
          }
        }
      }

    }

    final body = <String, dynamic>{};
    if (roomCode != null && roomCode.isNotEmpty) {
      body['room_code'] = roomCode.trim().toUpperCase();
    }
    if (roomName != null && roomName.isNotEmpty) {
      body['room_name'] = roomName.trim();
    }
    if (description != null) {
      body['description'] = description.trim();
    }
    if (clearTemperature || temperature != null) {
      body['temperature'] = clearTemperature ? null : temperature;
    }
    if (totalCapacityUnits != null) {
      body['total_capacity_units'] = totalCapacityUnits;
    }
    if (nextDivisions != null) {
      body['divisions'] = nextDivisions.map((d) => d.toJson()).toList();
    } else if (divisions != null) {
      body['divisions'] = divisions;
    }

    return _saveInventory(
      () => apiClient.put('${ApiConstants.storeRooms}/$storeRoomId', body: body),
      refreshRooms: true,
    );
  }

  Future<bool> deleteStoreRoom(String storeRoomId) async {
    return _saveInventory(
      () => apiClient.delete('${ApiConstants.storeRooms}/$storeRoomId'),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Items Management
  // ---------------------------------------------------------------------------

  int _itemsRequest = 0;

  bool get isLoadingItems => isPending('Items') && _items.isEmpty;

  Future<void> loadItems({bool silent = false}) => trackRead('Items', () async {
    final request = ++_itemsRequest;
    final tenant = apiClient.activeTenantId;
    final token = apiClient.authToken;
    bool isCurrent() =>
        request == _itemsRequest &&
        tenant == apiClient.activeTenantId &&
        token == apiClient.authToken;

    if (!silent && _items.isEmpty) _setLoading(true);
    try {
      final data = await apiClient.get(ApiConstants.items)
          .timeout(const Duration(seconds: 12));
      if (!isCurrent()) return;
      _items = (data as List).map((item) => ItemModel.fromJson(item)).toList();
      _errorMessage = null;
    } catch (error) {
      if (!isCurrent()) return;
      _items = [];
      _errorMessage = error.toString();
    } finally {
      if (isCurrent()) _setLoading(false);
    }
  });

  Future<String?> uploadItemImage(List<int> bytes, String filename) async {
    try {
      final res = await apiClient.multipartPost(
        '${ApiConstants.items}/upload-image',
        bytes: bytes,
        filename: filename,
        fileField: 'image',
      );
      if (res is Map<String, dynamic> && res['image_url'] != null) {
        return res['image_url'].toString();
      }
      return null;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return null;
    }
  }

  Future<bool> updateItemImage(
    String itemId,
    List<int> bytes,
    String filename,
  ) async {
    try {
      await apiClient.multipartPost(
        '${ApiConstants.items}/$itemId/image',
        bytes: bytes,
        filename: filename,
        fileField: 'image',
      );
      await loadItems(silent: true);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      return false;
    }
  }

  Future<bool> removeItemImage(String itemId) async {
    return _saveInventory(
      () => apiClient.put('${ApiConstants.items}/$itemId', body: {'image_url': null}),
      refreshItems: true,
    );
  }

  Future<bool> createItem({
    required String itemName,
    required String itemType,
    required String measurementUnit,
    String? packingMaterial,
    String? countryCode,
    double quantity = 1.0,
    double reorderThreshold = 0.0,
    String? imageUrl,
    String? description,
    bool? hasIngredients,
    List<ItemIngredientModel>? ingredients,
  }) async {
    final cleanName = itemName.trim();
    final body = <String, dynamic>{
      'item_name': cleanName,
      if (countryCode != null) 'country_code': countryCode,
      'item_type': itemType,
      'measurement_unit': measurementUnit,
      'quantity': quantity,
      'reorder_threshold_quantity': reorderThreshold,
    };

    if (packingMaterial != null) body['packing_material'] = packingMaterial;
    if (description != null) body['description'] = description;
    if (hasIngredients != null) body['has_ingredients'] = hasIngredients;
    if (ingredients != null) {
      body['ingredients'] = ingredients.map((i) => i.toJson()).toList();
    }

    if (imageUrl != null && imageUrl.isNotEmpty) {
      body['image_url'] = imageUrl;
    }

    return _saveInventory(
      () => apiClient.post(ApiConstants.items, body: body),
      refreshItems: true,
    );
  }

  Future<bool> updateItem({
    required String itemId,
    bool clearCountry = false,
    String? itemName,
    String? itemType,
    String? measurementUnit,
    String? packingMaterial,
    String? countryCode,
    double? quantity,
    double? reorderThreshold,
    String? imageUrl,
    String? description,
    bool? hasIngredients,
    List<ItemIngredientModel>? ingredients,
  }) async {
    final body = <String, dynamic>{
      if (countryCode != null || clearCountry) 'country_code': countryCode,
    };
    if (itemName != null && itemName.isNotEmpty) body['item_name'] = itemName.trim();
    if (itemType != null) body['item_type'] = itemType;
    if (measurementUnit != null) body['measurement_unit'] = measurementUnit;
    if (quantity != null) body['quantity'] = quantity;
    if (reorderThreshold != null) body['reorder_threshold_quantity'] = reorderThreshold;
    if (packingMaterial != null) body['packing_material'] = packingMaterial;
    if (description != null) body['description'] = description;
    if (hasIngredients != null) body['has_ingredients'] = hasIngredients;
    if (ingredients != null) {
      body['ingredients'] = ingredients.map((i) => i.toJson()).toList();
    }
    if (imageUrl != null) {
      body['image_url'] = imageUrl.isEmpty ? null : imageUrl;
    }

    return _saveInventory(
      () => apiClient.put('${ApiConstants.items}/$itemId', body: body),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Item Categories Management
  // ---------------------------------------------------------------------------

  bool get isLoadingItemCategories => isPending('ItemCategories') && _itemCategories.isEmpty;

  Future<void> loadItemCategories({bool silent = false}) => trackRead('ItemCategories', () async {
    try {
      await apiClient.loadPage(
        ApiConstants.itemCategories,
        refreshGroup: 'loadItemCategories',
        onReadError: (error) {
          _errorMessage = error.toString();
          _itemCategories = [];
          notifyListeners();
        },
        onData: (res) {
          _errorMessage = null;
          if (res is List) {
            _itemCategories = res
                .map((item) => ItemCategoryModel.fromJson(item))
                .toList();
            notifyListeners();
          }
        },
      );
    } catch (e) {
      _errorMessage = e.toString();
    }
  });

  Future<bool> createItemCategory({
    required String code,
    required String label,
  }) async {
    try {
      final res = await apiClient.post(
        ApiConstants.itemCategoryBase,
        body: {
          'code': code.trim().toUpperCase(),
          'label': label.trim(),
        },
      );
      if (res is Map<String, dynamic>) {
        final newCat = ItemCategoryModel.fromJson(res);
        _itemCategories.removeWhere((c) => c.code == newCat.code);
        _itemCategories.add(newCat);
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateItemCategory({
    required String code,
    required String label,
  }) async {
    try {
      final res = await apiClient.put(
        ApiConstants.itemCategoryDetail(code),
        body: {
          'label': label.trim(),
        },
      );
      if (res is Map<String, dynamic>) {
        final updatedCat = ItemCategoryModel.fromJson(res);
        final idx = _itemCategories.indexWhere((c) => c.code == code);
        if (idx != -1) {
          _itemCategories[idx] = updatedCat;
        }
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<int> checkCategoryItemsCount(String code) async {
    try {
      final res = await apiClient.get(ApiConstants.itemCategoryItemsCount(code));
      if (res is Map<String, dynamic> && res['count'] != null) {
        return (res['count'] as num).toInt();
      }
    } catch (_) {}
    return _items.where((i) => i.itemType == code).length;
  }

  Future<bool> deleteItemCategory(String code) async {
    try {
      await apiClient.delete(ApiConstants.itemCategoryDetail(code));
      // Remove local items belonging to this category
      _items.removeWhere((i) => i.itemType == code);
      _itemCategories.removeWhere((c) => c.code == code);
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Packaging Materials Management
  // ---------------------------------------------------------------------------

  bool get isLoadingPackagingMaterials => isPending('PackagingMaterials') && _packagingMaterials.isEmpty;

  Future<void> loadPackagingMaterials({bool silent = false}) => trackRead('PackagingMaterials', () async {
    try {
      await apiClient.loadPage(
        ApiConstants.packagingMaterials,
        refreshGroup: 'loadPackagingMaterials',
        onReadError: (error) {
          _errorMessage = error.toString();
          _packagingMaterials = [];
          notifyListeners();
        },
        onData: (res) {
          _errorMessage = null;
          if (res is List) {
            _packagingMaterials = res
                .map((item) => PackagingMaterialModel.fromJson(item))
                .toList();
            notifyListeners();
          }
        },
      );
    } catch (e) {
      _errorMessage = e.toString();
    }
  });

  Future<bool> createPackagingMaterial({
    required String name,
  }) async {
    try {
      final res = await apiClient.post(
        ApiConstants.packagingMaterialBase,
        body: {
          'name': name.trim(),
        },
      );
      if (res is Map<String, dynamic>) {
        final newMat = PackagingMaterialModel.fromJson(res);
        _packagingMaterials.removeWhere(
            (m) => m.name.toLowerCase() == newMat.name.toLowerCase());
        _packagingMaterials.add(newMat);
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<bool> updatePackagingMaterial({
    required String idOrName,
    required String name,
  }) async {
    try {
      final res = await apiClient.put(
        ApiConstants.packagingMaterialDetail(idOrName),
        body: {
          'name': name.trim(),
        },
      );
      if (res is Map<String, dynamic>) {
        final updatedMat = PackagingMaterialModel.fromJson(res);
        final idx = _packagingMaterials.indexWhere((m) =>
            m.materialId == idOrName ||
            m.name.toLowerCase() == idOrName.toLowerCase());
        if (idx != -1) {
          _packagingMaterials[idx] = updatedMat;
        }
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<int> checkPackagingMaterialItemsCount(String idOrName) async {
    try {
      final res = await apiClient
          .get(ApiConstants.packagingMaterialItemsCount(idOrName));
      if (res is Map<String, dynamic> && res['count'] != null) {
        return (res['count'] as num).toInt();
      }
    } catch (_) {}
    return _items
        .where((i) =>
            i.itemType == 'PACKAGING' &&
            i.itemName.toLowerCase() == idOrName.toLowerCase())
        .length;
  }

  Future<bool> deletePackagingMaterial(String idOrName) async {
    try {
      await apiClient.delete(ApiConstants.packagingMaterialDetail(idOrName));
      _items.removeWhere((i) =>
          i.itemType == 'PACKAGING' &&
          (i.itemName.toLowerCase() == idOrName.toLowerCase() ||
              i.itemId == idOrName));
      _packagingMaterials.removeWhere((m) =>
          m.materialId == idOrName ||
          m.name.toLowerCase() == idOrName.toLowerCase());
      notifyListeners();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  // ---------------------------------------------------------------------------
  // Store Room Item Operations (Dedicated inventory operation inside rooms)
  // ---------------------------------------------------------------------------

  Future<bool> addItemToStoreRoom({
    required String storeRoomId,
    required String itemId,
    String? division,
    String? divisionId,
    double quantity = 0.0,
  }) async {
    final qty = quantity < 0 ? 0.0 : quantity;
    final roomIdx = _storeRooms.indexWhere((r) => r.storeRoomId == storeRoomId);
    String div = division?.trim() ?? '';
    String divId = divisionId?.trim() ?? '';

    if (roomIdx != -1) {
      final room = _storeRooms[roomIdx];
      if (divId.isEmpty) {
        divId = room.getDivisionId(div);
      }
      div = room.getDivisionName(divId, fallback: div);
    }

    final payload = <String, dynamic>{
      'item_id': itemId,
      'division': div,
      'quantity': qty,
    };
    if (divId.isNotEmpty) {
      payload['division_id'] = divId;
    }

    return _saveInventory(
      () => apiClient.post('${ApiConstants.storeRooms}/$storeRoomId/items', body: payload),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  Future<bool> updateStoreRoomItemQuantity({
    required String storeRoomId,
    required String itemId,
    required double quantity,
    String? division,
    String? divisionId,
    double? minCount,
  }) async {
    final qty = quantity < 0 ? 0.0 : quantity;

    final roomIdx = _storeRooms.indexWhere((r) => r.storeRoomId == storeRoomId);
    String divId = divisionId?.trim() ?? '';
    String? div = division?.trim();

    if (roomIdx != -1) {
      final room = _storeRooms[roomIdx];
      final existingItems = room.items;
      final itemSubIdx = existingItems.indexWhere((it) {
        if (divId.isNotEmpty && it.divisionId.isNotEmpty) {
          return it.itemId == itemId && it.divisionId == divId;
        }
        if (div != null && div.isNotEmpty) {
          return it.itemId == itemId && it.division == div;
        }
        return it.itemId == itemId;
      });

      if (itemSubIdx != -1) {
        final current = existingItems[itemSubIdx];
        if (divId.isEmpty) divId = current.divisionId;
        if (div == null || div.isEmpty) div = current.division;
      }
    }

    final payload = <String, dynamic>{
      'quantity': qty,
    };
    if (div != null && div.isNotEmpty) {
      payload['division'] = div;
    }
    if (divId.isNotEmpty) {
      payload['division_id'] = divId;
    }
    if (minCount != null) payload['min_count'] = minCount < 0 ? 0.0 : minCount;

    return _saveInventory(
      () => apiClient.put('${ApiConstants.storeRooms}/$storeRoomId/items/$itemId/quantity', body: payload),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  Future<bool> moveStoreRoomItem({
    required String storeRoomId,
    required StoreRoomItemModel source,
    required String targetDivisionId,
  }) async {
    _errorMessage = null;
    final roomIndex = _storeRooms.indexWhere((room) => room.storeRoomId == storeRoomId);
    if (roomIndex < 0) return false;
    final room = _storeRooms[roomIndex];
    final target = room.configuredDivisions.where((division) => division.divisionId == targetDivisionId).firstOrNull;
    if (target == null) {
      _errorMessage = 'Choose an existing destination division.';
      return false;
    }
    String divisionId(StoreRoomItemModel item) =>
        room.divisionForItem(item)?.divisionId ?? item.divisionId;
    final sourceId = divisionId(source);
    if (sourceId == targetDivisionId) return true;
    final items = room.items.toList();
    final sourceIndex = items.indexWhere((item) => item.itemId == source.itemId && divisionId(item) == sourceId);
    if (sourceIndex < 0) {
      _errorMessage = 'Item not found in the source division.';
      return false;
    }
    final from = items[sourceIndex];
    return _saveInventory(
      () => apiClient.put('${ApiConstants.storeRooms}/$storeRoomId/items/${source.itemId}/division', body: {
        'source_division_id': sourceId,
        'source_division': from.division,
        'division_id': targetDivisionId,
      }),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  Future<bool> removeItemFromStoreRoom({
    required String storeRoomId,
    required String itemId,
  }) async {
    return _saveInventory(
      () => apiClient.delete('${ApiConstants.storeRooms}/$storeRoomId/items/$itemId'),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  Future<bool> deleteItem(String itemId) async {
    return _saveInventory(
      () => apiClient.delete('${ApiConstants.items}/$itemId'),
      refreshItems: true,
      refreshRooms: true,
    );
  }

  // ---------------------------------------------------------------------------
  // Stock Batches
  // ---------------------------------------------------------------------------

  Future<void> loadStockBatches() async {
    try {
      await apiClient.loadPage(
        ApiConstants.stockBatches,
        refreshGroup: 'loadStockBatches',
        onReadError: (error) {
          _errorMessage = error.toString();
          _stockBatches = [];
          notifyListeners();
        },
        onData: (res) {
          _errorMessage = null;
          if (res is List) {
            _stockBatches = res
                .map((item) => StockBatchModel.fromJson(item))
                .toList();
            notifyListeners();
          }
        },
      );
    } catch (e) {
      _errorMessage = e.toString();
    }
  }

  Future<void> loadExpiringSoon([int days = 7]) async {
    try {
      await apiClient.loadPage(
        '${ApiConstants.expiringSoonBatches}?days=$days',
        refreshGroup: 'loadExpiringSoon',
        onReadError: (error) {
          _errorMessage = error.toString();
          _expiringSoonBatches = [];
          notifyListeners();
        },
        onData: (res) {
          _errorMessage = null;
          if (res is List) {
            _expiringSoonBatches = res
                .map((item) => StockBatchModel.fromJson(item))
                .toList();
            notifyListeners();
          }
        },
      );
    } catch (_) {}
  }

  Future<bool> inwardBatchReceipt({
    required String itemId,
    required String batchNumber,
    required String storeRoomId,
    required String storageLocationId,
    required double quantity,
    required DateTime manufacturingDate,
    required DateTime expiryDate,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      await apiClient.post(ApiConstants.stockBatches, body: {
        'item_id': itemId,
        'batch_number': batchNumber.trim().toUpperCase(),
        'store_room_id': storeRoomId,
        'storage_location_id': storageLocationId.trim(),
        'available_quantity': quantity,
        'manufacturing_date': manufacturingDate.toIso8601String(),
        'expiry_date': expiryDate.toIso8601String(),
      });
      await Future.wait([
        loadStockBatches(),
        loadStoreRooms(silent: true),
        loadItems(silent: true),
      ]);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  Future<FefoAllocationResult?> getFefoAllocationSuggestion({
    required String itemId,
    required double requestedQuantity,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      final res = await apiClient.post(ApiConstants.suggestFefo, body: {
        'item_id': itemId,
        'requested_quantity': requestedQuantity,
      });
      _setLoading(false);
      if (res is Map<String, dynamic>) {
        return FefoAllocationResult.fromJson(res);
      }
      return null;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return null;
    }
  }

  Future<bool> confirmBatchDeduction({
    required String itemId,
    required List<Map<String, dynamic>> deductions,
    String? purpose,
  }) async {
    _setLoading(true);
    _errorMessage = null;
    try {
      final body = <String, dynamic>{
        'item_id': itemId,
        'deductions': deductions,
      };
      if (purpose != null) body['purpose'] = purpose;
      await apiClient.post(ApiConstants.deductBatches, body: body);
      await Future.wait([
        loadStockBatches(),
        loadStoreRooms(silent: true),
        loadItems(silent: true),
      ]);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      _setLoading(false);
      return false;
    }
  }

  void _setLoading(bool val) {
    _isLoading = val;
    notifyListeners();
  }
}
