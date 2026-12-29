import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class CpmsStockQuantityInput extends StatefulWidget {
  const CpmsStockQuantityInput({
    super.key,
    required this.quantity,
    required this.itemName,
    required this.onChanged,
    this.showQuantity = true,
  });
  final double quantity;
  final String itemName;
  final Future<bool> Function(double)? onChanged;
  final bool showQuantity;

  @override
  State<CpmsStockQuantityInput> createState() => _CpmsStockQuantityInputState();
}

class _CpmsStockQuantityInputState extends State<CpmsStockQuantityInput> {
  int? _pendingStep;
  String _format(double value) =>
      value.toString().replaceFirst(RegExp(r'\.0$'), '');

  Future<void> _step(int amount) async {
    final next = (widget.quantity + amount)
        .clamp(0.0, double.infinity)
        .toDouble();
    final onChanged = widget.onChanged;
    if (_pendingStep != null ||
        onChanged == null ||
        !next.isFinite ||
        next == widget.quantity)
      return;
    setState(() => _pendingStep = amount);
    try {
      final saved = await onChanged(next);
      if (!saved && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save stock quantity.')),
        );
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save stock quantity.')),
        );
    } finally {
      if (mounted) setState(() => _pendingStep = null);
    }
  }

  Widget _button(int step, bool enabled) {
    final pending = _pendingStep == step;
    return SizedBox(
      width: 36,
      height: 36,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: const BorderSide(color: AppTheme.strongBorder),
          shape: const CircleBorder(),
          foregroundColor: Colors.white,
          backgroundColor: AppTheme.primaryActionGreen,
        ),
        onPressed: enabled ? () => _step(step) : null,
        child: Tooltip(
          message: step == 1 ? 'Increase stock' : 'Decrease stock',
          child: pending
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.brandGreen,
                    semanticsLabel: 'Updating stock',
                  ),
                )
              : Icon(step == 1 ? Icons.add : Icons.remove, size: 18),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = widget.onChanged != null && _pendingStep == null;
    return SizedBox(
      width: widget.showQuantity ? 124 : 80,
      child: Row(
        children: [
          _button(-1, canEdit && widget.quantity > 0),
          if (widget.showQuantity)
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
            )
          else
            const SizedBox(width: 8),
          _button(1, canEdit),
        ],
      ),
    );
  }
}
