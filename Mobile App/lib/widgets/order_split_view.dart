import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'cpms_web_nav_actions.dart';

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
                color: AppTheme.slackAubergine,
                child: Theme(
                  data: Theme.of(context).copyWith(
                    dividerColor: AppTheme.sidebarDivider,
                    iconTheme: const IconThemeData(color: Color(0xFFCBD0D8)),
                    textTheme: Theme.of(context).textTheme.apply(
                      bodyColor: Colors.white,
                      displayColor: Colors.white,
                    ),
                    listTileTheme: const ListTileThemeData(
                      shape: Border(
                        bottom: BorderSide(color: AppTheme.sidebarDivider),
                      ),
                      iconColor: Color(0xFFCBD0D8),
                      textColor: Colors.white,
                      selectedColor: Colors.white,
                      selectedTileColor: AppTheme.slackPurple,
                      titleTextStyle: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                      subtitleTextStyle: TextStyle(color: Color(0xFFCBD0D8)),
                    ),
                    outlinedButtonTheme: OutlinedButtonThemeData(
                      style: OutlinedButton.styleFrom(
          backgroundColor: AppTheme.primaryActionGreen,
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFCBD0D8)),
                      ),
                    ),
                    textButtonTheme: TextButtonThemeData(
                      style: TextButton.styleFrom(
          backgroundColor: AppTheme.primaryActionGreen,
                        foregroundColor: Colors.white,
                      ),
                    ),
                    popupMenuTheme: Theme.of(context).popupMenuTheme.copyWith(
                      color: AppTheme.softSurface,
                      textStyle: const TextStyle(color: AppTheme.ink),
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white),
                    child: orders,
                  ),
                ),
              ),
            ),
          if (sidebarVisible) const VerticalDivider(width: 1),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: CpmsDetailPane(
                    child: detail ?? Center(child: Text(emptyMessage)),
                  ),
                ),
                if (onToggleSidebar != null && !sidebarVisible)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: IconButton(
                      style: IconButton.styleFrom(
                        foregroundColor: AppTheme.ink,
                      ),
                      tooltip: 'Show sidebar',
                      onPressed: onToggleSidebar,
                      icon: const Icon(Icons.menu),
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
