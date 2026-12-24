import 'package:flutter/material.dart';

class CpmsStockQuantityInput extends StatefulWidget {
  const CpmsStockQuantityInput({
    super.key,
    required this.quantity,
    required this.itemName,
    required this.onChanged,
  });

  final double quantity;
  final String itemName;
  final Future<bool> Function(double)? onChanged;

  @override
  State<CpmsStockQuantityInput> createState() => _CpmsStockQuantityInputState();
}

class _CpmsStockQuantityInputState extends State<CpmsStockQuantityInput> {
  bool _saving = false;
  String _format(double value) =>
      value.toString().replaceFirst(RegExp(r'\.0$'), '');

  Future<void> _step(int amount) async {
    final next = (widget.quantity + amount)
        .clamp(0.0, double.infinity)
        .toDouble();
    final onChanged = widget.onChanged;
    if (_saving ||
        onChanged == null ||
        !next.isFinite ||
        next == widget.quantity) {
      return;
    }
    setState(() => _saving = true);
    try {
      final saved = await onChanged(next);
      if (!saved && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save stock quantity.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = widget.onChanged != null && !_saving;
    return Container(
      width: 124,
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Decrease stock',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 34, height: 44),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.remove, size: 18),
            onPressed: canEdit && widget.quantity > 0 ? () => _step(-1) : null,
          ),
          Expanded(
            child: Semantics(
              label: 'Stock quantity for ${widget.itemName}',
              child: Text(
                _format(widget.quantity),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Increase stock',
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 34, height: 44),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.add, size: 18),
            onPressed: canEdit ? () => _step(1) : null,
          ),
        ],
      ),
    );
  }
}
