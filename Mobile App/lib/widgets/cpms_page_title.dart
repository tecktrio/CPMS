import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'cpms_web_nav_actions.dart';

class CpmsPageTitle extends StatelessWidget {
  const CpmsPageTitle(this.title, {super.key, required this.icon, this.accent});

  final String title;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final useTopNav = CpmsWebNavActions.usesTopNav(context);
    final darkHeader = kIsWeb || CpmsWebNavActions.usesTopNav(context);
    final color = accent ?? Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!useTopNav) ...[
        if (!darkHeader) ...[
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTheme.softSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 10),
        ],
        Flexible(
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: MediaQuery.sizeOf(context).width < 480 ? 16 : 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: useTopNav ? Colors.white : AppTheme.ink,
              color: darkHeader ? Colors.white : AppTheme.ink,
            ),
          ),
        ),
      ],
    );
  }
}
