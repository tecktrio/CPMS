import 'dart:async';

import 'package:flutter/material.dart';

/// Shared loading state for pages, panes, and forms.
class CpmsLoadingView extends StatelessWidget {
  const CpmsLoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(semanticsLabel: 'Loading'),
          const SizedBox(height: 12),
          Text('Hold on', style: Theme.of(context).textTheme.titleMedium),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(message!, textAlign: TextAlign.center),
          ],
        ],
      ),
    ),
  );
}

Future<T> runWithLoadingPage<T>(
  BuildContext context, {
  required String message,
  required Future<T> Function() operation,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = MaterialPageRoute<void>(
    builder: (_) => PopScope(
      canPop: false,
      child: Scaffold(body: CpmsLoadingView(message: message)),
    ),
  );

  unawaited(navigator.push(route));
  try {
    return await operation();
  } finally {
    if (navigator.mounted && route.isActive) navigator.removeRoute(route);
  }
}
