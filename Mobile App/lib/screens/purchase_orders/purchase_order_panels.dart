import 'package:flutter/material.dart';

Widget purchaseOrderPanel({
  required Widget child,
  required EdgeInsets padding,
}) => Container(
  padding: padding,
  decoration: BoxDecoration(
    color: Colors.white,
    border: Border.all(color: const Color(0xffdbe4ef)),
    borderRadius: BorderRadius.circular(12),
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
              ? const Color(0xff087558)
              : stage.percent > 0
              ? const Color(0xff963f11)
              : const Color(0xff8295af);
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
        const Icon(Icons.chevron_right, size: 15, color: Color(0xffcbd7e5)),
    ],
  ],
);

Widget purchaseOrderItemMetric(String label, int value) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      label,
      style: const TextStyle(
        color: Color(0xff657990),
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
        color: Color(0xff0f172a),
      ),
    ),
  ],
);
