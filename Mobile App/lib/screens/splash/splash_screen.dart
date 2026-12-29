import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Centered brand and indeterminate progress during app/session initialization.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.workspaceCanvas,
      body: const SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image(
                image: AssetImage('assets/images/foodop/logo.png'),
                width: 214,
                height: 68,
                fit: BoxFit.contain,
                semanticLabel: 'Food Op',
              ),
              SizedBox(height: 20),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.brandGreen,
                  backgroundColor: AppTheme.workspaceBorder,
                  semanticsLabel: 'Loading Food Op',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
