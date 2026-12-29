import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

class SignOutCard extends StatelessWidget {
  const SignOutCard({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton.icon(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppTheme.dangerButtonBackground,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: AppTheme.componentShape,
      ),
      icon: const Icon(Icons.logout_rounded, size: 16),
      label: const Text('Sign out', style: TextStyle(fontSize: 13)),
    );
    const description = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Sign out of Food Op',
          style: TextStyle(
            color: AppTheme.ink,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
        SizedBox(height: 5),
        Text(
          'You will be signed out on this device. Sign in again to continue.',
          style: TextStyle(
            color: AppTheme.secondaryInk,
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.workspaceCanvas,
        border: Border.all(color: AppTheme.workspaceBorder),
        borderRadius: AppTheme.componentCorners,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                description,
                const SizedBox(height: 10),
                Align(alignment: Alignment.centerRight, child: button),
              ],
            );
          }
          return Row(
            children: [
              const Expanded(child: description),
              const SizedBox(width: 16),
              button,
            ],
          );
        },
      ),
    );
  }
}
