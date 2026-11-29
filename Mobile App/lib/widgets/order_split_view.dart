import 'package:flutter/material.dart';

class OrderSplitView extends StatelessWidget {
  const OrderSplitView({
    super.key,
    required this.orders,
    required this.detail,
    this.emptyMessage = 'Select a purchase order to view its details.',
  });

  static const double minimumWidth = 1000;

  final Widget orders;
  final Widget? detail;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          SizedBox(
            width: (constraints.maxWidth * 0.27).clamp(280.0, 360.0).toDouble(),
            child: Material(
              color: Theme.of(context).colorScheme.surface,
              child: orders,
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: detail ?? Center(child: Text(emptyMessage)),
          ),
        ],
      ),
    );
  }
}
