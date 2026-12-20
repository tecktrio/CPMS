import 'dart:async';

import 'package:flutter/foundation.dart';

/// Independent first reads. A superseded request cannot end a newer shimmer.
mixin PendingReads on ChangeNotifier {
  final _pending = <String, Object>{};
  bool isPending(String field) => _pending.containsKey(field);

  Future<void> trackRead(String field, Future<void> Function() read) async {
    final ticket = Object();
    _pending[field] = ticket;
    // Some forms request options from initState.
    scheduleMicrotask(() {
      if (_pending[field] == ticket) notifyListeners();
    });
    try {
      await read();
    } finally {
      if (_pending[field] == ticket) {
        _pending.remove(field);
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _pending.clear();
    super.dispose();
  }
}
