import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../screens/dashboard/dashboard_screen.dart';
import 'user_profile_avatar.dart';

ButtonStyle _navButtonStyle({Color? backgroundColor}) => TextButton.styleFrom(
  foregroundColor: Colors.white,
  disabledForegroundColor: Colors.white54,
  backgroundColor: backgroundColor,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 38),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
);

/// The parent page already provides global navigation for this pane.
class CpmsDetailPane extends InheritedWidget {
  const CpmsDetailPane({super.key, required super.child});

  @override
  bool updateShouldNotify(CpmsDetailPane oldWidget) => false;
}

/// The web shell installs the navigation handler; page AppBars render these
/// actions at the right edge of their own header.
class CpmsWebNavActions extends StatelessWidget {
  const CpmsWebNavActions({
    super.key,
    this.enabled = true,
    this.selectedIndex,
    this.hasAlerts = false,
  });

  final bool enabled;
  final int? selectedIndex;
  final bool hasAlerts;

  static ValueChanged<int>? onNavigate;

  /// Top navigation bar is used on web, tablets, and large screens (width >= 600).
  /// Smaller native mobile screens keep the 3-icon bottom navigation bar.
  /// Top navigation bar is used on tablets, web, and large screens (width >= 600).
  /// Mobile viewports (< 600) keep the 3-icon bottom navigation bar.
  static bool usesTopNav(BuildContext context) =>
      kIsWeb || MediaQuery.sizeOf(context).width >= 600;
      MediaQuery.sizeOf(context).width >= 600;

  @override
  Widget build(BuildContext context) {
    if (!usesTopNav(context) ||
        !enabled ||
        context.dependOnInheritedWidgetOfExactType<CpmsDetailPane>() != null) {
      return const SizedBox.shrink();
    }

    const labels = {2: 'Home', 1: 'Notifications', 3: 'Settings'};
    final compact = MediaQuery.sizeOf(context).width < 800;
    Widget label(int index) {
      final text = Text(labels[index]!);
      return index == 1 && hasAlerts ? Badge(child: text) : text;
    }

    void navigateTo(int index) {
      if (onNavigate != null) {
        onNavigate!(index);
        return;
      }
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => DashboardScreen(initialNavIndex: index),
        ),
        (route) => false,
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (compact)
          PopupMenuButton<int>(
            tooltip: 'Navigation',
            onSelected: navigateTo,
            itemBuilder: (_) => [
              for (final index in labels.keys)
                PopupMenuItem(value: index, child: label(index)),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Badge(
                isLabelVisible: hasAlerts,
                child: const Text(
                  'Menu',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          )
        else
          for (final index in labels.keys)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: TextButton(
                style: _navButtonStyle(
                  backgroundColor: selectedIndex == index
                      ? AppTheme.slackPurple
                      : null,
                ),
                onPressed: () => navigateTo(index),
                child: label(index),
              ),
            ),
        const SizedBox(width: 4),
        const UserProfileAvatar(),
      ],
    );
  }
}

/// Use labels in web page headers and retain the original icons elsewhere.
class CpmsToolbarAction extends StatelessWidget {
  const CpmsToolbarAction({
    super.key,
    required this.label,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final String label;
  final Widget icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    if (!CpmsWebNavActions.usesTopNav(context) ||
        context.findAncestorWidgetOfExactType<AppBar>() == null) {
      return IconButton(icon: icon, tooltip: tooltip, onPressed: onPressed);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Tooltip(
        message: tooltip,
        child: TextButton(
          style: _navButtonStyle(),
          onPressed: onPressed,
          child: Text(label),
        ),
      ),
    );
  }
}
