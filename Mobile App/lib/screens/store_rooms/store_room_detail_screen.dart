import '../../widgets/cpms_web_nav_actions.dart';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:cpms_mobile/widgets/cpms_skeleton.dart';

import '../../widgets/cpms_filter_menu.dart';
import '../../widgets/cpms_page_route.dart';

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../widgets/cpms_search_bar.dart';
import '../../widgets/cpms_page_title.dart';
import '../../widgets/cpms_form_page.dart';
import '../../widgets/cpms_stock_quantity_input.dart';

import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/constants/permissions.dart';
import '../../providers/inventory_provider.dart';
import '../../providers/tenant_provider.dart';
import '../../services/data_export_service.dart';
import '../../widgets/export_options_dialog.dart';
import '../items/create_item_screen.dart';
import 'store_room_item_detail_screen.dart';

class StoreRoomDetailScreen extends StatefulWidget {
  final StoreRoomModel room;
  final bool embedded;
  final VoidCallback? onDeleted;

  const StoreRoomDetailScreen({
    super.key,
    required this.room,
    this.embedded = false,
    this.onDeleted,
  });

  @override
  State<StoreRoomDetailScreen> createState() => _StoreRoomDetailScreenState();
}

class _StoreRoomDetailScreenState extends State<StoreRoomDetailScreen> {
  final _itemSearchController = TextEditingController();

  @override
  void dispose() {
    _itemSearchController.dispose();
    super.dispose();
  }

  void _showAddDivisionDialog(StoreRoomModel room) {
    final divController = TextEditingController();

    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: const Text(
          'Add New Division',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.black,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter a section, rack, or aisle name to partition this store room.',
              style: TextStyle(fontSize: 13, color: AppTheme.secondaryInk),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: divController,
              autofocus: true,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                filled: true,
                fillColor: AppTheme.softSurface,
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
                prefixIcon: const Icon(Icons.grid_view_outlined, size: 20),
              ),
            ),
          ],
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
              backgroundColor: AppTheme.adminStorage,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              final newDiv = divController.text.trim();
              if (newDiv.isEmpty) return;
              Navigator.pop(ctx);

              final inventory = context.read<InventoryProvider>();
              final updatedDivs = [...room.divisions, newDiv];
              final ok = await inventory.updateStoreRoom(
                storeRoomId: room.storeRoomId,
                roomName: room.roomName,
                divisions: updatedDivs,
              );

              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Added division "$newDiv" successfully'
                          : (inventory.errorMessage ??
                                'Failed to add division'),
                    ),
                    backgroundColor: ok ? AppTheme.ink : Colors.red.shade700,
                  ),
                );
              }
            },
            child: const Text(
              'Add Division',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _showEditDivisionDialog(StoreRoomModel room, int index) {
    if (index < 0 || index >= room.divisions.length) return;
    final currentDivName = room.divisions[index];
    final divController = TextEditingController(text: currentDivName);
    final roomItems = room.items;
    final itemsInDiv = roomItems
        .where((i) => i.division == currentDivName)
        .length;

    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: const Row(
          children: [
            Icon(Icons.edit_outlined, size: 20, color: Colors.black),
            SizedBox(width: 8),
            Text(
              'Edit Division',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: Colors.black,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Update the name of this division. All assigned items will be updated automatically.',
              style: TextStyle(fontSize: 13, color: AppTheme.secondaryInk),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: divController,
              autofocus: true,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                filled: true,
                fillColor: AppTheme.softSurface,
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
                prefixIcon: const Icon(Icons.grid_view_outlined, size: 20),
              ),
            ),
            if (itemsInDiv > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.softSurface,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppTheme.workspaceBorder),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 16,
                      color: AppTheme.ink,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '$itemsInDiv allocated items will be safely moved to the updated division.',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFDC2626),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  _confirmDeleteDivision(room, index);
                },
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text(
                  'Delete',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: AppTheme.secondaryInk),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.adminStorage,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () async {
                      final updatedName = divController.text.trim();
                      if (updatedName.isEmpty ||
                          updatedName == currentDivName) {
                        Navigator.pop(ctx);
                        return;
                      }
                      Navigator.pop(ctx);

                      final inventory = context.read<InventoryProvider>();
                      final updatedDivisions = room.configuredDivisions
                          .toList();
                      updatedDivisions[index] = updatedDivisions[index]
                          .copyWith(name: updatedName);
                      final ok = await inventory.updateStoreRoom(
                        storeRoomId: room.storeRoomId,
                        divisionObjects: updatedDivisions,
                      );

                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Division updated to "$updatedName"'
                                  : (inventory.errorMessage ??
                                        'Failed to update division'),
                            ),
                            backgroundColor: ok
                                ? AppTheme.ink
                                : Colors.red.shade700,
                          ),
                        );
                      }
                    },
                    child: const Text(
                      'Save Changes',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _warnDivisionOccupied(String divisionName) {
    openCpmsPage<void>(
      context: context,
      builder: (context) => CpmsFormPage(
        icon: Icons.warning_amber_rounded,
        title: const Text('Reassign items first'),
        content: Text(
          'Move all items in "$divisionName" to another division before deleting it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteDivision(StoreRoomModel room, int index) async {
    final divisions = room.configuredDivisions;
    if (index < 0 || index >= divisions.length) return;
    final division = divisions[index];
    if (room.itemsInDivision(division.divisionId) > 0) {
      _warnDivisionOccupied(division.name);
      return;
    }
    final confirmed = await openCpmsPage<bool>(
      context: context,
      builder: (context) => CpmsFormPage(
        icon: Icons.delete_outline,
        title: const Text('Delete division?'),
        content: Text('Remove "${division.name}" from this store room?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Delete division'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final inventory = context.read<InventoryProvider>();
    final current = inventory.storeRooms
        .where((entry) => entry.storeRoomId == room.storeRoomId)
        .firstOrNull;
    if (current == null) return;
    if (current.itemsInDivision(division.divisionId) > 0) {
      _warnDivisionOccupied(division.name);
      return;
    }
    final saved = await inventory.updateStoreRoom(
      storeRoomId: room.storeRoomId,
      divisionObjects: current.configuredDivisions
          .where((entry) => entry.divisionId != division.divisionId)
          .toList(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved
              ? 'Division removed.'
              : inventory.errorMessage ?? 'Could not delete division.',
        ),
      ),
    );
  }

  void _showEditRoomBottomSheet(StoreRoomModel room) {
    final nameCtrl = TextEditingController(text: room.roomName);
    final descCtrl = TextEditingController(text: room.description);
    final tempCtrl = TextEditingController(
      text: room.temperature != null ? room.temperature.toString() : '',
    );
    final divisionCtrls = <TextEditingController, String?>{
      for (final division in room.configuredDivisions)
        TextEditingController(text: division.name): division.divisionId,
    };

    final formKey = GlobalKey<FormState>();

    openCpmsSelectionPage(
      context: context,
      title: 'Edit store room',
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height,
            ),
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Edit Store Room Details',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.black54),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(color: AppTheme.softSurface),
                  const SizedBox(height: 10),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'STORE ROOM NAME *',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.secondaryInk,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: nameCtrl,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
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
                            ),
                            validator: (v) => v == null || v.trim().isEmpty
                                ? 'Room name is required'
                                : null,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'DESCRIPTION (OPTIONAL)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.secondaryInk,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: descCtrl,
                            maxLines: 2,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                            decoration: InputDecoration(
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
                            ),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'TEMPERATURE (°C) (OPTIONAL)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.secondaryInk,
                              letterSpacing: 0.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: tempCtrl,
                            validator: (value) {
                              final input = value?.trim() ?? '';
                              if (input.isEmpty) return null;
                              return double.tryParse(input)?.isFinite == true
                                  ? null
                                  : 'Enter a valid temperature';
                            },
                            keyboardType: const TextInputType.numberWithOptions(
                              signed: true,
                              decimal: true,
                            ),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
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
                                  color: Colors.black,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'CONFIGURED DIVISIONS',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppTheme.secondaryInk,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () {
                                  setSheetState(() {
                                    divisionCtrls[TextEditingController()] =
                                        null;
                                  });
                                },
                                icon: const Icon(
                                  Icons.add,
                                  size: 16,
                                  color: Colors.black,
                                ),
                                label: const Text(
                                  'Add Section',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ...divisionCtrls.keys.map((controller) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: controller,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Section name',
                                        isDense: true,
                                        filled: true,
                                        fillColor: AppTheme.softSurface,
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
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Color(0xFFDC2626),
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      final divisionId =
                                          divisionCtrls[controller];
                                      final current = context
                                          .read<InventoryProvider>()
                                          .storeRooms
                                          .where(
                                            (entry) =>
                                                entry.storeRoomId ==
                                                room.storeRoomId,
                                          )
                                          .firstOrNull;
                                      if (divisionId != null &&
                                          (current?.itemsInDivision(
                                                    divisionId,
                                                  ) ??
                                                  0) >
                                              0) {
                                        _warnDivisionOccupied(
                                          controller.text.trim(),
                                        );
                                        return;
                                      }
                                      setSheetState(
                                        () => divisionCtrls.remove(controller),
                                      );
                                      WidgetsBinding.instance
                                          .addPostFrameCallback(
                                            (_) => controller.dispose(),
                                          );
                                    },
                                  ),
                                ],
                              ),
                            );
                          }),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.adminStorage,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        final messenger = ScaffoldMessenger.of(context);
                        final inventory = context.read<InventoryProvider>();
                        final divisions = [
                          for (final entry in divisionCtrls.entries)
                            if (entry.key.text.trim().isNotEmpty)
                              StoreRoomDivisionModel.fromJson({
                                'division_id': entry.value,
                                'name': entry.key.text.trim(),
                              }),
                        ];
                        final temp = tempCtrl.text.trim().isNotEmpty
                            ? double.tryParse(tempCtrl.text.trim())
                            : null;

                        final ok = await inventory.updateStoreRoom(
                          storeRoomId: room.storeRoomId,
                          roomName: nameCtrl.text.trim(),
                          description: descCtrl.text.trim(),
                          temperature: temp,
                          clearTemperature: temp == null,
                          divisionObjects: divisions,
                        );

                        if (ok && ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Store room updated successfully'
                                    : (inventory.errorMessage ??
                                          'Update failed'),
                              ),
                              backgroundColor: ok
                                  ? AppTheme.ink
                                  : Colors.red.shade700,
                            ),
                          );
                        }
                      },
                      child: const Text(
                        'Save Changes',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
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

  void _confirmDeleteRoom(StoreRoomModel room) {
    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: Text(
          'Delete ${room.roomName}?',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Colors.black,
          ),
        ),
        content: Text(
          'Remove "${room.roomName}" from the store room list? It must have no remaining stock or active batches.',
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
              style: TextStyle(color: AppTheme.secondaryInk),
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
              final ok = await inventory.deleteStoreRoom(room.storeRoomId);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Store room deleted successfully'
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

  String _itemSearchQuery = '';
  String? _selectedDivisionFilter;
  String? _selectedTypeFilter;
  bool _sortAscending = true;

  void _showAddItemToRoomSheet(StoreRoomModel room) {
    openCpmsSelectionPage(
      context: context,
      title: 'Add item to store room',
      builder: (ctx) => _AddItemToRoomModal(
        room: room,
        onItemAssigned: () {
          if (mounted) setState(() {});
        },
      ),
    );
  }

  // ignore: unused_element
  void _showSetMinimumCountDialog(
    ItemModel item,
    StoreRoomItemModel sri,
    StoreRoomModel room,
  ) {
    final controller = TextEditingController(
      text: sri.minCount.toStringAsFixed(
        sri.minCount.truncateToDouble() == sri.minCount ? 0 : 2,
      ),
    );
    final formKey = GlobalKey<FormState>();
    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        icon: Icons.notifications_outlined,
        title: Text(
          'Minimum Count: ${item.itemName}',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Minimum count',
              helperText: 'Set to 0 to disable the minimum.',
            ),
            validator: (value) {
              final count = double.tryParse(value?.trim() ?? '');
              if (count == null || count < 0)
                return 'Enter a valid non-negative count';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.adminStorage,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final minCount = double.parse(controller.text.trim());
              Navigator.pop(ctx);
              await context
                  .read<InventoryProvider>()
                  .updateStoreRoomItemQuantity(
                    storeRoomId: room.storeRoomId,
                    itemId: item.itemId,
                    quantity: sri.quantity,
                    minCount: minCount,
                  );
            },
            child: const Text('Save Minimum'),
          ),
        ],
      ),
    );
  }

  // ignore: unused_element

  // ignore: unused_element
  void _confirmRemoveItemFromRoom(ItemModel item, StoreRoomModel room) {
    final messenger = ScaffoldMessenger.of(context);
    final inventory = context.read<InventoryProvider>();
    openCpmsPage(
      context: context,
      builder: (ctx) => CpmsFormPage(
        title: const Text(
          'Remove from Store Room?',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        content: Text(
          'Are you sure you want to remove "${item.itemName}" from "${room.roomName}"? The item will remain in your tenant catalog.',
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
              style: TextStyle(color: AppTheme.secondaryInk),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
              foregroundColor: Colors.white,
              shape: const StadiumBorder(),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final ok = await inventory.removeItemFromStoreRoom(
                storeRoomId: room.storeRoomId,
                itemId: item.itemId,
              );
              if (mounted) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? 'Removed "${item.itemName}" from ${room.roomName}'
                          : (inventory.errorMessage ?? 'Failed to remove item'),
                    ),
                    backgroundColor: ok ? AppTheme.ink : Colors.red.shade700,
                  ),
                );
              }
            },
            child: const Text(
              'Remove Item',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final tenant = context.watch<TenantProvider>();
    final isAdmin = tenant.isTenantAdmin;
    final canUpdate =
        isAdmin || tenant.hasPermission(AppPermissions.storeroomUpdate);
    final canManage =
        isAdmin || tenant.hasPermission(AppPermissions.storeroomManage);
    final canDelete =
        isAdmin || tenant.hasPermission(AppPermissions.storeroomDelete);

    final currentRoom = inventory.storeRooms.firstWhere(
      (r) => r.storeRoomId == widget.room.storeRoomId,
      orElse: () => widget.room,
    );

    final temperature = currentRoom.temperatureLabel;
    final roomItems = currentRoom.items;

    // Filter items based on search and filters
    var filteredItems = roomItems.where((sri) {
      final item = inventory.items.firstWhere(
        (i) => i.itemId == sri.itemId,
        orElse: () => ItemModel(
          itemId: sri.itemId,
          tenantId: currentRoom.tenantId,
          itemName: sri.itemId,
          itemType: 'FINISHED GOOD',
          measurementUnit: 'UNIT',
          reorderThresholdQuantity: 0,
          totalAvailableStock: sri.quantity,
          isBelowReorderThreshold: false,
          reorderShortfallQuantity: 0,
          isActive: true,
        ),
      );

      if (_itemSearchQuery.isNotEmpty) {
        final q = _itemSearchQuery.toLowerCase();
        final divName = currentRoom.displayDivisionName(sri);
        final matches =
            item.itemName.toLowerCase().contains(q) ||
            item.specification.toLowerCase().contains(q) ||
            divName.toLowerCase().contains(q) ||
            sri.division.toLowerCase().contains(q);
        if (!matches) return false;
      }

      if (_selectedDivisionFilter != null && _selectedDivisionFilter != 'All') {
        final divName = currentRoom.displayDivisionName(sri);
        final selectedFilter = _selectedDivisionFilter!;
        if (divName != selectedFilter &&
            sri.division != selectedFilter &&
            sri.divisionId != currentRoom.getDivisionId(selectedFilter)) {
          return false;
        }
      }

      if (_selectedTypeFilter != null && _selectedTypeFilter != 'All') {
        if (!item.itemType.toLowerCase().contains(
          _selectedTypeFilter!.toLowerCase(),
        ))
          return false;
      }

      return true;
    }).toList();

    // Sort items
    filteredItems.sort((a, b) {
      final itemA = inventory.items.firstWhere(
        (i) => i.itemId == a.itemId,
        orElse: () => ItemModel(
          itemId: a.itemId,
          tenantId: '',
          itemName: a.itemId,
          itemType: '',
          measurementUnit: '',
          reorderThresholdQuantity: 0,
          totalAvailableStock: 0,
          isBelowReorderThreshold: false,
          reorderShortfallQuantity: 0,
          isActive: true,
        ),
      );
      final itemB = inventory.items.firstWhere(
        (i) => i.itemId == b.itemId,
        orElse: () => ItemModel(
          itemId: b.itemId,
          tenantId: '',
          itemName: b.itemId,
          itemType: '',
          measurementUnit: '',
          reorderThresholdQuantity: 0,
          totalAvailableStock: 0,
          isBelowReorderThreshold: false,
          reorderShortfallQuantity: 0,
          isActive: true,
        ),
      );
      return _sortAscending
          ? itemA.itemName.compareTo(itemB.itemName)
          : itemB.itemName.compareTo(itemA.itemName);
    });

    final totalUnits = roomItems
        .fold<double>(0, (sum, sri) => sum + sri.quantity)
        .toInt();
    final divisionsList = ['All', ...currentRoom.divisions];
    final typeList = [
      'All',
      'Finished Good',
      'Raw Material',
      'Packaging',
      'WIP',
    ];

    final inlineRoom = kIsWeb && widget.embedded;
    final roomActions = <Widget>[
      CpmsToolbarAction(
        label: 'Export',
        icon: const Icon(Icons.file_download_outlined, size: 20),
        tooltip: 'Export Room Inventory',
        onPressed: filteredItems.isEmpty
            ? null
            : () {
                final safeName = currentRoom.roomName.replaceAll(
                  RegExp(r'[^a-zA-Z0-9_-]'),
                  '_',
                );
                ExportOptionsDialog.show(
                  context,
                  title: 'Export ${currentRoom.roomName}',
                  subtitle:
                      'Export ${filteredItems.length} item(s) in this store room as PDF, CSV, or print.',
                  baseFileName: 'CPMS-StoreRoom-$safeName',
                  onGeneratePdf: () => DataExportService.generateStoreRoomPdf(
                    room: currentRoom,
                    roomItems: filteredItems,
                    allItems: inventory.items,
                  ),
                  onGenerateCsv: () async =>
                      DataExportService.generateStoreRoomCsvBytes(
                        room: currentRoom,
                        roomItems: filteredItems,
                        allItems: inventory.items,
                      ),
                );
              },
      ),
      CpmsToolbarAction(
        label: 'Refresh',
        icon: const Icon(Icons.refresh, size: 20),
        tooltip: 'Refresh',
        onPressed: () {
          inventory.loadStoreRooms();
          inventory.loadItems();
        },
      ),
    ];

    return Scaffold(
      backgroundColor: AppTheme.adminCanvas,
      appBar: inlineRoom
          ? null
          : AppBar(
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
                              color: AppTheme.ink,
                              size: 22,
                            ),
                      onPressed: () => Navigator.pop(context),
                    ),
              title: CpmsPageTitle(
                currentRoom.roomName,
                icon: Icons.warehouse_outlined,
                accent: AppTheme.adminStorage,
              ),
              actions: [
                ...roomActions,
                CpmsWebNavActions(enabled: !widget.embedded),
              ],
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: AppTheme.workspaceBorder),
              ),
            ),
      body: RefreshIndicator(
        color: AppTheme.ink,
        onRefresh: () async {
          await Future.wait([
            inventory.loadStoreRooms(),
            inventory.loadItems(),
          ]);
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTheme.pageHorizontalPadding,
            vertical: 24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth:
                    AppTheme.pageMaxWidth - 2 * AppTheme.pageHorizontalPadding,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. TOP HERO CARD
                  Container(
                    padding: const EdgeInsets.all(24),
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
                    child: LayoutBuilder(
                      builder: (context, heroConstraints) {
                        final isNarrow = heroConstraints.maxWidth < 640;

                        final leftInfo = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: AppTheme.adminStorageTint,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(
                                    Icons.warehouse_outlined,
                                    color: AppTheme.adminStorage,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        currentRoom.roomName,
                                        style: const TextStyle(
                                          fontSize: 22,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.ink,
                                          letterSpacing: -0.4,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (inlineRoom) ...roomActions,
                              ],
                            ),
                            if (currentRoom.description.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                currentRoom.description,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: AppTheme.secondaryInk,
                                  height: 1.45,
                                ),
                              ),
                            ],
                          ],
                        );

                        Widget metricCard(String label, String value) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: AppTheme.workspaceBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: 16,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      label,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.secondaryInk,
                                        letterSpacing: 0.6,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 36,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: isNarrow
                                        ? Alignment.centerLeft
                                        : Alignment.centerRight,
                                    child: Text(
                                      value,
                                      style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.ink,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }

                        final metrics = Row(
                          mainAxisSize: isNarrow
                              ? MainAxisSize.max
                              : MainAxisSize.min,
                          children: [
                            if (temperature != null) ...[
                              if (isNarrow)
                                Expanded(
                                  child: metricCard('TEMPERATURE', temperature),
                                )
                              else
                                SizedBox(
                                  width: 170,
                                  child: metricCard('TEMPERATURE', temperature),
                                ),
                              const SizedBox(width: 12),
                            ],
                            if (isNarrow)
                              Expanded(
                                child: metricCard(
                                  'STORE ROOM ITEMS',
                                  '${roomItems.length}',
                                ),
                              )
                            else
                              SizedBox(
                                width: 170,
                                child: metricCard(
                                  'STORE ROOM ITEMS',
                                  '${roomItems.length}',
                                ),
                              ),
                          ],
                        );

                        if (isNarrow) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              leftInfo,
                              const SizedBox(height: 16),
                              metrics,
                            ],
                          );
                        }

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: leftInfo),
                            const SizedBox(width: 24),
                            metrics,
                          ],
                        );
                      },
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 2. MAIN STORE ROOM ITEMS CARD
                  Container(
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Card Header
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 18,
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 10,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.inventory_2_outlined,
                                    size: 20,
                                    color: AppTheme.ink,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'STORE ROOM ITEMS',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.ink,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.ink,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${roomItems.length}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (canUpdate)
                                FilledButton.icon(
                                  onPressed: () =>
                                      _showAddItemToRoomSheet(currentRoom),
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text(
                                    'Add Item',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AppTheme.adminStorage,
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                    shape: const StadiumBorder(),
                                    elevation: 0,
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // Search and Filter Bar
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                          child: LayoutBuilder(
                            builder: (context, filterConstraints) {
                              final isNarrow = filterConstraints.maxWidth < 640;

                              final searchWidget = CpmsSearchBar(
                                controller: _itemSearchController,
                                hintText: 'Search room items',
                                accentColor: AppTheme.adminStorage,
                                height: 44,
                                onChanged: (value) =>
                                    setState(() => _itemSearchQuery = value),
                              );

                              final filterButtons = [
                                // Division Filter Popup
                                PopupMenuButton<String>(
                                  initialValue:
                                      _selectedDivisionFilter ?? 'All',
                                  onSelected: (val) {
                                    if (val == '__manage__') {
                                      _showAddDivisionDialog(currentRoom);
                                    } else if (val == '__edit_first__') {
                                      _showEditDivisionDialog(currentRoom, 0);
                                    } else {
                                      setState(
                                        () => _selectedDivisionFilter =
                                            val == 'All' ? null : val,
                                      );
                                    }
                                  },
                                  itemBuilder: (ctx) => [
                                    ...divisionsList.map(
                                      (d) => PopupMenuItem<String>(
                                        value: d,
                                        child: Text(
                                          d,
                                          style: const TextStyle(fontSize: 13),
                                        ),
                                      ),
                                    ),
                                    if (canManage) ...[
                                      const PopupMenuDivider(),
                                      const PopupMenuItem<String>(
                                        value: '__manage__',
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.add_circle_outline,
                                              size: 16,
                                              color: AppTheme.ink,
                                            ),
                                            SizedBox(width: 8),
                                            Text(
                                              'Add Division',
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (currentRoom.divisions.isNotEmpty)
                                        const PopupMenuItem<String>(
                                          value: '__edit_first__',
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.edit_outlined,
                                                size: 16,
                                                color: AppTheme.ink,
                                              ),
                                              SizedBox(width: 8),
                                              Text(
                                                'Edit Divisions',
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ],
                                  ],
                                  child: Container(
                                    height: 40,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppTheme.workspaceBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.local_offer_outlined,
                                          size: 15,
                                          color: AppTheme.secondaryInk,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Division: ${_selectedDivisionFilter ?? 'All'}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),

                                // Type Filter Popup
                                PopupMenuButton<String>(
                                  initialValue: _selectedTypeFilter ?? 'All',
                                  onSelected: (val) => setState(
                                    () => _selectedTypeFilter = val == 'All'
                                        ? null
                                        : val,
                                  ),
                                  itemBuilder: (ctx) => typeList
                                      .map(
                                        (t) => PopupMenuItem<String>(
                                          value: t,
                                          child: Text(
                                            t,
                                            style: const TextStyle(
                                              fontSize: 13,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                  child: Container(
                                    height: 40,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: AppTheme.workspaceBorder,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.filter_alt_outlined,
                                          size: 15,
                                          color: AppTheme.secondaryInk,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Type: ${_selectedTypeFilter ?? 'All'}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.ink,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ];

                              if (isNarrow) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    searchWidget,
                                    const SizedBox(height: 10),
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(children: filterButtons),
                                    ),
                                  ],
                                );
                              }

                              return Row(
                                children: [
                                  Expanded(child: searchWidget),
                                  const SizedBox(width: 10),
                                  ...filterButtons,
                                ],
                              );
                            },
                          ),
                        ),

                        // Table Divider
                        const Divider(
                          height: 1,
                          color: AppTheme.workspaceBorder,
                        ),

                        // Table Header
                        Container(
                          color: AppTheme.softSurface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              // Name
                              Expanded(
                                child: InkWell(
                                  onTap: () => setState(
                                    () => _sortAscending = !_sortAscending,
                                  ),
                                  child: Row(
                                    children: [
                                      const Text(
                                        'Name',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.secondaryInk,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        _sortAscending
                                            ? Icons.keyboard_arrow_down
                                            : Icons.keyboard_arrow_up,
                                        size: 14,
                                        color: AppTheme.secondaryInk,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              // In-Stock Qty
                              const SizedBox(
                                width: 120,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    'In-Stock Qty',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.secondaryInk,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const Divider(
                          height: 1,
                          color: AppTheme.workspaceBorder,
                        ),

                        // Table Content
                        if (filteredItems.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 40),
                            child: Center(
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.inventory_2_outlined,
                                    size: 40,
                                    color: Colors.grey.shade400,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    _itemSearchQuery.isNotEmpty
                                        ? 'No items matching "$_itemSearchQuery"'
                                        : 'No items currently in this store room',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppTheme.secondaryInk,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: filteredItems.length,
                            separatorBuilder: (c, i) => const Divider(
                              height: 1,
                              color: AppTheme.softSurface,
                            ),
                            itemBuilder: (ctx, index) {
                              final sri = filteredItems[index];
                              final item = inventory.items.firstWhere(
                                (i) => i.itemId == sri.itemId,
                                orElse: () => ItemModel(
                                  itemId: sri.itemId,
                                  tenantId: currentRoom.tenantId,
                                  itemName: sri.itemId,
                                  itemType: 'FINISHED GOOD',
                                  measurementUnit: 'UNIT',
                                  reorderThresholdQuantity: 0,
                                  totalAvailableStock: sri.quantity,
                                  isBelowReorderThreshold: false,
                                  reorderShortfallQuantity: 0,
                                  isActive: true,
                                ),
                              );

                              final isOrange = index % 2 == 0;

                              return InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (c) => StoreRoomItemDetailScreen(
                                        storeRoomId: currentRoom.storeRoomId,
                                        itemId: sri.itemId,
                                        divisionId:
                                            currentRoom
                                                .divisionForItem(sri)
                                                ?.divisionId ??
                                            sri.divisionId,
                                      ),
                                    ),
                                  ).then((_) => inventory.loadStoreRooms());
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  child: Row(
                                    children: [
                                      // Icon + Name
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 34,
                                              height: 34,
                                              decoration: BoxDecoration(
                                                color: isOrange
                                                    ? const Color(0xFFFEF3C7)
                                                    : AppTheme.workspaceBorder,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              alignment: Alignment.center,
                                              child: Icon(
                                                Icons.description_outlined,
                                                size: 18,
                                                color: isOrange
                                                    ? const Color(0xFFD97706)
                                                    : AppTheme.successGreen,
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
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: AppTheme.ink,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${currentRoom.displayDivisionName(sri)} • Packets Per Carton: ${item.reorderThresholdQuantity > 0 ? item.reorderThresholdQuantity.toInt() : 14}',
                                                    style: const TextStyle(
                                                      fontSize: 11.5,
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
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 12),

                                      CpmsStockQuantityInput(
                                        key: ValueKey((
                                          currentRoom.storeRoomId,
                                          sri.itemId,
                                          sri.divisionId,
                                          sri.division,
                                        )),
                                        quantity: sri.quantity,
                                        itemName: item.itemName,
                                        onChanged: canUpdate
                                            ? (quantity) => inventory
                                                  .updateStoreRoomItemQuantity(
                                                    storeRoomId:
                                                        currentRoom.storeRoomId,
                                                    itemId: sri.itemId,
                                                    division: sri.division,
                                                    divisionId: sri.divisionId,
                                                    quantity: quantity,
                                                  )
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),

                        // Table Footer
                        const Divider(
                          height: 1,
                          color: AppTheme.workspaceBorder,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              Text(
                                'Showing ${filteredItems.length} of ${roomItems.length} items in this store room  •  $totalUnits units total allocated',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.secondaryInk,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const Text(
                                'Page 1 of 1',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.muted,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // 3. BOTTOM ACTIONS
                  Wrap(
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      if (canDelete)
                        OutlinedButton.icon(
                          onPressed: () => _confirmDeleteRoom(currentRoom),
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 16,
                            color: Color(0xFFDC2626),
                          ),
                          label: const Text(
                            'Delete Store Room',
                            style: TextStyle(
                              color: Color(0xFFDC2626),
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFFECACA)),
                            backgroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      if (canManage)
                        FilledButton.icon(
                          onPressed: () =>
                              _showEditRoomBottomSheet(currentRoom),
                          icon: const Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: Colors.white,
                          ),
                          label: const Text(
                            'Edit Store Room Details',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.adminStorage,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                            shape: const StadiumBorder(),
                            elevation: 0,
                          ),
                        ),
                    ],
                  ),

                  const SizedBox(height: 32),

                  // 4. COPYRIGHT FOOTER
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
}

class _AddItemToRoomModal extends StatefulWidget {
  final StoreRoomModel room;
  final VoidCallback onItemAssigned;

  const _AddItemToRoomModal({required this.room, required this.onItemAssigned});

  @override
  State<_AddItemToRoomModal> createState() => _AddItemToRoomModalState();
}

class _AddItemToRoomModalState extends State<_AddItemToRoomModal> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _customDivCtrl = TextEditingController();
  final TextEditingController _initialQtyCtrl = TextEditingController(
    text: '0',
  );
  String _searchQuery = '';
  String _categoryFilter = 'ALL';
  ItemModel? _selectedItem;
  String? _selectedDivision;
  bool _isAssigning = false;

  @override
  void initState() {
    super.initState();
    if (widget.room.divisions.isNotEmpty) {
      _selectedDivision = widget.room.divisions.first;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _customDivCtrl.dispose();
    _initialQtyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inventory = context.watch<InventoryProvider>();
    final allItems = inventory.items;

    final filtered = allItems.where((item) {
      if (_categoryFilter == 'UNASSIGNED') {
        if (inventory.storeRooms.any(
          (r) => r.items.any((it) => it.itemId == item.itemId),
        )) {
          return false;
        }
      } else if (_categoryFilter != 'ALL' && item.itemType != _categoryFilter) {
        return false;
      }

      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchName = item.itemName.toLowerCase().contains(q);
        final matchSpec = item.specification.toLowerCase().contains(q);
        if (!matchName && !matchSpec) return false;
      }
      return true;
    }).toList();

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height),

      child: SafeArea(
        child: _selectedItem == null
            ? _buildCatalogSearchView(context, inventory, filtered, allItems)
            : _buildDivisionSelectionView(context, inventory),
      ),
    );
  }

  Widget _buildCatalogSearchView(
    BuildContext context,
    InventoryProvider inventory,
    List<ItemModel> filtered,
    List<ItemModel> allItems,
  ) {
    final unassignedCount = allItems
        .where(
          (i) => !inventory.storeRooms.any(
            (r) => r.items.any((it) => it.itemId == i.itemId),
          ),
        )
        .length;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Add Item to ${widget.room.roomName}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.black,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Text(
                          'Search catalog or ',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppTheme.secondaryInk,
                          ),
                        ),
                        GestureDetector(
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const CreateItemScreen(),
                              ),
                            );
                            if (mounted) setState(() {});
                          },
                          child: const Text(
                            'register new item',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.ink,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),

        const Divider(height: 1, color: AppTheme.softSurface),

        // Search Field
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: CpmsSearchBar(
            controller: _searchCtrl,
            hintText: 'Search items by name',
            filter: CpmsFilterMenu(
              label: 'Filter catalog items',
              options: {
                'ALL': 'All (${allItems.length})',
                'UNASSIGNED': 'Unassigned ($unassignedCount)',
                'RAW_MATERIAL': 'Raw Materials',
                'FINISHED_GOOD': 'Finished Goods',
                'PACKAGING': 'Packing Materials',
                for (final category in inventory.itemCategories)
                  if (!const {'ALL', 'UNASSIGNED'}.contains(category.code))
                    category.code: category.label,
              },
              value: _categoryFilter,
              onChanged: (value) => setState(() => _categoryFilter = value),
            ),
            accentColor: AppTheme.adminStorage,
            onChanged: (value) => setState(() => _searchQuery = value.trim()),
          ),
        ),

        const SizedBox(height: 8),

        // Items List
        Expanded(
          child: inventory.isLoadingItems
              ? const SkeletonRows()
              : filtered.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.search_off,
                        size: 48,
                        color: Colors.grey.shade300,
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'No matching items found',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Try adjusting your search query or filters',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const CreateItemScreen(),
                            ),
                          );
                          if (mounted) setState(() {});
                        },
                        icon: const Icon(
                          Icons.add,
                          size: 15,
                          color: Colors.black,
                        ),
                        label: const Text(
                          'Register New Item',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.ink,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: filtered.length,
                  itemBuilder: (context, idx) {
                    final item = filtered[idx];
                    final matchInThisRoom = widget.room.items.where(
                      (it) => it.itemId == item.itemId,
                    );
                    final isAlreadyInRoom = matchInThisRoom.isNotEmpty;
                    final isUnassigned = !inventory.storeRooms.any(
                      (r) => r.items.any((it) => it.itemId == item.itemId),
                    );
                    final resolvedImg = ApiConstants.resolveImageUrl(
                      item.imageUrl,
                    );

                    String otherRoomName = '';
                    if (!isAlreadyInRoom && !isUnassigned) {
                      final matchRoom = inventory.storeRooms.where(
                        (r) =>
                            r.storeRoomId != widget.room.storeRoomId &&
                            r.items.any((it) => it.itemId == item.itemId),
                      );
                      otherRoomName = matchRoom.isNotEmpty
                          ? matchRoom.first.roomName
                          : 'Other Room';
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: isAlreadyInRoom
                              ? AppTheme.strongBorder
                              : AppTheme.workspaceBorder,
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.black,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: resolvedImg != null
                                ? Image.network(
                                    resolvedImg,
                                    width: 44,
                                    frameBuilder: CpmsSkeleton.imageFrame(44),
                                    height: 44,
                                    fit: BoxFit.cover,
                                    errorBuilder:
                                        (context, error, stackTrace) =>
                                            const Icon(
                                              Icons.inventory_2_outlined,
                                              color: Colors.white,
                                              size: 20,
                                            ),
                                  )
                                : const Icon(
                                    Icons.inventory_2_outlined,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                          ),
                        ),
                        title: Text(
                          item.itemName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.softSurface,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  item.itemType.replaceAll('_', ' '),
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.secondaryInk,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.softSurface,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: AppTheme.workspaceBorder,
                                  ),
                                ),
                                child: Text(
                                  item.specification,
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.ink,
                                  ),
                                ),
                              ),
                              if (isAlreadyInRoom)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.softSurface,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'In this room (${widget.room.displayDivisionName(matchInThisRoom.first)})',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.secondaryInk,
                                    ),
                                  ),
                                )
                              else if (isUnassigned)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.workspaceBorder,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'Unassigned',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.successGreen,
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFEF3C7),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'In $otherRoomName',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFD97706),
                                    ),
                                  ),
                                ),
                              Text(
                                item.quantity > 1
                                    ? '${item.totalAvailableStock.toStringAsFixed(1)} ${item.measurementUnit} stock'
                                    : '${item.totalAvailableStock.toStringAsFixed(1)} ${item.measurementUnit}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.black,
                                ),
                              ),
                            ],
                          ),
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isAlreadyInRoom
                                ? AppTheme.softSurface
                                : AppTheme.ink,
                            foregroundColor: isAlreadyInRoom
                                ? AppTheme.secondaryInk
                                : Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 13,
                            ),
                            minimumSize: const Size(88, 42),
                            shape: const StadiumBorder(),
                          ),
                          onPressed: () {
                            setState(() {
                              _selectedItem = item;
                              if (matchInThisRoom.isNotEmpty) {
                                _selectedDivision =
                                    matchInThisRoom.first.division;
                                _initialQtyCtrl.text = matchInThisRoom
                                    .first
                                    .quantity
                                    .toString();
                              } else {
                                _selectedDivision =
                                    widget.room.divisions.isNotEmpty
                                    ? widget.room.divisions.first
                                    : '+ Custom Division';
                                _initialQtyCtrl.text = '0';
                              }
                            });
                          },
                          child: Text(
                            isAlreadyInRoom ? 'Change' : '+ Add',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDivisionSelectionView(
    BuildContext context,
    InventoryProvider inventory,
  ) {
    final item = _selectedItem!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Back
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                onPressed: () => setState(() => _selectedItem = null),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Select Division in Store Room',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Selected Item Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.softSurface,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: AppTheme.workspaceBorder),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.black,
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
                        item.itemName,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${item.specification.isNotEmpty ? '${item.specification} • ' : ''}Stock: ${item.totalAvailableStock.toStringAsFixed(1)} ${item.measurementUnit}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          Text(
            'ASSIGN TO DIVISION IN ${widget.room.roomName.toUpperCase()}',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.secondaryInk,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),

          Builder(
            builder: (context) {
              final List<String> availableDivisions = [];
              if (widget.room.divisions.isNotEmpty) {
                availableDivisions.addAll(widget.room.divisions);
              }
              if (!availableDivisions.contains('+ Custom Division')) {
                availableDivisions.add('+ Custom Division');
              }

              final currentSelectedDiv =
                  (_selectedDivision != null &&
                      availableDivisions.contains(_selectedDivision))
                  ? _selectedDivision!
                  : availableDivisions.first;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: currentSelectedDiv,
                    icon: const Icon(
                      Icons.keyboard_arrow_down,
                      color: AppTheme.secondaryInk,
                    ),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Colors.black,
                    ),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: AppTheme.softSurface,
                      prefixIcon: const Icon(
                        Icons.grid_view_outlined,
                        size: 20,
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
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    items: availableDivisions.map((div) {
                      final isCustom = div == '+ Custom Division';
                      return DropdownMenuItem<String>(
                        value: div,
                        child: Text(
                          div,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: isCustom
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: isCustom ? AppTheme.ink : AppTheme.ink,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _selectedDivision = val);
                      }
                    },
                  ),
                  if (currentSelectedDiv == '+ Custom Division') ...[
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _customDivCtrl,
                      autofocus: true,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                      decoration: InputDecoration(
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
                        prefixIcon: const Icon(
                          Icons.edit_note,
                          size: 20,
                          color: AppTheme.secondaryInk,
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),

          const SizedBox(height: 18),

          Text(
            'COUNT',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppTheme.secondaryInk,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.quantity > 1
                ? 'Each item = ${item.quantity.toStringAsFixed(item.quantity.truncateToDouble() == item.quantity ? 0 : 2)} ${item.measurementUnit}'
                : 'Enter item count stored in this room',
            style: const TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _initialQtyCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            decoration: InputDecoration(
              filled: true,
              fillColor: AppTheme.softSurface,
              prefixIcon: const Icon(
                Icons.inventory_2_outlined,
                size: 20,
                color: AppTheme.muted,
              ),
              suffixText: null,
              suffixStyle: null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.workspaceBorder),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: AppTheme.workspaceBorder),
              ),
            ),
          ),
          if (item.quantity > 1) ...[
            const SizedBox(height: 6),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _initialQtyCtrl,
              builder: (context, value, _) {
                final count = double.tryParse(value.text.trim()) ?? 0.0;
                final total = count * item.quantity;
                final totalStr = total.toStringAsFixed(
                  total.truncateToDouble() == total ? 0 : 2,
                );
                return Text(
                  '= $totalStr ${item.measurementUnit} total',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                );
              },
            ),
          ],

          const SizedBox(height: 20),

          // Confirm Button
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.adminStorage,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: const StadiumBorder(),
              ),
              onPressed: _isAssigning
                  ? null
                  : () async {
                      setState(() => _isAssigning = true);
                      final isCustom = _selectedDivision == '+ Custom Division';
                      final targetDiv = isCustom
                          ? _customDivCtrl.text.trim()
                          : (_selectedDivision ??
                                (widget.room.divisions.isNotEmpty
                                    ? widget.room.divisions.first
                                    : ''));
                      final qty =
                          double.tryParse(_initialQtyCtrl.text.trim()) ?? 0.0;
                      final targetDivId = widget.room.getDivisionId(targetDiv);

                      final messenger = ScaffoldMessenger.of(context);
                      final navigator = Navigator.of(context);

                      final ok = await inventory.addItemToStoreRoom(
                        storeRoomId: widget.room.storeRoomId,
                        itemId: item.itemId,
                        division: targetDiv,
                        divisionId: targetDivId,
                        quantity: qty,
                      );

                      if (!mounted) return;
                      setState(() => _isAssigning = false);
                      navigator.pop();

                      widget.onItemAssigned();

                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Saved "${item.itemName}" in ${widget.room.roomName} ($targetDiv, $qty ${item.measurementUnit})'
                                : (inventory.errorMessage ??
                                      'Failed to assign item'),
                          ),
                          backgroundColor: ok
                              ? AppTheme.ink
                              : Colors.red.shade700,
                        ),
                      );
                    },
              child: _isAssigning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      'Save to ${widget.room.roomName}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
