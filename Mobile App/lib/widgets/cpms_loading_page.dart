import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shared loading state for pages, panes, and forms.
class CpmsLoadingView extends StatelessWidget {
  const CpmsLoadingView({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              'Hold on',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    ),
  );
}

class CpmsLoadingOverlay extends StatelessWidget {
  const CpmsLoadingOverlay({
    super.key,
    required this.loading,
    required this.child,
  });

  final ValueListenable<bool> loading;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: loading,
    child: child,
    builder: (context, isLoading, child) => Stack(
      fit: StackFit.expand,
      children: [
        ExcludeFocus(
          excluding: isLoading,
          child: ExcludeSemantics(excluding: isLoading, child: child),
        ),
        if (isLoading)
          AbsorbPointer(
            child: ColoredBox(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: const SafeArea(child: CpmsLoadingView()),
            ),
          ),
      ],
    ),
  );
}

Future<T> runWithLoadingPage<T>(
  BuildContext context, {
  required Future<T> Function() operation,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = MaterialPageRoute<void>(
    builder: (_) => const PopScope(
      canPop: false,
      child: Scaffold(body: SafeArea(child: CpmsLoadingView())),
    ),
  );

  unawaited(navigator.push(route));
  try {
    return await operation();
  } finally {
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}
