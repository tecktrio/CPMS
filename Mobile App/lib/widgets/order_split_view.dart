import 'package:flutter/material.dart';

class OrderSplitView extends StatelessWidget {
  const OrderSplitView({
    super.key,
    required this.orders,
    required this.detail,
    this.emptyMessage = 'Select a purchase order to view its details.',
    this.sidebarVisible = true,
    this.onToggleSidebar,
  });

  static const double minimumWidth = 1000;

  final Widget orders;
  final Widget? detail;
  final String emptyMessage;
  final bool sidebarVisible;
  final VoidCallback? onToggleSidebar;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          if (sidebarVisible)
            SizedBox(
              width: (constraints.maxWidth * 0.27)
                  .clamp(280.0, 360.0)
                  .toDouble(),
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: orders,
              ),
            ),
          if (sidebarVisible) const VerticalDivider(width: 1),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: detail ?? Center(child: Text(emptyMessage)),
                ),
                if (onToggleSidebar != null)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: IconButton(
                      tooltip: sidebarVisible ? 'Hide sidebar' : 'Show sidebar',
                      onPressed: onToggleSidebar,
                      icon: Icon(sidebarVisible ? Icons.menu_open : Icons.menu),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
