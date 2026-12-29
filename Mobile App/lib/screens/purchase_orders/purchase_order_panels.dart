import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../models/production_assignment_model.dart';
import '../../providers/purchase_order_provider.dart';

Widget purchaseOrderPanel({
  required Widget child,
  required EdgeInsets padding,
}) => Container(
  padding: padding,
  decoration: BoxDecoration(
    color: Color(0xFF20242B),
    border: Border.all(color: const Color(0xFF343A44)),
    borderRadius: AppTheme.componentCorners,
  ),
  child: child,
);

class PurchaseOrderStage {
  const PurchaseOrderStage(this.label, this.value, this.total);

  final String label;
  final int value;
  final int total;

  bool get done => total > 0 && value >= total;
  int get percent => total > 0 ? (value * 100 ~/ total).clamp(0, 100) : 0;
}

List<PurchaseOrderStage> buildPurchaseOrderItemStages(
  PurchaseOrderItemModel item,
  List<ProductionAssignmentModel> assignments,
) {
  final target = item.isSuppliedFromStock
      ? item.totalPackets
      : item.productionPackets;
  final completed = item.completedProductionPackets(assignments);
  return [
    PurchaseOrderStage(
      item.isSuppliedFromStock ? 'FROM STOCK' : 'PRODUCTION',
      completed,
      target,
    ),
    PurchaseOrderStage('QC', item.isQcDone ? 1 : 0, 1),
    PurchaseOrderStage('PACKING', item.packedPackets, item.totalPackets),
    PurchaseOrderStage('EXPORT', item.shippedCartons, item.cartons),
  ];
}

List<PurchaseOrderStage> buildPurchaseOrderSummaryStages(
  PurchaseOrderModel po,
  List<ProductionAssignmentModel> assignments,
) {
  final allFromStock =
      po.items.isNotEmpty && po.items.every((i) => i.isSuppliedFromStock);
  final prodTarget = po.items.fold<int>(
    0,
    (sum, item) =>
        sum +
        (item.isSuppliedFromStock ? item.totalPackets : item.productionPackets),
  );
  final prodCompleted = po.items.fold<int>(
    0,
    (sum, item) => sum + item.completedProductionPackets(assignments),
  );
  final qcDone = po.items.where((item) => item.isQcDone).length;
  final packedPackets = po.items.fold<int>(
    0,
    (sum, item) => sum + item.packedPackets,
  );
  final totalPackets = po.items.fold<int>(
    0,
    (sum, item) => sum + item.totalPackets,
  );
  final shippedCartons = po.items.fold<int>(
    0,
    (sum, item) => sum + item.shippedCartons,
  );
  final totalCartons = po.items.fold<int>(0, (sum, item) => sum + item.cartons);
  return [
    PurchaseOrderStage(
      allFromStock ? 'FROM STOCK' : 'PRODUCTION',
      prodCompleted,
      prodTarget,
    ),
    PurchaseOrderStage('QC', qcDone, po.items.length),
    PurchaseOrderStage('PACKING', packedPackets, totalPackets),
    PurchaseOrderStage('EXPORT', shippedCartons, totalCartons),
  ];
}

Widget purchaseOrderPipeline(
  List<PurchaseOrderStage> stages, {
  bool compact = false,
}) => Wrap(
  alignment: WrapAlignment.spaceBetween,
  crossAxisAlignment: WrapCrossAlignment.center,
  spacing: compact ? 4 : 8,
  runSpacing: 8,
  children: [
    for (final (index, stage) in stages.indexed) ...[
      Builder(
        builder: (context) {
          final color = stage.done
              ? AppTheme.ink
              : stage.percent > 0
              ? const Color(0xff963f11)
              : AppTheme.muted;
          return Semantics(
            label:
                '${stage.label}: ${stage.done
                    ? 'completed'
                    : stage.percent > 0
                    ? '${stage.percent} percent'
                    : 'pending'}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stage.done || stage.percent == 0)
                  Icon(
                    stage.done ? Icons.check : Icons.close,
                    color: color,
                    size: compact ? 15 : 20,
                  )
                else
                  Text(
                    '${stage.percent}%',
                    style: TextStyle(
                      fontSize: compact ? 16 : 22,
                      color: color,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                const SizedBox(height: 3),
                Text(
                  stage.label,
                  style: TextStyle(
                    color: color,
                    fontSize: compact ? 9 : 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .55,
                  ),
                ),
              ],
            ),
          );
        },
      ),
      if (index + 1 < stages.length)
        const Icon(Icons.chevron_right, size: 15, color: AppTheme.strongBorder),
    ],
  ],
);

Widget purchaseOrderItemMetric(String label, int value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      label,
      style: const TextStyle(
        color: AppTheme.secondaryInk,
        fontSize: 10,
        letterSpacing: .5,
      ),
    ),
    const SizedBox(height: 4),
    Text(
      '$value',
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w800,
        color: AppTheme.ink,
      ),
    ),
  ],
);
