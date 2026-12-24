import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:math' as math;

import '../../providers/purchase_order_provider.dart';
import '../../widgets/cpms_form_page.dart';

typedef PurchaseOrderRoomStock = ({String id, String name, int packets});

class PurchaseOrderStockPicker extends StatefulWidget {
  const PurchaseOrderStockPicker({
    super.key,
    required this.rooms,
    required this.packetsPerCarton,
    required this.orderedPackets,
    required this.initial,
    this.cartonGroups = const [],
  });

  final List<PurchaseOrderRoomStock> rooms;
  final int packetsPerCarton;
  final int orderedPackets;
  final List<PurchaseOrderCartonGroup> cartonGroups;
  final List<PurchaseOrderStockAllocation> initial;

  @override
  State<PurchaseOrderStockPicker> createState() =>
      _PurchaseOrderStockPickerState();
}

class _PurchaseOrderStockPickerState extends State<PurchaseOrderStockPicker> {
  late bool _usingStock = widget.initial.isNotEmpty;
  late final _selected = {
    for (final entry in widget.initial) entry.storeRoomId: entry.packets,
  };

  int get _total => _selected.values.fold(0, (sum, packets) => sum + packets);

  late final _controllers = {
    for (final room in widget.rooms)
      room.id: TextEditingController(
        text: (_selected[room.id] ?? 0).toString(),
      ),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  int _maximum(PurchaseOrderRoomStock room) => math.min(
    room.packets,
    math.max(0, widget.orderedPackets - _total + (_selected[room.id] ?? 0)),
  );

  void _setPackets(
    PurchaseOrderRoomStock room,
    int entered, {
    bool empty = false,
  }) {
    final packets = entered.clamp(0, _maximum(room));
    final controller = _controllers[room.id]!;
    if (!empty && controller.text != '$packets') {
      controller.value = TextEditingValue(
        text: '$packets',
        selection: TextSelection.collapsed(offset: '$packets'.length),
      );
    }
    setState(() => _selected[room.id] = packets);
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.orderedPackets - _total;
    var cartons = (remaining / widget.packetsPerCarton).ceil();
    if (widget.cartonGroups.isNotEmpty) {
      var stock = _total;
      cartons = 0;
      for (final group in widget.cartonGroups) {
        final covered = math.min(
          group.cartons,
          stock ~/ group.packetsPerCarton,
        );
        stock -= covered * group.packetsPerCarton;
        if (covered < group.cartons) stock = 0;
        cartons += group.cartons - covered;
      }
    }

    final available = widget.rooms.fold<int>(
      0,
      (total, room) => total + room.packets,
    );
    final roomCount = widget.rooms.length;
    final location = roomCount == 1 ? '1 store room' : '$roomCount store rooms';

    return CpmsFormPage(
      title: const Text('Available store room stock'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$available packets of this item are available in $location.'),
          const SizedBox(height: 12),
          Table(
            columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth()},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(
                color: Theme.of(context).dividerColor,
              ),
            ),
            children: [
              const TableRow(
                children: [
                  Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'Store room',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.all(8),
                    child: Text(
                      'Available packets',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              for (final room in widget.rooms)
                TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(room.name),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Text(
                        '${room.packets}',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (!_usingStock)
            const Text('Do you want to use this stock for this PO?'),
          if (_usingStock) ...[
            const Text('Enter the packets to use from each store room.'),
            for (final room in widget.rooms)
              Row(
                children: [
                  Expanded(child: Text(room.name)),
                  IconButton(
                    tooltip: 'Use one fewer packet from ${room.name}',
                    onPressed: (_selected[room.id] ?? 0) == 0
                        ? null
                        : () => _setPackets(room, _selected[room.id]! - 1),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  SizedBox(
                    width: 72,
                    child: TextField(
                      controller: _controllers[room.id],
                      decoration: InputDecoration(
                        labelText: 'Packets',
                        hintText: '0',
                        semanticCounterText:
                            'Maximum ${_maximum(room)} packets',
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (value) => _setPackets(
                        room,
                        int.tryParse(value) ?? 0,
                        empty: value.isEmpty,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Use one more packet from ${room.name}',
                    onPressed:
                        remaining <= 0 ||
                            (_selected[room.id] ?? 0) >= room.packets
                        ? null
                        : () =>
                              _setPackets(room, (_selected[room.id] ?? 0) + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Text(
              'Production remaining: $remaining packets across $cartons cartons',
            ),
          ],
        ],
      ),
      actions: [
        if (_usingStock)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const <PurchaseOrderStockAllocation>[]),
            child: const Text('Continue without stock'),
          ),
        if (_usingStock)
          FilledButton(
            onPressed: _total == 0 || remaining < 0
                ? null
                : () => Navigator.pop(context, [
                    for (final room in widget.rooms)
                      if ((_selected[room.id] ?? 0) > 0)
                        PurchaseOrderStockAllocation(
                          storeRoomId: room.id,
                          packets: _selected[room.id]!,
                        ),
                  ]),
            child: const Text('Use selected stock'),
          )
        else ...[
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const <PurchaseOrderStockAllocation>[]),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => setState(() => _usingStock = true),
            child: const Text('Yes'),
          ),
        ],
      ],
    );
  }
}
