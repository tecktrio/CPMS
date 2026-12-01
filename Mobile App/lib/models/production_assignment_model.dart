class ProductionAssignmentModel {
  final String assignmentId;
  final String tenantId;
  final String poId;
  final String poNumber;
  final String poItemId;
  final String itemId;
  final String itemName;
  final String supervisorUserId;
  final String supervisorName;
  final int assignedCartons;
  final int? assignedPackets;
  final int completedCartons;
  final int? completedPackets;
  final bool productionDone;
  final String status;
  final String assignedByUserId;
  final String notes;
  final DateTime? targetDate;
  final DateTime? completedAt;
  final DateTime? createdAt;

  ProductionAssignmentModel({
    required this.assignmentId,
    required this.tenantId,
    required this.poId,
    required this.poNumber,
    required this.poItemId,
    required this.itemId,
    required this.itemName,
    required this.supervisorUserId,
    required this.supervisorName,
    required this.assignedCartons,
    this.assignedPackets,
    required this.completedCartons,
    this.completedPackets,
    this.productionDone = false,
    required this.status,
    required this.assignedByUserId,
    this.notes = '',
    this.targetDate,
    this.completedAt,
    this.createdAt,
  });

  factory ProductionAssignmentModel.fromJson(Map<String, dynamic> json) {
    return ProductionAssignmentModel(
      assignmentId: json['assignment_id'] ?? '',
      tenantId: json['tenant_id'] ?? '',
      poId: json['po_id'] ?? '',
      poNumber: json['po_number'] ?? '',
      poItemId: json['po_item_id'] ?? '',
      itemId: json['item_id'] ?? '',
      itemName: json['item_name'] ?? '',
      supervisorUserId: json['supervisor_user_id'] ?? '',
      supervisorName: json['supervisor_name'] ?? '',
      assignedCartons: (json['assigned_cartons'] as num?)?.toInt() ?? 0,
      assignedPackets: (json['assigned_packets'] as num?)?.toInt(),
      completedCartons: (json['completed_cartons'] as num?)?.toInt() ?? 0,
      completedPackets: (json['completed_packets'] as num?)?.toInt(),
      productionDone: json['production_done'] == true,
      status: json['status'] ?? 'PENDING',
      assignedByUserId: json['assigned_by_user_id'] ?? '',
      notes: json['notes'] ?? '',
      targetDate: json['target_date'] != null
          ? DateTime.tryParse(json['target_date'].toString())
          : null,
      completedAt: json['completed_at'] != null
          ? DateTime.tryParse(json['completed_at'].toString())
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())
          : null,
    );
  }

  int effectiveCompletedPackets(int packetPerCarton) {
    final completed = completedPackets ?? (completedCartons * packetPerCarton);
    if (assignedPackets != null) {
      return completed.clamp(0, assignedPackets!);
    }
    return completed < 0 ? 0 : completed;
  }

  Map<String, dynamic> toJson() => {
        'assignment_id': assignmentId,
        'tenant_id': tenantId,
        'po_id': poId,
        'po_number': poNumber,
        'po_item_id': poItemId,
        'item_id': itemId,
        'item_name': itemName,
        'supervisor_user_id': supervisorUserId,
        'supervisor_name': supervisorName,
        'assigned_cartons': assignedCartons,
        'completed_cartons': completedCartons,
        'status': status,
        'assigned_by_user_id': assignedByUserId,
        'notes': notes,
        'target_date': targetDate?.toIso8601String(),
        'completed_at': completedAt?.toIso8601String(),
        'created_at': createdAt?.toIso8601String(),
      };
}

