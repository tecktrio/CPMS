import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/purchase_order_provider.dart';

class CartonSplitTable extends StatefulWidget {
  const CartonSplitTable({
    super.key,
    required this.defaultPackets,
    required this.splits,
    required this.onChanged,
  });

  final int defaultPackets;
  final List<PurchaseOrderCartonGroup> splits;
  final ValueChanged<List<PurchaseOrderCartonGroup>>? onChanged;

  @override
  State<CartonSplitTable> createState() => _CartonSplitTableState();
}

class _CartonSplitTableState extends State<CartonSplitTable> {
  late final _rowKeys = [for (final _ in widget.splits) UniqueKey()];

  void _update(int index, PurchaseOrderCartonGroup group) {
    widget.onChanged!([...widget.splits]..[index] = group);
  }

  @override
  Widget build(BuildContext context) {
    final editable = widget.onChanged != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.splits.isNotEmpty)
          Table(
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            border: TableBorder(
              horizontalInside: BorderSide(
                color: Theme.of(context).dividerColor,
              ),
            ),
            children: [
              const TableRow(children: [Text('PKT / CTN'), Text('Cartons')]),
              for (final (index, group) in widget.splits.indexed)
                TableRow(
                  key: _rowKeys[index],
                  children: [
                    _input(
                      'Packets per carton',
                      group.packetsPerCarton,
                      editable,
                      (count) => _update(
                        index,
                        PurchaseOrderCartonGroup(group.cartons, count),
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: _input(
                            'Cartons in group',
                            group.cartons,
                            editable,
                            (count) => _update(
                              index,
                              PurchaseOrderCartonGroup(
                                count,
                                group.packetsPerCarton,
                              ),
                            ),
                          ),
                        ),
                        if (editable)
                          IconButton(
                            tooltip: 'Remove carton group',
                            onPressed: () {
                              _rowKeys.removeAt(index);
                              widget.onChanged!(
                                [...widget.splits]..removeAt(index),
                              );
                            },
                            icon: const Icon(Icons.close),
                          ),
                      ],
                    ),
                  ],
                ),
            ],
          ),
        if (editable)
          TextButton.icon(
            onPressed: () {
              _rowKeys.add(UniqueKey());
              widget.onChanged!([
                ...widget.splits,
                PurchaseOrderCartonGroup(
                  1,
                  widget.defaultPackets > 0 ? widget.defaultPackets : 1,
                ),
              ]);
            },
            icon: const Icon(Icons.call_split),
            label: const Text('Add carton group'),
          ),
      ],
    );
  }

  Widget _input(
    String label,
    int value,
    bool editable,
    ValueChanged<int> changed,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 8, 4),
      child: TextFormField(
        key: ValueKey(label),
        initialValue: '$value',
        readOnly: !editable,
        decoration: const InputDecoration(
          border: OutlineInputBorder(
            borderRadius: BorderRadius.all(
              Radius.circular(AppTheme.inputRadius),
            ),
          ),
          isDense: true,
        ),
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: editable ? (text) => changed(int.tryParse(text) ?? 0) : null,
      ),
    );
  }
}
