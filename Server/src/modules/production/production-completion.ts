import { CartonGroup, PurchaseOrderItem, cartonGroupPackets, productionCartonGroups, stockPacketsForItem } from '../../database/schemas/purchase-order.schema';
import { ProductionAssignment } from '../../database/schemas/production-assignment.schema';

type AssignmentProgress = Pick<ProductionAssignment,
  'status' | 'assigned_cartons' | 'completed_cartons' | 'assigned_packets' | 'completed_packets' | 'production_done'>;

export function isAssignmentProductionDone(assignment: AssignmentProgress): boolean {
  if (assignment.assigned_cartons === 0) {
    return assignment.assigned_packets > 0 &&
      assignment.completed_packets === assignment.assigned_packets && assignment.production_done === true;
  }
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
  if (item.carton_splits?.length) return cartonGroupPackets(productionCartonGroups(item));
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
  const legacy = assignment.assigned_carton_groups?.length
    ? cartonGroupPackets(takeCartons(assignment.assigned_carton_groups, assignment.completed_cartons || 0))
    : (assignment.completed_cartons || 0) * packetsPerCarton;
  return Math.min(target, assignment.completed_packets ?? legacy);
}


function takeCartons(groups: CartonGroup[], count: number): CartonGroup[] {
  const result: CartonGroup[] = [];
  for (const group of groups) {
    if (count <= 0) break;
    const cartons = Math.min(group.cartons, count);
    if (cartons > 0) result.push({ cartons, packets_per_carton: group.packets_per_carton });
    count -= cartons;
  }
  return result;
}

export function assignMixedCartons(item: PurchaseOrderItem, assignments: ProductionAssignment[], count: number): CartonGroup[] {
  const used = new Map<number, number>();
  for (const assignment of assignments) {
    for (const group of assignment.assigned_carton_groups ?? []) {
      used.set(group.packets_per_carton, (used.get(group.packets_per_carton) ?? 0) + group.cartons);
    }
  }
  const available = productionCartonGroups(item).map((group) => {
    const reserved = Math.min(group.cartons, used.get(group.packets_per_carton) ?? 0);
    used.set(group.packets_per_carton, (used.get(group.packets_per_carton) ?? 0) - reserved);
    return { cartons: group.cartons - reserved, packets_per_carton: group.packets_per_carton };
  });
  return takeCartons(available, count);
}

export function completedMixedCartons(groups: CartonGroup[], packets: number): number {
  let completed = 0;
  for (const group of groups) {
    const cartons = Math.min(group.cartons, Math.floor(packets / group.packets_per_carton));
    completed += cartons;
    packets -= cartons * group.packets_per_carton;
    if (cartons !== group.cartons) break;
  }
  return completed;
}

export function availablePackingPackets(item: PurchaseOrderItem, assignments: ProductionAssignment[]): number {
  const stock = stockPacketsForItem(item);
  const target = productionPacketTarget(item);
  const built = cartonGroupPackets(takeCartons(productionCartonGroups(item), item.completed_cartons ?? 0));
  const targets = assignmentPacketTargets(item, assignments);
  const recorded = assignments.reduce((sum, assignment) => sum +
    completedAssignmentPackets(assignment, targets.get(assignment.assignment_id) ?? 0, item.packet_per_carton), 0);
  return stock + Math.min(target, Math.max(built, recorded));
}
