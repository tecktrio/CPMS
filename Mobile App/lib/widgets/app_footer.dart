import 'package:flutter/material.dart';
import 'auth_browser_edges_stub.dart' if (dart.library.js_interop) 'auth_browser_edges_web.dart';

/// Tracks authentication artwork for the mobile web document.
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

/// Kept as an empty compatibility widget; developer credit belongs in About.
class PinnedAppFooter extends StatelessWidget {
  const PinnedAppFooter({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Legacy in-flow footer slots are intentionally empty; developer credit belongs in About.
class AppFooter extends StatelessWidget {
  final double topPadding;
  final double bottomPadding;
  const AppFooter({super.key, this.topPadding = 24, this.bottomPadding = 24});
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
