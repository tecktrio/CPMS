import {
  Injectable,
  NotFoundException,
  BadRequestException,
  ConflictException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { ClientSession, Error as MongooseError, Model } from 'mongoose';
import { v4 as uuidv4 } from 'uuid';
import {
  ProductionAssignment,
  ProductionAssignmentDocument,
} from '../../database/schemas/production-assignment.schema';
import {
  PurchaseOrder,
  PurchaseOrderDocument,
  PurchaseOrderStatus,
  releasedOrderStatuses,
  PurchaseOrderActivity,
  productionCartonsForItem,
  productionCartonGroups,
  cartonGroupPackets,
  stockPacketsForItem,
} from '../../database/schemas/purchase-order.schema';
import { AssignmentStaffService } from './assignment-staff.service';
import { StoreRoomsService } from '../store-rooms/store-rooms.service';
import {
  CreateProductionAssignmentDto,
  UpdateAssignmentDto,
  UpdateProgressDto,
} from './dtos/production-assignment.dto';

import {
  assignmentPacketTargets,
  assignMixedCartons,
  completedMixedCartons,
  completedAssignmentPackets,
  isAssignmentProductionDone,
  isItemProductionDone,
  productionPacketTarget,
} from './production-completion';

@Injectable()
export class ProductionService {
  constructor(
    @InjectModel(ProductionAssignment.name)
    private readonly assignmentModel: Model<ProductionAssignmentDocument>,
    @InjectModel(PurchaseOrder.name)
    private readonly poModel: Model<PurchaseOrderDocument>,
    private readonly staff: AssignmentStaffService,
    private readonly storeRooms: StoreRoomsService,
  ) {}

  async createAssignment(
    tenantId: string,
    assignedByUserId: string,
    dto: CreateProductionAssignmentDto,
  ) {
    const dueDate = new Date(dto.target_date);
    if (!dto.target_date || Number.isNaN(dueDate.getTime())) {
      throw new BadRequestException('A valid due date is required for an assignment');
    }
    const po = await this.poModel.findOne({
      tenant_id: tenantId,
      po_id: dto.po_id,
      status: { $in: [PurchaseOrderStatus.CONFIRMED, PurchaseOrderStatus.IN_PRODUCTION] },
    });
    if (!po) {
      throw new NotFoundException(`Purchase Order "${dto.po_id}" not found`);
    }

    const item = po.items.find((it) => it.item_id === dto.item_id);
    if (!item) {
      throw new NotFoundException(
        `Item "${dto.item_id}" not found in Purchase Order "${po.po_number}"`,
      );
    }

    const supervisor = await this.staff.requireMember(tenantId, 'Supervisor', dto.supervisor_user_id);

    const byPacket = dto.assigned_packets != null;
    if (byPacket === (dto.assigned_cartons != null)) {
      throw new BadRequestException('Provide either assigned packets or assigned cartons.');
    }
    const assignedCartons = dto.assigned_cartons ?? 0;
    // Enforce max cartons = remaining balance on this PO item
    const existingForItem = await this.assignmentModel.find({
      tenant_id: tenantId,
      po_id: po.po_id,
      item_id: item.item_id,
      status: { $ne: 'CANCELLED' },
    });
    const alreadyAssigned = existingForItem.reduce(
      (sum, a) => sum + (a.assigned_cartons || 0),
      0,
    );
    const remainingBalance = Math.max(0, productionCartonsForItem(item) - alreadyAssigned);
    if (assignedCartons > remainingBalance) {
      throw new BadRequestException(
        `Assigned cartons (${assignedCartons}) cannot exceed remaining balance (${remainingBalance} ctns) for "${item.item_name}"`,
      );
    }

    const packetTargets = assignmentPacketTargets(item, existingForItem);
    const remainingPackets = productionPacketTarget(item) -
      [...packetTargets.values()].reduce((sum, target) => sum + target, 0);
    const cartonGroups = !byPacket && item.carton_splits?.length
      ? assignMixedCartons(item, existingForItem, assignedCartons)
      : undefined;
    if (cartonGroups && cartonGroups.reduce((sum, group) => sum + group.cartons, 0) !== assignedCartons) {
      throw new ConflictException('The carton allocation has changed. Refresh and try again.');
    }
    const assignedPackets = dto.assigned_packets ?? (cartonGroups ? cartonGroupPackets(cartonGroups) : Math.max(0, Math.min(
      assignedCartons * item.packet_per_carton, remainingPackets,
    )));

    if ((byPacket && (!Number.isInteger(assignedPackets) || assignedPackets < 1)) ||
        assignedPackets > remainingPackets) {
      throw new BadRequestException(`Assign up to ${remainingPackets} available packets.`);
    }

    const newAssignment = new this.assignmentModel({
      assignment_id: uuidv4(),
      tenant_id: tenantId,
      po_id: po.po_id,
      po_number: po.po_number,
      po_item_id: item.item_id,
      item_id: item.item_id,
      item_name: item.item_name,
      supervisor_user_id: supervisor.user_id,
      supervisor_name: supervisor.name,
      assigned_cartons: assignedCartons,
      assigned_packets: assignedPackets,
      assigned_carton_groups: cartonGroups,
      completed_cartons: 0,
      production_done: false,
      status: 'PENDING',
      assigned_by_user_id: assignedByUserId || supervisor.user_id,
      notes: dto.notes?.trim() || '',
      target_date: dueDate,
    });

    await newAssignment.save();

    // Recalculate PO total assigned cartons
    await this.recalculatePoTotals(tenantId, po.po_id, {
      user_id: assignedByUserId, department: 'Production Manager', action: 'Assigned supervisor',
      detail: `${item.item_name}: ${assignedPackets} packets assigned to ${supervisor.name}`,
      at: new Date(),
    });

    return newAssignment;
  }

  private releasedOrderIds(tenantId: string) {
    return this.poModel.distinct('po_id', {
      tenant_id: tenantId,
      status: { $in: releasedOrderStatuses },
    });
  }

  async getMyAssignments(tenantId: string, supervisorUserId: string) {
    const orderIds = await this.releasedOrderIds(tenantId);
    return this.assignmentModel
      .find({
        tenant_id: tenantId,
        supervisor_user_id: supervisorUserId,
        po_id: { $in: orderIds },
        status: { $ne: 'CANCELLED' },
      })
      .sort({ created_at: -1 });
  }

  async getAssignmentsByPo(tenantId: string, poId: string, releasedOnly = false) {
    if (releasedOnly && !await this.poModel.exists({
      tenant_id: tenantId, po_id: poId, status: { $in: releasedOrderStatuses },
    })) return [];
    return this.assignmentModel
      .find({
        tenant_id: tenantId,
        po_id: poId,
        status: { $ne: 'CANCELLED' },
      })
      .sort({ item_name: 1, created_at: -1 });
  }

  async getAllAssignments(tenantId: string, releasedOnly = false) {
    const filter = releasedOnly ? { po_id: { $in: await this.releasedOrderIds(tenantId) } } : {};
    return this.assignmentModel
      .find({
        tenant_id: tenantId,
        ...filter,
        status: { $ne: 'CANCELLED' },
      })
      .sort({ created_at: -1 });
  }

  async surplusDestinations(tenantId: string) {
    return this.storeRooms.productionSurplusDestinations(tenantId);
  }

  async updateProgress(
    tenantId: string,
    assignmentId: string,
    requestingUserId: string,
    dto: UpdateProgressDto,
  ) {
    if (dto.surplus_store_room_id != null) {
      if (!dto.mark_done || dto.remaining_packets !== 0) {
        throw new BadRequestException('Select a cold room when completing production with extra packets.');
      }
      return this.poModel.db.transaction((session) =>
        this.saveProgress(tenantId, assignmentId, requestingUserId, dto, session),
      );
    }
    return this.saveProgress(tenantId, assignmentId, requestingUserId, dto);
  }

  private async saveProgress(
    tenantId: string,
    assignmentId: string,
    requestingUserId: string,
    dto: UpdateProgressDto,
    session?: ClientSession,
  ) {
    const assignmentQuery = this.assignmentModel.findOne({
      tenant_id: tenantId,
      assignment_id: assignmentId,
      supervisor_user_id: requestingUserId,
      status: { $ne: 'CANCELLED' },
    });
    const assignment = await (session ? assignmentQuery.session(session) : assignmentQuery);

    if (!assignment) {
      throw new NotFoundException('Production assignment not found');
    }

    const previousSurplus = assignment.surplus_packets ?? 0;
    const surplus = dto.surplus_packets ?? previousSurplus;
    if (assignment.surplus_store_room_id && dto.mark_done &&
        dto.remaining_packets === 0 && surplus === previousSurplus &&
        dto.surplus_store_room_id === assignment.surplus_store_room_id) {
      return assignment;
    }
    if (!Number.isSafeInteger(surplus) || surplus < 0 ||
        (surplus > 0 && dto.remaining_packets !== 0)) {
      throw new BadRequestException('Extra packets can be recorded after all assigned packets are produced.');
    }
    if (dto.mark_done && surplus > 0 && !session) {
      throw new BadRequestException('Select a cold room for the extra packets before marking production done.');
    }
    if (session && surplus === 0) {
      throw new BadRequestException('Select a cold room only when there are extra packets to store.');
    }

    const orderFilter = {
      tenant_id: tenantId,
      po_id: assignment.po_id,
      status: { $in: [PurchaseOrderStatus.CONFIRMED, PurchaseOrderStatus.IN_PRODUCTION] },
      'items.item_id': assignment.item_id,
    };
    const byPacket = dto.remaining_packets != null;
    if (byPacket === (dto.completed_cartons != null)) {
      throw new BadRequestException('Provide either remaining packets or completed cartons.');
    }
    let completedCartons = dto.completed_cartons;
    let completedPackets: number | undefined;
    let previousPackets: number | undefined;
    let packetTarget: number | undefined;
    if (byPacket) {
      const orderQuery = this.poModel.findOne(orderFilter);
      const order = await (session ? orderQuery.session(session) : orderQuery);
      const item = order?.items.find((line) => line.item_id === assignment.item_id);
      if (!item) throw new NotFoundException('Active purchase order item not found');
      let siblings: ProductionAssignmentDocument[] = [];
      if (assignment.assigned_packets == null) {
        const siblingQuery = this.assignmentModel.find({
          tenant_id: tenantId, po_id: assignment.po_id, item_id: assignment.item_id,
          status: { $ne: 'CANCELLED' },
        });
        siblings = await (session ? siblingQuery.session(session) : siblingQuery);
      }
      packetTarget = assignment.assigned_packets ??
        assignmentPacketTargets(item, siblings).get(assignmentId) ?? 0;
      if (dto.expected_assigned_packets != null && dto.expected_assigned_packets !== packetTarget) {
        throw new ConflictException('The assigned packet quantity changed. Close and reopen this assignment.');
      }
      if (!Number.isInteger(dto.remaining_packets) || dto.remaining_packets < 0 ||
          dto.remaining_packets > packetTarget || packetTarget <= 0) {
        throw new BadRequestException(`Enter 0 to ${packetTarget} remaining packets.`);
      }
      completedPackets = packetTarget - dto.remaining_packets;
      if (!Number.isSafeInteger(completedPackets + surplus)) {
        throw new BadRequestException('Enter a valid completed packet quantity.');
      }
      previousPackets = completedAssignmentPackets(assignment, packetTarget, item.packet_per_carton);
      completedCartons = assignment.assigned_cartons === 0 ? 0 : dto.remaining_packets === 0
        ? assignment.assigned_cartons
        : assignment.assigned_carton_groups?.length
          ? completedMixedCartons(assignment.assigned_carton_groups, completedPackets)
          : Math.floor(completedPackets / item.packet_per_carton);
    } else if (!await this.poModel.exists(orderFilter)) {
      throw new NotFoundException('Active purchase order item not found');
    } else if (assignment.assigned_cartons === 0 || assignment.completed_packets != null) {
      throw new BadRequestException('Update this assignment using remaining packets.');
    }

    if (completedCartons > assignment.assigned_cartons) {
      throw new BadRequestException(
        `Completed cartons (${completedCartons}) cannot exceed assigned cartons (${assignment.assigned_cartons})`,
      );
    }

    const complete = byPacket ? dto.remaining_packets === 0 : completedCartons === assignment.assigned_cartons;
    if (dto.mark_done && !complete) {
      throw new BadRequestException(byPacket
        ? 'Set remaining packets to zero before marking production done'
        : 'Complete all assigned cartons before marking production done');
    }
    const previousCartons = assignment.completed_cartons;
    const changed = byPacket
      ? previousPackets !== completedPackets || previousSurplus !== surplus
      : previousCartons !== completedCartons;
    if ((isAssignmentProductionDone(assignment) && changed) || assignment.surplus_store_room_id) {
      throw new BadRequestException('Production is already marked done for this assignment');
    }
    const markedDone = dto.mark_done === true && !assignment.production_done;
    const now = new Date();
    if (changed) {
      assignment.completed_cartons = completedCartons;
      if (byPacket) {
        // Purchase order and packing totals use completed_packets.
        assignment.assigned_packets = packetTarget;
        assignment.completed_packets = completedPackets;
        assignment.surplus_packets = surplus;
      }
      if ((byPacket ? completedPackets : completedCartons) === 0) {
        assignment.status = 'PENDING';
        assignment.completed_at = null;
      } else if (complete) {
        assignment.status = 'COMPLETED';
        assignment.completed_at = now;
      } else {
        assignment.status = 'IN_PROGRESS';
        assignment.completed_at = null;
      }
      if (previousCartons !== completedCartons || previousPackets !== completedPackets) {
        assignment.progress_history.push({
          at: now,
          user_id: requestingUserId,
          supervisor_name: assignment.supervisor_name,
          previous_cartons: previousCartons,
          completed_cartons: completedCartons,
          ...(byPacket && { previous_packets: previousPackets, completed_packets: completedPackets }),
        });
      }
    }
    let storedIn: string | undefined;
    if (markedDone && session) {
      const room = await this.storeRooms.addItem(
        tenantId, dto.surplus_store_room_id, assignment.item_id,
        undefined, surplus, undefined, undefined, session,
      );
      assignment.surplus_store_room_id = room.store_room_id;
      storedIn = room.room_name;
    }
    if (markedDone) assignment.production_done = true;
    else if (changed) assignment.production_done = false;
    if (changed || markedDone) {
      if (session) await assignment.save({ session });
      else await assignment.save();
    }

    // Roll up to PO line item and PO totals
    const activity = changed || markedDone ? {
      user_id: requestingUserId,
      department: 'Supervisor',
      action: markedDone ? 'Marked production done' : 'Updated production progress',
      detail: byPacket
        ? `${assignment.item_name}: ${dto.remaining_packets} of ${packetTarget} packets remaining` +
          (surplus > 0 ? ` · ${surplus} extra packets${storedIn ? ` stored in ${storedIn}` : ''}` : '')
        : `${assignment.item_name}: ${completedCartons} / ${assignment.assigned_cartons} cartons`,
      at: now,
    } : undefined;
    if (session) await this.savePoTotals(tenantId, assignment.po_id, activity, session);
    else await this.recalculatePoTotals(tenantId, assignment.po_id, activity);

    return assignment;
  }

  async updateAssignment(
    tenantId: string,
    assignmentId: string,
    dto: UpdateAssignmentDto,
    actor: string,
  ) {
    const assignment = await this.assignmentModel.findOne({
      tenant_id: tenantId,
      assignment_id: assignmentId,
      status: { $ne: 'CANCELLED' },
    });

    if (!assignment) {
      throw new NotFoundException('Production assignment not found');
    }

    const activeOrder = await this.poModel.exists({
      tenant_id: tenantId,
      po_id: assignment.po_id,
      status: { $in: [PurchaseOrderStatus.CONFIRMED, PurchaseOrderStatus.IN_PRODUCTION] },
      'items.item_id': assignment.item_id,
    });
    if (!activeOrder) throw new NotFoundException('Active purchase order item not found');

    const dueDate = dto.target_date === undefined ? assignment.target_date : new Date(dto.target_date);
    if ((dto.target_date !== undefined && !dto.target_date) ||
        ((dto.target_date !== undefined || dto.supervisor_user_id !== undefined ||
          dto.assigned_cartons !== undefined || dto.assigned_packets !== undefined) && (!dueDate || Number.isNaN(dueDate.getTime())))) {
      throw new BadRequestException('A valid due date is required for an assignment');
    }

    if (dto.supervisor_user_id && dto.supervisor_user_id !== assignment.supervisor_user_id) {
      if (assignment.completed_cartons > 0 || assignment.completed_packets > 0 || assignment.production_done) {
        throw new BadRequestException('An assignment with recorded production cannot be reassigned.');
      }
      const supervisor = await this.staff.requireMember(tenantId, 'Supervisor', dto.supervisor_user_id);
      assignment.supervisor_user_id = supervisor.user_id;
      assignment.supervisor_name = supervisor.name;
    }

    if (assignment.production_done && dto.assigned_cartons != null &&
        dto.assigned_cartons !== assignment.assigned_cartons) {
      throw new BadRequestException('Production is already marked done for this assignment');
    }

    if (dto.assigned_packets != null) {
      if (dto.assigned_cartons != null) {
        throw new BadRequestException('Provide either assigned packets or assigned cartons.');
      }
      const po = await this.poModel.findOne({ tenant_id: tenantId, po_id: assignment.po_id });
      const item = po?.items.find((line) => line.item_id === assignment.item_id);
      if (!item) throw new NotFoundException('Active purchase order item not found');
      const active = await this.assignmentModel.find({
        tenant_id: tenantId, po_id: assignment.po_id, item_id: assignment.item_id,
        status: { $ne: 'CANCELLED' },
      });
      const targets = assignmentPacketTargets(item, active);
      const current = targets.get(assignmentId) ?? 0;
      const available = productionPacketTarget(item) -
        [...targets.values()].reduce((sum, target) => sum + target, 0) + current;
      if (!Number.isInteger(dto.assigned_packets) || dto.assigned_packets < 1 || dto.assigned_packets > available) {
        throw new BadRequestException(`Assign up to ${available} available packets.`);
      }
      if (dto.assigned_packets !== current || assignment.assigned_cartons === 0) {
        if (assignment.completed_cartons > 0 || assignment.completed_packets > 0 || assignment.production_done) {
          throw new BadRequestException('An assignment with recorded production cannot be resized.');
        }
        assignment.assigned_cartons = 0;
        assignment.assigned_carton_groups = undefined;
        assignment.assigned_packets = dto.assigned_packets;
      }
    }

    if (dto.assigned_cartons !== undefined) {
      if (assignment.assigned_cartons === 0) throw new BadRequestException('Resize this assignment in packets.');
      if (dto.assigned_cartons < assignment.completed_cartons) {
        throw new BadRequestException(
          `Assigned cartons (${dto.assigned_cartons}) cannot be less than already completed cartons (${assignment.completed_cartons})`,
        );
      }

      // Check against PO item remaining balance (excluding this assignment's previous qty)
      const po = await this.poModel.findOne({
        tenant_id: tenantId,
        po_id: assignment.po_id,
      });
      const item = po?.items.find((it) => it.item_id === assignment.item_id);
      if (item) {
        const otherAssignments = await this.assignmentModel.find({
          tenant_id: tenantId,
          po_id: assignment.po_id,
          item_id: assignment.item_id,
          assignment_id: { $ne: assignment.assignment_id },
          status: { $ne: 'CANCELLED' },
        });
        const otherAssigned = otherAssignments.reduce(
          (sum, a) => sum + (a.assigned_cartons || 0),
          0,
        );
        const maxAllowed = Math.max(0, productionCartonsForItem(item) - otherAssigned);
        if (dto.assigned_cartons > maxAllowed) {
          throw new BadRequestException(
            `Assigned cartons (${dto.assigned_cartons}) cannot exceed remaining PO balance (${maxAllowed} ctns)`,
          );
        }
        const targets = assignmentPacketTargets(item, [...otherAssignments, assignment]);
        const remainingPackets = productionPacketTarget(item) -
          otherAssignments.reduce((sum, entry) => sum + (targets.get(entry.assignment_id) ?? 0), 0);
        const cartonGroups = item.carton_splits?.length
          ? dto.assigned_cartons === assignment.assigned_cartons && assignment.assigned_carton_groups?.length
            ? assignment.assigned_carton_groups
            : assignMixedCartons(item, otherAssignments, dto.assigned_cartons)
          : undefined;
        if (cartonGroups && cartonGroups.reduce((sum, group) => sum + group.cartons, 0) !== dto.assigned_cartons) {
          throw new ConflictException('The carton allocation has changed. Refresh and try again.');
        }
        const nextTarget = cartonGroups ? cartonGroupPackets(cartonGroups) : Math.max(0, Math.min(
          dto.assigned_cartons * item.packet_per_carton, remainingPackets,
        ));
        const currentTarget = targets.get(assignment.assignment_id) ?? 0;
        if (nextTarget > remainingPackets ||
            nextTarget < completedAssignmentPackets(assignment, currentTarget, item.packet_per_carton) ||
            ((assignment.production_done || assignment.surplus_packets > 0) && nextTarget !== currentTarget)) {
          throw new BadRequestException('The updated packet target would conflict with recorded production.');
        }
        if (cartonGroups && (assignment.completed_packets > 0 || assignment.completed_cartons > 0) &&
            dto.assigned_cartons !== assignment.assigned_cartons) {
          throw new BadRequestException('Mixed cartons cannot be reassigned after production has started.');
        }
        assignment.assigned_carton_groups = cartonGroups;
        assignment.assigned_packets = nextTarget;
      }

      assignment.assigned_cartons = dto.assigned_cartons;
      if (assignment.completed_cartons === 0) {
        assignment.status = 'PENDING';
        assignment.completed_at = null;
      } else if (assignment.completed_cartons >= assignment.assigned_cartons) {
        assignment.status = 'COMPLETED';
        assignment.completed_at = new Date();
      } else {
        assignment.status = 'IN_PROGRESS';
        assignment.completed_at = null;
      }
    }

    if (dto.notes !== undefined) {
      assignment.notes = dto.notes.trim();
    }

    if (dto.target_date !== undefined) {
      assignment.target_date = dueDate;
    }

    await assignment.save();
    await this.recalculatePoTotals(tenantId, assignment.po_id, {
      user_id: actor, department: 'Production Manager', action: 'Updated production assignment',
      detail: `${assignment.item_name}: ${assignment.assigned_packets ?? 0} packets assigned to ${assignment.supervisor_name}`,
      at: new Date(),
    });

    return assignment;
  }

  async cancelAssignment(tenantId: string, assignmentId: string, actor: string) {
    const assignment = await this.assignmentModel.findOne({
      tenant_id: tenantId,
      assignment_id: assignmentId,
      status: { $ne: 'CANCELLED' },
    });

    if (!assignment) {
      throw new NotFoundException('Production assignment not found');
    }

    if (assignment.completed_cartons > 0 || assignment.completed_packets > 0 || assignment.production_done) {
      throw new BadRequestException('An assignment with recorded production cannot be cancelled.');
    }
    assignment.status = 'CANCELLED';
    await assignment.save();

    await this.recalculatePoTotals(tenantId, assignment.po_id, {
      user_id: actor, department: 'Production Manager', action: 'Cancelled production assignment',
      detail: `${assignment.item_name}: ${assignment.supervisor_name}`, at: new Date(),
    });

    return { message: 'Assignment cancelled successfully', assignment_id: assignmentId };
  }

  private async recalculatePoTotals(tenantId: string, poId: string, activity?: PurchaseOrderActivity) {
    for (let attempt = 0; attempt < 3; attempt++) {
      try {
        await this.savePoTotals(tenantId, poId, activity);
        return;
      } catch (error) {
        if (!(error instanceof MongooseError.VersionError) || attempt === 2) throw error;
      }
    }
  }

  private async savePoTotals(
    tenantId: string, poId: string, activity?: PurchaseOrderActivity, session?: ClientSession,
  ) {
    const orderQuery = this.poModel.findOne({ tenant_id: tenantId, po_id: poId });
    const po = await (session ? orderQuery.session(session) : orderQuery);
    if (!po) return;

    const assignmentsQuery = this.assignmentModel.find({
      tenant_id: tenantId,
      po_id: poId,
      status: { $ne: 'CANCELLED' },
    });
    const activeAssignments = await (session ? assignmentsQuery.session(session) : assignmentsQuery);

    let totalAssigned = 0;
    let totalCompleted = 0;

    // Map item completions
    const itemCompletions = new Map<string, number>();
    const assignmentsByItem = new Map<string, typeof activeAssignments>();
    for (const a of activeAssignments) {
      totalAssigned += a.assigned_cartons || 0;
      totalCompleted += a.completed_cartons || 0;
      const cur = itemCompletions.get(a.item_id) || 0;
      itemCompletions.set(a.item_id, cur + (a.completed_cartons || 0));
      const itemAssignments = assignmentsByItem.get(a.item_id) ?? [];
      itemAssignments.push(a);
      assignmentsByItem.set(a.item_id, itemAssignments);
    }

    for (const it of po.items) {
      it.completed_cartons = itemCompletions.get(it.item_id) || 0;
      const assignments = assignmentsByItem.get(it.item_id) ?? [];
      const finishedAssignments = isItemProductionDone(assignments);
      const target = productionCartonsForItem(it);
      it.production_done = stockPacketsForItem(it) > 0
        ? target === 0 || (finishedAssignments && it.completed_cartons >= target)
        : finishedAssignments;
      if (assignments.some((assignment) => assignment.assigned_cartons === 0)) {
        const targets = assignmentPacketTargets(it, assignments);
        const completedPackets = assignments.reduce((sum, assignment) => sum +
          completedAssignmentPackets(assignment, targets.get(assignment.assignment_id) ?? 0, it.packet_per_carton), 0);
        const groups = productionCartonGroups(it);
        const assignedPackets = [...targets.values()].reduce((sum, packets) => sum + packets, 0);
        const legacyAssigned = assignments.reduce((sum, assignment) => sum + assignment.assigned_cartons, 0);
        const legacyCompleted = it.completed_cartons;
        it.completed_cartons = completedMixedCartons(groups, completedPackets);
        totalCompleted += it.completed_cartons - legacyCompleted;
        totalAssigned += completedMixedCartons(groups, assignedPackets) - legacyAssigned;
        it.production_done = finishedAssignments && completedPackets >= productionPacketTarget(it);
      }
      if (['PENDING', 'IN_PRODUCTION', 'PRODUCED'].includes(it.item_status)) {
        if (it.production_done) it.item_status = 'PRODUCED';
        else if (it.completed_cartons === 0 &&
          !assignmentsByItem.get(it.item_id)?.some((assignment) => assignment.completed_packets > 0)) {
          it.item_status = 'PENDING';
        }
        else it.item_status = 'IN_PRODUCTION';
      }
    }

    po.total_assigned_cartons = totalAssigned;
    po.total_completed_cartons = totalCompleted;

    if ((totalCompleted > 0 || activeAssignments.some((assignment) => assignment.completed_packets > 0)) && po.status === PurchaseOrderStatus.CONFIRMED) {
      po.status = PurchaseOrderStatus.IN_PRODUCTION;
    }
    if (activity) po.activity.push(activity);
    po.markModified('items');
    if (session) await po.save({ session });
    else await po.save();
  }
}

