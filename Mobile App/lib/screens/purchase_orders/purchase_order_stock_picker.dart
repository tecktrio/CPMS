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
  });

  final List<PurchaseOrderRoomStock> rooms;
  final int packetsPerCarton;
  final int orderedPackets;
  final List<PurchaseOrderStockAllocation> initial;

  @override
  State<PurchaseOrderStockPicker> createState() => _PurchaseOrderStockPickerState();
}

class _PurchaseOrderStockPickerState extends State<PurchaseOrderStockPicker> {
  late bool _usingStock = widget.initial.isNotEmpty;
  late final _selected = {
    for (final entry in widget.initial) entry.storeRoomId: entry.packets,
  };

  int get _total => _selected.values.fold(0, (sum, packets) => sum + packets);

  late final _controllers = {
    for (final room in widget.rooms)
      room.id: TextEditingController(text: (_selected[room.id] ?? 0).toString()),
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

  void _setPackets(PurchaseOrderRoomStock room, int entered, {bool empty = false}) {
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
    final cartons = (remaining / widget.packetsPerCarton).ceil();

    return CpmsFormPage(
      title: const Text('Use available store room stock?'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final room in widget.rooms)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '${room.name} has ${room.packets} packets available. '
                'That covers ${room.packets ~/ widget.packetsPerCarton} full cartons.',
              ),
            ),
          if (_usingStock) ...[
            const Divider(),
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
                        semanticCounterText: 'Maximum ${_maximum(room)} packets',
                      ),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (value) => _setPackets(
                        room, int.tryParse(value) ?? 0, empty: value.isEmpty,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Use one more packet from ${room.name}',
                    onPressed: remaining <= 0 || (_selected[room.id] ?? 0) >= room.packets
                        ? null
                        : () => _setPackets(room, (_selected[room.id] ?? 0) + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            const SizedBox(height: 8),
            Text('Production remaining: $remaining packets across $cartons cartons'),
          ],
        ],
      ),
      actions: [
        if (_usingStock)
          TextButton(
            onPressed: () => Navigator.pop(context, const <PurchaseOrderStockAllocation>[]),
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
            onPressed: () => Navigator.pop(context, const <PurchaseOrderStockAllocation>[]),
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
