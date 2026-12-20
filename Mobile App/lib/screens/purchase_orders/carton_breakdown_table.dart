import 'package:cpms_mobile/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

import '../../providers/purchase_order_provider.dart';

class CartonBreakdownTable extends StatelessWidget {
  const CartonBreakdownTable({super.key, required this.groups});

  final List<PurchaseOrderCartonGroup> groups;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox.shrink();
    final dividerColor = Theme.of(context).dividerColor;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 220),
        child: Table(
          columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth()},
          border: TableBorder.all(
            color: dividerColor,
            borderRadius: BorderRadius.circular(4),
          ),
          children: [
            TableRow(
              decoration: const BoxDecoration(color: AppTheme.softSurface),
              children: [
                _cell('Packets / carton', header: true),
                _cell('Cartons', header: true),
              ],
            ),
            for (final group in groups)
              TableRow(
                children: [
                  _cell('${group.packetsPerCarton}'),
                  _cell('${group.cartons}'),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _cell(String text, {bool header = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11,
        fontWeight: header ? FontWeight.w700 : FontWeight.w500,
      ),
    ),
  );
}
