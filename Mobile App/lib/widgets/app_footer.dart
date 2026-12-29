import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'auth_browser_edges_stub.dart' if (dart.library.js_interop) 'auth_browser_edges_web.dart';

/// Suppresses the fixed app-shell credit on authentication screens.
class AppCreditPlacement {
  static const text = 'Developed by BigBurry Hypersystems';
  static final inlineVisible = ValueNotifier<bool>(false);
  static final _owners = <Object>{};

  static void setInlineVisible(Object owner, bool visible) {
    if (visible) {
      _owners.add(owner);
    } else {
      _owners.remove(owner);
    }
    inlineVisible.value = _owners.isNotEmpty;
    setAuthBrowserEdges(_owners.isNotEmpty);
  }
}

/// The single app-wide credit, separate from scrollable page content.
class PinnedAppFooter extends StatelessWidget {
  const PinnedAppFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppCreditPlacement.inlineVisible,
      builder: (context, inline, _) => inline ? const SizedBox.shrink() : const IgnorePointer(
      child: Material(
        color: AppTheme.workspaceCanvas,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              AppTheme.pageHorizontalPadding,
              5,
              AppTheme.pageHorizontalPadding,
              5,
            ),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                AppCreditPlacement.text,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11,
                  color: AppTheme.muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    ));
  }
}

/// Legacy in-flow footer slots are intentionally empty; the app shell owns the credit.
class AppFooter extends StatelessWidget {
  final double topPadding;
  final double bottomPadding;
  const AppFooter({super.key, this.topPadding = 24, this.bottomPadding = 24});
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
