import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../providers/purchase_order_provider.dart';

class CartonSplitDialog extends StatefulWidget {
  const CartonSplitDialog({
    super.key,
    required this.cartons,
    required this.defaultPackets,
    required this.initial,
  });

  final int cartons;
  final int defaultPackets;
  final List<PurchaseOrderCartonGroup> initial;

  @override
  State<CartonSplitDialog> createState() => _CartonSplitDialogState();
}

class _CartonSplitDialogState extends State<CartonSplitDialog> {
  late final _groups = <int, PurchaseOrderCartonGroup>{
    for (final (index, group) in widget.initial.indexed) index: group,
  };
  late int _next = widget.initial.length;

  @override
  Widget build(BuildContext context) {
    final standard = widget.cartons - _groups.values.fold<int>(0, (sum, group) => sum + group.cartons);
    final valid = standard >= 0 && _groups.values.every((group) => group.cartons > 0 && group.packetsPerCarton > 0);
    final packets = standard * widget.defaultPackets + PurchaseOrderCartonGroup.totalPackets(_groups.values.toList());

    return AlertDialog(
      title: const Text('Split cartons'),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${widget.cartons} cartons total. Cartons without a split use ${widget.defaultPackets} packets each.'),
            for (final entry in _groups.entries)
              Padding(
                key: ValueKey(entry.key),
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: _input('Cartons', entry.value.cartons, (count) {
                        _groups[entry.key] = PurchaseOrderCartonGroup(count, _groups[entry.key]!.packetsPerCarton);
                      }),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _input('Packets each', entry.value.packetsPerCarton, (count) {
                        _groups[entry.key] = PurchaseOrderCartonGroup(_groups[entry.key]!.cartons, count);
                      }),
                    ),
                    IconButton(
                      tooltip: 'Remove carton group',
                      onPressed: () => setState(() => _groups.remove(entry.key)),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ),
            TextButton.icon(
              onPressed: standard <= 0 ? null : () => setState(() {
                _groups[_next++] = PurchaseOrderCartonGroup(1, widget.defaultPackets);
              }),
              icon: const Icon(Icons.add),
              label: const Text('Add carton group'),
            ),
            Text(
              standard < 0
                  ? 'Split cartons exceed the total by ${-standard}.'
                  : '$standard standard cartons · $packets packets total',
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: valid ? () => Navigator.pop(context, _groups.values.toList()) : null,
          child: const Text('Apply split'),
        ),
      ],
    );
  }

  Widget _input(String label, int value, ValueChanged<int> onChanged) => TextFormField(
    initialValue: '$value',
    decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
    keyboardType: TextInputType.number,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    onChanged: (text) => setState(() => onChanged(int.tryParse(text) ?? 0)),
  );
}
