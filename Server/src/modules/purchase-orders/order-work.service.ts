import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import {
  PurchaseOrder, PurchaseOrderActivity, PurchaseOrderDocument, PurchaseOrderItem,
  PurchaseOrderStatus, isItemPackingDone, releasedOrderStatuses, productionCartonsForItem, stockPacketsForItem, movedToDraftAction, orderedCartonGroups, packedPacketCounts,
} from '../../database/schemas/purchase-order.schema';
import { ProductionAssignment, ProductionAssignmentDocument } from '../../database/schemas/production-assignment.schema';
import { QcReport, QcReportDocument } from '../../database/schemas/qc-report.schema';
import { User, UserDocument } from '../../database/schemas/user.schema';
import { AssignmentStaffService } from '../production/assignment-staff.service';
import { PurchaseOrdersService } from './purchase-orders.service';

import {
  assignmentPacketTargets,
  availablePackingPackets,
  completedAssignmentPackets,
  isAssignmentProductionDone,
  productionPacketTarget,
} from '../production/production-completion';

export const orderWorkRoles = ['PRODUCTION_MANAGER', 'SUPERVISOR', 'QC', 'PACKER', 'EXPORT', 'ACCOUNTS'] as const;
export type OrderWorkRole = (typeof orderWorkRoles)[number];

const activeStatuses = [PurchaseOrderStatus.CONFIRMED, PurchaseOrderStatus.IN_PRODUCTION];

export enum ItemAssignmentStage {
  Packing = 'packing',
  Export = 'export',
}

@Injectable()
export class OrderWorkService {
  constructor(
    @InjectModel(PurchaseOrder.name) private readonly orders: Model<PurchaseOrderDocument>,
    @InjectModel(ProductionAssignment.name) private readonly assignments: Model<ProductionAssignmentDocument>,
    @InjectModel(QcReport.name) private readonly reports: Model<QcReportDocument>,
    @InjectModel(User.name) private readonly users: Model<UserDocument>,
    private readonly staff: AssignmentStaffService,
    private readonly purchases: PurchaseOrdersService,
  ) {}

  async list(tenantId: string, userId: string, role: OrderWorkRole) {
    const needsAssignments = role === 'SUPERVISOR' || role === 'PRODUCTION_MANAGER';
    const assignments = needsAssignments ? await this.assignments.find({
      tenant_id: tenantId,
      ...(role === 'SUPERVISOR'
        ? { status: { $ne: 'CANCELLED' }, supervisor_user_id: userId }
        : { $or: [
          { status: { $ne: 'CANCELLED' } },
          { 'progress_history.0': { $exists: true } },
        ] }),
    }).sort({ target_date: 1, created_at: 1 }).lean() : [];
    const byOrder = new Map<string, typeof assignments>();
    for (const assignment of assignments) {
      const group = byOrder.get(assignment.po_id) ?? [];
      group.push(assignment);
      byOrder.set(assignment.po_id, group);
    }
    const orders = await this.orders.find({
      tenant_id: tenantId,
      ...(role === 'ACCOUNTS'
        ? { $or: [
            { status: { $ne: PurchaseOrderStatus.DRAFT } },
            { 'activity.action': { $ne: movedToDraftAction } },
          ] }
        : { status: { $in: role === 'PACKER' ? activeStatuses : releasedOrderStatuses } }),
      ...(role === 'SUPERVISOR' && { po_id: { $in: [...byOrder.keys()] } }),
      ...(role === 'QC' && { 'items.qa_user_id': userId }),
      ...(role === 'PACKER' && { 'items.packing_assignment.user_id': userId }),
    }).sort({ po_date: -1 }).lean();

    const splitPackingOrders = role === 'PACKER' ? orders.filter((order) =>
      order.items.some((item) => item.packing_assignment?.user_id === userId && item.carton_splits?.length),
    ) : [];
    const packingAssignments = splitPackingOrders.length ? await this.assignments.find({
      tenant_id: tenantId, po_id: { $in: splitPackingOrders.map((order) => order.po_id) },
      status: { $ne: 'CANCELLED' },
    }).lean() : [];

    const partialOrderIds = role === 'SUPERVISOR'
      ? orders.filter((order) => order.items.some((item) =>
          item.packet_per_carton > 0 &&
          productionPacketTarget(item) % item.packet_per_carton !== 0 &&
          byOrder.get(order.po_id)?.some((assignment) =>
            assignment.item_id === item.item_id && assignment.assigned_packets == null),
        )).map((order) => order.po_id)
      : [];
    const partialAssignments = partialOrderIds.length
      ? await this.assignments.find({
          tenant_id: tenantId, po_id: { $in: partialOrderIds }, status: { $ne: 'CANCELLED' },
        }).lean()
      : [];

    const qualityUserIds = role === 'PRODUCTION_MANAGER'
      ? orders.flatMap((order) => order.items.map((item) => item.qa_user_id)).filter(Boolean)
      : [];
    const qualityUsers = qualityUserIds.length ? await this.users.find({
      user_id: { $in: qualityUserIds },
    }).select('user_id full_name email_address').lean() : [];
    const qualityNames = new Map(qualityUsers.map((user) => [user.user_id, user.full_name || user.email_address]));

    return orders.map((order) => {
      const orderAssignments = byOrder.get(order.po_id) ?? [];
      const basic = {
        po_id: order.po_id,
        po_number: order.po_number,
        po_date: order.po_date,
        expected_shipping_date: order.expected_shipping_date,
        customer_name: order.customer_name,
        status: order.status,
        editable: activeStatuses.includes(order.status),
      };
      if (role === 'EXPORT') {
        const packed = order.items.reduce((sum, item) => sum + (item.packed_cartons || 0), 0);
        return {
          ...basic, total_cartons: order.total_cartons, packed_cartons: packed,
          carton_breakdown: order.items.filter((item) => item.carton_splits?.length)
            .map((item) => ({ item_name: item.item_name, carton_groups: orderedCartonGroups(item) })),
          assigned_items: order.items
            .filter((item) => item.export_assignment?.user_id === userId)
            .map((item) => ({
              item_id: item.item_id, item_name: item.item_name, cartons: item.cartons,
              packed_cartons: item.packed_cartons, shipped_cartons: item.shipped_cartons,
              packing_done: isItemPackingDone(item),
              target_date: item.export_assignment?.target_date,
            })),
        };
      }
      if (role === 'ACCOUNTS') return basic;

      const lines = order.items
        .filter((item) => role !== 'QC' || item.qa_user_id === userId)
        .filter((item) => role !== 'PACKER' || item.packing_assignment?.user_id === userId)
        .filter((item) => role !== 'SUPERVISOR' ||
          orderAssignments.some((assignment) => assignment.item_id === item.item_id))
        .map((item) => {
          const stockPackets = stockPacketsForItem(item);
          const line = {
            item_id: item.item_id,
            item_name: item.item_name,
            ...(item.carton_splits?.length && { carton_groups: orderedCartonGroups(item) }),
            ...((role === 'PRODUCTION_MANAGER' || role === 'QC') && {
              total_packets: item.total_packets ?? item.cartons * item.packet_per_carton,
            }),
            ...(stockPackets > 0 && {
              production_cartons: productionCartonsForItem(item),
              production_packets: productionPacketTarget(item),
              stock_packets: stockPackets,
            }),
          };
          if (role === 'QC') return {
            ...line, cartons: item.cartons, completed_cartons: item.completed_cartons ?? 0, target_date: item.qa_target_date,
            checked_at: item.qa_checked_at, note: item.qa_note,
          };
          if (role === 'PACKER') return {
            ...line, cartons: item.cartons, packed_cartons: item.packed_cartons, shipped_cartons: item.shipped_cartons,
            completed_cartons: item.completed_cartons ?? 0,
            ...(item.carton_splits?.length && {
              packing_available_packets: availablePackingPackets(item, packingAssignments.filter((assignment) =>
                assignment.po_id === order.po_id && assignment.item_id === item.item_id)),
              packed_packets_by_carton: packedPacketCounts(item),
            }),
            assigned_to_me: true, target_date: item.packing_assignment?.target_date,
            checked_at: item.qa_checked_at, packing_done: isItemPackingDone(item),
          };
          const itemAssignments = orderAssignments.filter((assignment) => assignment.item_id === item.item_id);
          const packetTargets = role === 'SUPERVISOR' || role === 'PRODUCTION_MANAGER'
            ? assignmentPacketTargets(item, partialOrderIds.includes(order.po_id)
                ? partialAssignments.filter((assignment) => assignment.po_id === order.po_id && assignment.item_id === item.item_id)
                : itemAssignments)
            : new Map<string, number>();
          const lineAssignments = itemAssignments.map((assignment) => {
            const packetTarget = packetTargets.get(assignment.assignment_id);
            return {
              ...((role === 'SUPERVISOR' || role === 'PRODUCTION_MANAGER') && packetTarget != null && {
                assigned_packets: packetTarget,
                assigned_carton_groups: assignment.assigned_carton_groups,
                remaining_packets: packetTarget - completedAssignmentPackets(assignment, packetTarget, item.packet_per_carton),
              }),
              ...(role === 'SUPERVISOR' && {
                surplus_packets: assignment.surplus_packets ?? 0,
                surplus_store_room_id: assignment.surplus_store_room_id,
              }),
              assignment_id: assignment.assignment_id,
              assignee: assignment.supervisor_name,
              ...(role === 'PRODUCTION_MANAGER' && {
                assignee_id: assignment.supervisor_user_id,
                progress_history: assignment.progress_history ?? [],
              }),
              assigned_cartons: assignment.assigned_cartons,
              completed_cartons: assignment.completed_cartons,
              production_done: isAssignmentProductionDone(assignment),
              assigned_at: assignment.created_at,
              target_date: assignment.target_date,
              status: assignment.status,
              notes: assignment.notes,
            };
          });
          if (role === 'SUPERVISOR') return { ...line, assignments: lineAssignments };
          return {
            ...line, cartons: item.cartons, qa_user_id: item.qa_user_id,
            completed_cartons: item.completed_cartons,
            packed_cartons: item.packed_cartons,
            packed_packets: item.carton_splits?.length
              ? packedPacketCounts(item).reduce((sum, count) => sum + count, 0)
              : (item.packed_cartons ?? 0) * (item.packet_per_carton ?? 0),
            shipped_cartons: item.shipped_cartons,
            packing_assignment: item.packing_assignment,
            export_assignment: item.export_assignment,
            qa_assignee: qualityNames.get(item.qa_user_id || ''),
            target_date: item.qa_target_date, checked_at: item.qa_checked_at,
            qa_completion_history: item.qa_completion_history?.length
              ? item.qa_completion_history
              : item.qa_checked_at ? [{
                at: item.qa_checked_at, user_id: item.qa_user_id, note: item.qa_note ?? '',
              }] : [],
            assignments: lineAssignments,
          };
        });
      return {
        ...basic,
        ...(role === 'PRODUCTION_MANAGER' && {
          destination: order.customer_address,
        }),
        items: lines,
      };
    });
  }

  async listStaff(tenantId: string) {
    const [supervisors, quality, packing, exportStaff] = await Promise.all([
      this.staff.list(tenantId, 'Supervisor'), this.staff.list(tenantId, 'QC'),
      this.staff.list(tenantId, 'Packer'), this.staff.list(tenantId, 'Export'),
    ]);
    return { supervisors, quality, packing, export: exportStaff };
  }

  async setItemAssignment(
    tenantId: string, actor: string, poId: string, itemId: string,
    stage: ItemAssignmentStage, userId: string | null, previousUserId: string | null, targetDate?: string,
  ) {
    const dueDate = targetDate ? new Date(targetDate) : null;
    if (userId && (!dueDate || Number.isNaN(dueDate.getTime()))) {
      throw new BadRequestException('A valid due date is required for an assignment');
    }
    const field = stage === ItemAssignmentStage.Packing ? 'packing_assignment' : 'export_assignment';
    const department = stage === ItemAssignmentStage.Packing ? 'Packer' : 'Export';
    const member = userId ? await this.staff.requireMember(tenantId, department, userId) : null;
    const now = new Date();
    const updated = await this.orders.updateOne({
      tenant_id: tenantId,
      po_id: poId,
      status: { $in: activeStatuses },
      items: { $elemMatch: { item_id: itemId, [`${field}.user_id`]: previousUserId } },
    }, {
      $set: {
        [`items.$.${field}`]: member ? { user_id: member.user_id, name: member.name, assigned_at: now, target_date: dueDate } : null,
      },
      $inc: { __v: 1 },
      $push: { activity: {
        user_id: actor,
        department: 'Production Manager',
        action: `${member ? previousUserId ? 'Reassigned' : 'Assigned' : 'Unassigned'} ${stage}`,
        detail: member ? `Item ${itemId} assigned to ${member.name}` : `Item ${itemId}`,
        at: now,
      }},
    });
    if (!updated.matchedCount) {
      throw new ConflictException('The order or assignment changed. Refresh the order and try again.');
    }
    return { success: true };
  }

  async assignQuality(tenantId: string, actor: string, poId: string, itemId: string, userId: string, targetDate: string) {
    const dueDate = new Date(targetDate);
    if (!targetDate || Number.isNaN(dueDate.getTime())) {
      throw new BadRequestException('A valid due date is required for an assignment');
    }
    const member = await this.staff.requireMember(tenantId, 'QC', userId);
    const updated = await this.orders.updateOne({
      tenant_id: tenantId, po_id: poId, status: { $in: activeStatuses },
      items: { $elemMatch: { item_id: itemId, qa_checked_at: null } },
    }, {
      $set: {
        'items.$.qa_user_id': userId,
        'items.$.qa_target_date': dueDate,
      },
      $inc: { __v: 1 },
      $push: { activity: {
        user_id: actor, department: 'Production Manager', action: 'Assigned quality check',
        detail: `Item ${itemId} assigned to ${member.name}`, at: new Date(),
      }},
    });
    if (!updated.matchedCount) throw new NotFoundException('Open quality check item not found');
    return { success: true };
  }

  async checkQuality(tenantId: string, actor: string, poId: string, itemId: string, note = '') {
    const itemMatch = { item_id: itemId, qa_user_id: actor, qa_checked_at: null };
    const orderFilter = {
      tenant_id: tenantId, po_id: poId, status: { $in: activeStatuses },
      items: { $elemMatch: itemMatch },
    };
    const order = await this.orders.findOne(orderFilter).select('items').lean();
    const item = order?.items.find((line) => line.item_id === itemId);
    if (!item) throw new NotFoundException('Assigned quality check not found');
    const productionTarget = productionCartonsForItem(item);
    if (item.cartons <= 0 || (item.completed_cartons ?? 0) < productionTarget) {
      throw new BadRequestException('Production must reach 100% before completing QC');
    }
    const now = new Date();
    const activity: PurchaseOrderActivity = {
      user_id: actor, department: 'Quality Assurance', action: 'Marked item checked',
      detail: [item.item_name, note.trim()].filter(Boolean).join(' · '), at: now,
    };
    const completion = { at: now, user_id: actor, note: note.trim() };
    const updated = await this.orders.updateOne({
      ...orderFilter,
      items: { $elemMatch: {
        ...itemMatch, cartons: item.cartons, ...((productionTarget > 0) && { completed_cartons: { $gte: productionTarget } }),
      }},
    }, [
      { $set: {
        items: { $map: { input: '$items', as: 'item', in: { $cond: [
          { $and: [
            { $eq: ['$$item.item_id', { $literal: itemId }] },
            { $eq: ['$$item.qa_user_id', { $literal: actor }] },
          ] },
          { $mergeObjects: ['$$item', {
            qa_checked_at: now,
            qa_note: { $literal: completion.note },
            qa_completion_history: {
              $concatArrays: [
                { $ifNull: ['$$item.qa_completion_history', []] },
                { $literal: [completion] },
              ],
            },
          }] },
          '$$item',
        ] } } },
        __v: { $add: [{ $ifNull: ['$__v', 0] }, 1] },
        activity: { $concatArrays: [{ $ifNull: ['$activity', []] }, { $literal: [activity] }] },
      }},
    ]);
    if (!updated.matchedCount) throw new ConflictException('The assignment or production progress changed. Refresh the order and try again.');
    return { success: true };
  }

  async accountDetail(tenantId: string, poId: string) {
    const order = await this.purchases.findOnePurchaseOrder(tenantId, poId);
    if (order.status === PurchaseOrderStatus.DRAFT &&
        order.activity.some((event) => event.action === movedToDraftAction)) {
      throw new NotFoundException('Purchase Order not found');
    }
    const [assignments, reports] = await Promise.all([
      this.assignments.find({ tenant_id: tenantId, po_id: poId }).lean(),
      this.reports.find({ tenant_id: tenantId, po_id: poId }).lean(),
    ]);
    const userIds = new Set([
      ...order.activity.map((event) => event.user_id),
      ...assignments.flatMap((entry) => [entry.assigned_by_user_id, entry.supervisor_user_id]),
      ...order.items.map((item) => item.qa_user_id).filter(Boolean),
    ]);
    const users = await this.users.find({ user_id: { $in: [...userIds] } }).select('user_id full_name email_address').lean();
    const names = Object.fromEntries(users.map((user) => [user.user_id, user.full_name || user.email_address]));
    return { order, assignments, reports, names };
  }
}
