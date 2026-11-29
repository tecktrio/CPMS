import { PurchaseOrderItem, stockPacketsForItem } from '../../database/schemas/purchase-order.schema';
import { ProductionAssignment } from '../../database/schemas/production-assignment.schema';

type AssignmentProgress = Pick<ProductionAssignment,
  'status' | 'assigned_cartons' | 'completed_cartons' | 'production_done'>;

export function isAssignmentProductionDone(assignment: AssignmentProgress): boolean {
  return assignment.assigned_cartons > 0 &&
    assignment.completed_cartons >= assignment.assigned_cartons &&
    (assignment.production_done === true ||
      (assignment.production_done === undefined && assignment.status === 'COMPLETED'));
}

export function isItemProductionDone(assignments: AssignmentProgress[]): boolean {
  const active = assignments.filter((assignment) => assignment.status !== 'CANCELLED');
  return active.length > 0 && active.every(isAssignmentProductionDone);
}


export function productionPacketTarget(item: PurchaseOrderItem): number {
  return Math.max(0, item.cartons * item.packet_per_carton - stockPacketsForItem(item));
}

export function assignmentPacketTargets(
  item: PurchaseOrderItem,
  assignments: ProductionAssignment[],
): Map<string, number> {
  const active = assignments.filter((assignment) => assignment.status !== 'CANCELLED');
  const targets = new Map<string, number>();
  let remaining = productionPacketTarget(item);
  for (const assignment of active) {
    if (assignment.assigned_packets == null) continue;
    targets.set(assignment.assignment_id, assignment.assigned_packets);
    remaining -= assignment.assigned_packets;
  }
  const legacy = active
    .filter((assignment) => assignment.assigned_packets == null)
    .sort((a, b) => (a.created_at?.getTime() ?? 0) - (b.created_at?.getTime() ?? 0) ||
      a.assignment_id.localeCompare(b.assignment_id));
  for (const assignment of legacy) {
    const target = Math.max(0, Math.min(remaining, assignment.assigned_cartons * item.packet_per_carton));
    targets.set(assignment.assignment_id, target);
    remaining -= target;
  }
  return targets;
}

export function completedAssignmentPackets(
  assignment: ProductionAssignment, target: number, packetsPerCarton: number,
): number {
  return Math.min(target, assignment.completed_packets ?? (assignment.completed_cartons || 0) * packetsPerCarton);
}
