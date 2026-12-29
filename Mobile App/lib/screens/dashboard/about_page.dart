import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Shared About destination shown by the desktop navigation and mobile drawer.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppTheme.pageHorizontalPadding,
        24,
        AppTheme.pageHorizontalPadding,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Text('About', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.softSurface,
            borderRadius: AppTheme.componentCorners,
            border: Border.all(color: AppTheme.workspaceBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Food Op', style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                'Production management, inventory and quality control in one workspace.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.secondaryInk,
                ),
              ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                'Developed by BigBurry Hypersystems',
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
