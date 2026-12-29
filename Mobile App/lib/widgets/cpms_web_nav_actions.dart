import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import '../screens/dashboard/dashboard_screen.dart';

ButtonStyle _navButtonStyle({Color? backgroundColor, Color? foregroundColor}) =>
    TextButton.styleFrom(
      foregroundColor: foregroundColor ?? Colors.white,
      disabledForegroundColor: Colors.white54,
      backgroundColor: backgroundColor ?? Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      minimumSize: const Size(0, 38),
      shape: RoundedRectangleBorder(borderRadius: AppTheme.componentCorners),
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
    this.compactProfile = false,
  });

  final bool enabled;
  final int? selectedIndex;
  final bool hasAlerts;
  final bool compactProfile;

  static ValueChanged<int>? onNavigate;

  // Both desktop and phone use the top navigation shell.
  static bool usesTopNav(BuildContext context) => true;
  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 800;

  static const labels = {2: 'Home', 1: 'Notifications', 3: 'Account', 4: 'About'};
  static const icons = {
    2: Icons.home_outlined,
    1: Icons.notifications_none_outlined,
    3: Icons.account_circle_outlined,
    4: Icons.info_outline_rounded,
  };

  static void navigateTo(BuildContext context, int index) {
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

  @override
  Widget build(BuildContext context) {
    if (!usesTopNav(context) ||
        !enabled ||
        context.dependOnInheritedWidgetOfExactType<CpmsDetailPane>() != null) {
      return const SizedBox.shrink();
    }

    if (isCompact(context)) {
      if (compactProfile) return const SizedBox.shrink();
      if (context.dependOnInheritedWidgetOfExactType<CpmsNavScope>() != null) {
        return const SizedBox.shrink();
      }
      return CpmsMobileNavButton(
        selectedIndex: selectedIndex,
        hasAlerts: hasAlerts,
      );
    }
    Widget label(int index) {
      final text = Text(labels[index]!);
      return index == 1 && hasAlerts ? Badge(child: text) : text;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final index in labels.keys)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: TextButton(
              style: _navButtonStyle(
                backgroundColor: selectedIndex == index
                    ? AppTheme.brandGreenBg
                    : null,
                foregroundColor: selectedIndex == index
                    ? AppTheme.brandGreen
                    : AppTheme.secondaryInk,
              ),
              onPressed: () => navigateTo(context, index),
              child: label(index),
            ),
          ),
      ],
    );
  }
}

/// Descendant pages share the leading compact navigation bar of the shell.
class CpmsNavScope extends InheritedWidget {
  const CpmsNavScope({super.key, this.headerVisible = false, required super.child});
  final bool headerVisible;
  @override
  bool updateShouldNotify(CpmsNavScope oldWidget) =>
      headerVisible != oldWidget.headerVisible;
}

/// On mobile, the main navigation opens as a left-side drawer.
class CpmsMobileNavButton extends StatelessWidget {
  const CpmsMobileNavButton({
    super.key,
    this.selectedIndex,
    this.hasAlerts = false,
  });
  final int? selectedIndex;
  final bool hasAlerts;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Open navigation',
      icon: Badge(
        isLabelVisible: hasAlerts,
        child: const Icon(Icons.menu_rounded, color: Colors.white),
      ),
      onPressed: () async {
        final selected = await showGeneralDialog<int>(
          context: context,
          barrierDismissible: true,
          barrierLabel: 'Close navigation',
          barrierColor: Colors.black54,
          transitionDuration: const Duration(milliseconds: 220),
          pageBuilder: (dialogContext, _, _) => Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: (MediaQuery.sizeOf(dialogContext).width - 48)
                  .clamp(0.0, 320.0)
                  .toDouble(),
              height: double.infinity,
              child: Material(
                color: AppTheme.slackAubergine,
                child: SafeArea(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 12,
                    ),
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 12),
                              child: Text(
                                'Navigation',
                                style: TextStyle(
                                  color: AppTheme.ink,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close navigation',
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(dialogContext),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      for (final index in CpmsWebNavActions.labels.keys)
                        ListTile(
                          selected: selectedIndex == index,
                          selectedTileColor: AppTheme.brandGreenBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppTheme.componentCorners,
                          ),
                          leading: Icon(
                            CpmsWebNavActions.icons[index],
                            color: selectedIndex == index
                                ? AppTheme.brandGreen
                                : AppTheme.secondaryInk,
                          ),
                          title: Text(
                            CpmsWebNavActions.labels[index]!,
                            style: TextStyle(
                              color: selectedIndex == index
                                  ? AppTheme.brandGreen
                                  : AppTheme.ink,
                            ),
                          ),
                          trailing: index == 1 && hasAlerts
                              ? const Badge()
                              : null,
                          onTap: () => Navigator.pop(dialogContext, index),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          transitionBuilder: (_, animation, __, child) => SlideTransition(
            position:
                Tween<Offset>(
                  begin: const Offset(-1, 0),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
            child: child,
          ),
        );
        if (selected != null && context.mounted) {
          CpmsWebNavActions.navigateTo(context, selected);
        }
      },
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
    final destructive = label.toLowerCase().startsWith('delete');
    if (CpmsWebNavActions.isCompact(context) ||
        context.findAncestorWidgetOfExactType<AppBar>() == null) {
      return IconButton(
        style: destructive
            ? IconButton.styleFrom(
                backgroundColor: AppTheme.dangerButtonBackground,
                foregroundColor: Colors.white,
              )
            : null,
        icon: icon,
        tooltip: tooltip,
        onPressed: onPressed,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Tooltip(
        message: tooltip,
        child: TextButton(
          style: _navButtonStyle(
            backgroundColor: destructive
                ? AppTheme.dangerButtonBackground
                : AppTheme.primaryActionGreen,
            foregroundColor: Colors.white,
          ),
          onPressed: onPressed,
          child: Text(label),
        ),
      ),
    );
  }
}
