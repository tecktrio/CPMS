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
            borderRadius: AppTheme.componentCorners,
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

/// Responsive, non-tabular carton specifications for order item cards.
class CartonBreakdownCards extends StatelessWidget {
  const CartonBreakdownCards({super.key, required this.groups});

  final List<PurchaseOrderCartonGroup> groups;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Carton specification', style: TextStyle(fontSize: 12, color: AppTheme.secondaryInk)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final group in groups)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.softSurface,
                  borderRadius: AppTheme.componentCorners,
                  border: Border.all(color: AppTheme.workspaceBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${group.cartons} ${group.cartons == 1 ? 'carton' : 'cartons'} × ${group.packetsPerCarton} packets',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.ink)),
                    const SizedBox(height: 4),
                    Text('${group.packets} packets total', style: const TextStyle(fontSize: 12, color: AppTheme.secondaryInk)),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class PurchaseOrderQuantitySummary extends StatelessWidget {
  const PurchaseOrderQuantitySummary({super.key, required this.cartons, required this.packets});
  final int cartons;
  final int packets;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: _metric('Total cartons', cartons, Icons.inventory_2_outlined)),
      const SizedBox(width: 10),
      Expanded(child: _metric('Total packets', packets, Icons.widgets_outlined)),
    ],
  );

  Widget _metric(String label, int value, IconData icon) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.softSurface,
      border: Border.all(color: AppTheme.workspaceBorder),
      borderRadius: AppTheme.componentCorners,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppTheme.brandGreen, size: 19),
        const SizedBox(height: 7),
        Text(label, style: const TextStyle(color: AppTheme.secondaryInk, fontSize: 12)),
        const SizedBox(height: 3),
        Text('$value', style: const TextStyle(color: AppTheme.ink, fontSize: 22, fontWeight: FontWeight.w600)),
      ],
    ),
  );
}
