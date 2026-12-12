import 'package:flutter/material.dart';

class CpmsFilterMenu<T> extends StatelessWidget {
  const CpmsFilterMenu({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: '$label · ${options[value] ?? options.values.first}',
    initialValue: value,
    icon: Badge(
      isLabelVisible: value != options.keys.first,
      child: const Icon(Icons.filter_list),
    ),
    onSelected: onChanged,
    itemBuilder: (_) => [
      for (final option in options.entries)
        CheckedPopupMenuItem<T>(
          value: option.key,
          checked: value == option.key,
          child: Text(option.value),
        ),
    ],
  );
}
