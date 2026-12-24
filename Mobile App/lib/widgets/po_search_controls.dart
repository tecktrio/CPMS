import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';

enum PoSort {
  newest('Newest first'),
  oldest('Oldest first'),
  number('PO number A–Z');

  const PoSort(this.label);

  final String label;

  int compare(
    DateTime? firstDate,
    String firstNumber,
    DateTime? secondDate,
    String secondNumber,
  ) {
    final byNumber = firstNumber.toLowerCase().compareTo(
      secondNumber.toLowerCase(),
    );
    if (this == number) return byNumber;
    if (firstDate == null) return secondDate == null ? byNumber : 1;
    if (secondDate == null) return -1;
    final byDate = firstDate.compareTo(secondDate);
    return byDate == 0
        ? byNumber
        : this == newest
        ? -byDate
        : byDate;
  }
}

class PoSearchControls extends StatelessWidget {
  const PoSearchControls({
    super.key,
    required this.search,
    required this.stage,
    required this.sort,
    required this.onStageChanged,
    required this.onSortChanged,
    this.showDraft = true,
  });

  final Widget search;
  final String stage;
  final PoSort sort;
  final ValueChanged<String> onStageChanged;
  final ValueChanged<PoSort> onSortChanged;
  final bool showDraft;

  static const stages = {
    'ALL': 'All stages',
    'DRAFT': 'Draft',
    'CONFIRMED': 'Confirmed',
    'IN_PRODUCTION': 'In production',
    'SHIPPED': 'Shipped',
    'DELIVERED': 'Delivered',
    'CANCELLED': 'Cancelled',
  };

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: search),
        PopupMenuButton<String>(
          tooltip: 'Filter by stage · ${stages[stage]}',
          initialValue: stage,
          onSelected: onStageChanged,
          icon: Badge(
            isLabelVisible: stage != 'ALL',
            child: const Icon(Icons.filter_list),
          ),
          itemBuilder: (_) => [
            for (final entry in stages.entries)
              if (showDraft || entry.key != 'DRAFT')
                CheckedPopupMenuItem(
                  value: entry.key,
                  checked: entry.key == stage,
                  child: Text(
                    entry.value,
                    style: const TextStyle(color: AppTheme.ink),
                  ),
                ),
          ],
        ),
        PopupMenuButton<PoSort>(
          tooltip: 'Sort orders · ${sort.label}',
          initialValue: sort,
          onSelected: onSortChanged,
          icon: Badge(
            isLabelVisible: sort != PoSort.newest,
            child: const Icon(Icons.sort),
          ),
          itemBuilder: (_) => [
            for (final option in PoSort.values)
              CheckedPopupMenuItem(
                value: option,
                checked: option == sort,
                child: Text(
                  option.label,
                  style: const TextStyle(color: AppTheme.ink),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
