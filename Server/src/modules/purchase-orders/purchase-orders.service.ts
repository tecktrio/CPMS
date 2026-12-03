import {
  assignmentPacketTargets, availablePackingPackets, completedAssignmentPackets,
  completedMixedCartons, isAssignmentProductionDone, productionPacketTarget,
} from '../production/production-completion';
import {
  Injectable,
  NotFoundException,
  ConflictException,
  ForbiddenException,
  BadRequestException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { ClientSession, Model } from 'mongoose';
import { v4 as uuidv4 } from 'uuid';
import { StoreRoom, StoreRoomDocument } from '../../database/schemas/store-room.schema';
import { ProductionAssignment, ProductionAssignmentDocument } from '../../database/schemas/production-assignment.schema';
import { QcReport, QcReportDocument } from '../../database/schemas/qc-report.schema';
import {
  Customer,
  CustomerDocument,
} from '../../database/schemas/customer.schema';
import {
  PurchaseOrder,
  PurchaseOrderDocument,
  PurchaseOrderStatus,
  PurchaseOrderItem,
  orderedCartonGroups,
  cartonGroupPackets,
  productionCartonsForItem,
  productionCartonGroups,
  stockPacketsForItem,
  isItemPackingDone,
  packedPacketCounts,
  releasedOrderStatuses,
  movedToDraftAction,
} from '../../database/schemas/purchase-order.schema';
import {
  CreateCustomerDto,
  UpdateCustomerDto,
} from './dtos/customer.dto';
import {
  CreatePurchaseOrderDto,
  UpdatePurchaseOrderDto,
} from './dtos/purchase-order.dto';

@Injectable()
export class PurchaseOrdersService {
  constructor(
    @InjectModel(Customer.name)
    private readonly customerModel: Model<CustomerDocument>,
    @InjectModel(PurchaseOrder.name)
    private readonly poModel: Model<PurchaseOrderDocument>,
    @InjectModel(StoreRoom.name)
    private readonly storeRoomModel: Model<StoreRoomDocument>,
    @InjectModel(ProductionAssignment.name)
    private readonly assignmentModel: Model<ProductionAssignmentDocument>,
    @InjectModel(QcReport.name)
    private readonly qcReportModel: Model<QcReportDocument>,
  ) {}

  // ===================== CUSTOMERS =====================

  async createCustomer(tenantId: string, dto: CreateCustomerDto) {
    const trimmedName = dto.customer_name.trim();

    const existing = await this.customerModel.findOne({
      tenant_id: tenantId,
      customer_name: new RegExp(`^${trimmedName}$`, 'i'),
    });

    if (existing) {
      if (!existing.is_active) {
        existing.is_active = true;
        if (dto.address) existing.address = dto.address.trim();
        if (dto.contact_details) existing.contact_details = dto.contact_details.trim();
        await existing.save();
        return existing;
      }
      return existing; // Idempotently return existing customer
    }

    const customer = new this.customerModel({
      customer_id: uuidv4(),
      tenant_id: tenantId,
      customer_name: trimmedName,
      address: dto.address?.trim() || '',
      contact_details: dto.contact_details?.trim() || '',
      is_active: true,
    });

    await customer.save();
    return customer;
  }

  async findAllCustomers(tenantId: string) {
    return this.customerModel
      .find({ tenant_id: tenantId, is_active: true })
      .sort({ customer_name: 1 });
  }

  async findCustomerById(tenantId: string, customerId: string) {
    const customer = await this.customerModel.findOne({
      tenant_id: tenantId,
      customer_id: customerId,
    });
    if (!customer) {
      throw new NotFoundException('Customer not found');
    }
    return customer;
  }

  async updateCustomer(
    tenantId: string,
    customerId: string,
    dto: UpdateCustomerDto,
  ) {
    const customer = await this.findCustomerById(tenantId, customerId);

    if (dto.customer_name !== undefined) {
      customer.customer_name = dto.customer_name.trim();
    }
    if (dto.address !== undefined) {
      customer.address = dto.address.trim();
    }
    if (dto.contact_details !== undefined) {
      customer.contact_details = dto.contact_details.trim();
    }
    if (dto.is_active !== undefined) {
      customer.is_active = dto.is_active;
    }

    await customer.save();
    return customer;
  }

  async deleteCustomer(tenantId: string, customerId: string) {
    const customer = await this.findCustomerById(tenantId, customerId);
    customer.is_active = false;
    await customer.save();
    return { success: true, message: 'Customer removed' };
  }

  // ===================== PURCHASE ORDERS =====================

  private orderedPackets(item: Pick<PurchaseOrderItem, 'cartons' | 'packet_per_carton' | 'carton_splits'>, legacyTotal?: number) {
    if (!item.carton_splits?.length) return legacyTotal ?? item.cartons * item.packet_per_carton;
    const splitCartons = item.carton_splits.reduce((sum, group) => sum + group.cartons, 0);
    if (!Number.isInteger(item.cartons) || !Number.isInteger(item.packet_per_carton) ||
        item.packet_per_carton < 1 || splitCartons > item.cartons ||
        item.carton_splits.some((group) => !Number.isInteger(group.cartons) || group.cartons < 1 ||
          !Number.isInteger(group.packets_per_carton) || group.packets_per_carton < 1)) {
      throw new BadRequestException('Split carton counts cannot exceed the total cartons.');
    }
    return cartonGroupPackets(orderedCartonGroups(item));
  }

  private async saveWithStock(
    tenantId: string,
    previous: PurchaseOrderItem[],
    next: PurchaseOrderItem[],
    save: (session?: ClientSession) => Promise<unknown>,
    requireTransaction = false,
  ) {
    const lineCounts = new Map<string, number>();
    for (const item of next ?? []) {
      lineCounts.set(item.item_id, (lineCounts.get(item.item_id) ?? 0) + 1);
    }
    const changes = new Map<string, Map<string, number>>();
    for (const [items, sign] of [[previous, -1], [next, 1]] as const) {
      for (const item of items ?? []) {
        const packets = stockPacketsForItem(item);
        if (sign > 0 && item.carton_splits?.length && lineCounts.get(item.item_id) > 1) {
          throw new BadRequestException('Combine duplicate lines before splitting cartons for an item.');
        }
        if (sign > 0 && packets > 0) {
          if (lineCounts.get(item.item_id) > 1) {
            throw new BadRequestException('Combine duplicate lines for an item before using store room stock.');
          }
          if (new Set(item.stock_allocations?.map((allocation) => allocation.store_room_id)).size !==
              item.stock_allocations?.length) {
            throw new BadRequestException('Select each store room only once per item.');
          }
          if (!Number.isInteger(item.cartons) || !Number.isInteger(item.packet_per_carton) ||
              packets > cartonGroupPackets(orderedCartonGroups(item)) ||
              item.total_packets !== cartonGroupPackets(orderedCartonGroups(item))) {
            throw new BadRequestException('Selected stock cannot exceed the packets ordered.');
          }
        }
        for (const allocation of item.stock_allocations ?? []) {
          const room = changes.get(allocation.store_room_id) ?? new Map<string, number>();
          room.set(item.item_id, (room.get(item.item_id) ?? 0) + sign * allocation.packets);
          changes.set(allocation.store_room_id, room);
        }
      }
    }
    if (!requireTransaction && ![...changes.values()].some((room) => [...room.values()].some((packets) => packets !== 0))) {
      await save();
      return;
    }

    await this.poModel.db.transaction(async (session) => {
      for (const [roomId, allocations] of changes) {
        if (![...allocations.values()].some((packets) => packets !== 0)) continue;
        const room = await this.storeRoomModel.findOne({
          tenant_id: tenantId,
          store_room_id: roomId,
        }).session(session);
        if (!room) throw new ConflictException('A selected store room is no longer available.');

        for (const [itemId, packets] of allocations) {
          if (packets === 0) continue;
          const slots = room.items.filter((item) => item.item_id === itemId);
          if (packets > 0) {
            if (!room.is_active || slots.reduce((sum, slot) => sum + Math.floor(slot.quantity), 0) < packets) {
              throw new ConflictException(`Stock in "${room.room_name}" has changed. Refresh and select the available packets again.`);
            }
            let remaining = packets;
            for (const slot of slots) {
              const taken = Math.min(Math.floor(slot.quantity), remaining);
              slot.quantity -= taken;
              remaining -= taken;
            }
          } else if (slots.length > 0) {
            slots[0].quantity -= packets;
          } else {
            room.items.push({ item_id: itemId, division: '', quantity: -packets, min_count: 0 });
            room.item_ids = [...new Set([...room.item_ids, itemId])];
          }
        }
        await room.save({ session });
      }
      await save(session);
    });
  }

  async createPurchaseOrder(
    tenantId: string,
    dto: CreatePurchaseOrderDto,
    userId: string,
    draftWorkflow = false,
    department = 'Sales',
  ) {
    if (draftWorkflow && dto.status !== undefined && dto.status !== PurchaseOrderStatus.DRAFT) {
      throw new BadRequestException(`${department} must create purchase orders as drafts`);
    }

    const poNum = dto.po_number.trim().toUpperCase();

    const existing = await this.poModel.findOne({
      tenant_id: tenantId,
      po_number: poNum,
    });

    if (existing) {
      throw new ConflictException(
        `Purchase Order number '${poNum}' already exists in your organization`,
      );
    }

    // Process and validate items
    const processedItems = (dto.items || []).map((it) => {
      const perCarton = Number(it.packet_per_carton) || 0;
      const cartons = Number(it.cartons) || 0;
      const splits = it.carton_splits ?? [];
      const totalPackets = this.orderedPackets({ cartons, packet_per_carton: perCarton, carton_splits: splits }, it.total_packets);
      const qtyPerPacket =
        it.quantity_per_packet !== undefined && Number(it.quantity_per_packet) >= 0
          ? Number(it.quantity_per_packet)
          : 1;

      return {
        item_id: it.item_id,
        stock_allocations: it.stock_allocations ?? [],
        carton_splits: splits,
        item_name: it.item_name.trim(),
        specification: it.specification?.trim() || '',
        packet_per_carton: perCarton,
        cartons: cartons,
        total_packets: totalPackets,
        quantity_per_packet: qtyPerPacket,
        unit: it.unit || '',
        completed_cartons:
          it.completed_cartons !== undefined ? Number(it.completed_cartons) : 0,
        qc_passed: it.qc_passed === true,
        packed_cartons:
          it.packed_cartons !== undefined ? Number(it.packed_cartons) : 0,
        shipped_cartons:
          it.shipped_cartons !== undefined ? Number(it.shipped_cartons) : 0,
        item_status: it.item_status || 'PENDING',
      };
    });

    const totalCartons = processedItems.reduce(
      (sum, it) => sum + (it.cartons || 0),
      0,
    );
    const totalPackets = processedItems.reduce(
      (sum, it) => sum + (it.total_packets || 0),
      0,
    );

    const poDate = new Date(dto.po_date);
    const shippingDate = dto.expected_shipping_date
      ? new Date(dto.expected_shipping_date)
      : null;

    const po = new this.poModel({
      po_id: uuidv4(),
      tenant_id: tenantId,
      po_number: poNum,
      po_date: isNaN(poDate.getTime()) ? new Date() : poDate,
      expected_shipping_date: shippingDate && !isNaN(shippingDate.getTime()) ? shippingDate : null,
      customer_id: dto.customer_id,
      customer_name: dto.customer_name.trim(),
      customer_address: dto.customer_address?.trim() || '',
      customer_contact: dto.customer_contact?.trim() || '',
      items: processedItems,
      total_cartons: totalCartons,
      total_packets: totalPackets,
      total_items_count: processedItems.length,
      status: dto.status || PurchaseOrderStatus.DRAFT,
      notes: dto.notes?.trim() || '',
      activity: [{
        user_id: userId,
        department,
        action: 'Created purchase order',
        detail: dto.status || PurchaseOrderStatus.DRAFT,
        at: new Date(),
      }],
    });

    if (po.status === PurchaseOrderStatus.CANCELLED &&
        processedItems.some((item) => stockPacketsForItem(item) > 0)) {
      throw new BadRequestException('A cancelled order cannot use store room stock.');
    }
    await this.saveWithStock(tenantId, [], po.items, (session) => po.save({ session }));
    return po;
  }

  async findAllPurchaseOrders(tenantId: string, confirmedOnly = false) {
    return this.poModel
      .find({
        tenant_id: tenantId,
        ...(confirmedOnly && { status: { $in: releasedOrderStatuses } }),
      })
      .sort({ po_date: -1, created_at: -1 });
  }

  async findOnePurchaseOrder(tenantId: string, poId: string, confirmedOnly = false) {
    const po = await this.poModel.findOne({
      tenant_id: tenantId,
      po_id: poId,
      ...(confirmedOnly && { status: { $in: releasedOrderStatuses } }),
    });
    if (!po) {
      throw new NotFoundException('Purchase Order not found');
    }
    return po;
  }

  private async reviseSupervisorTargets(
    po: PurchaseOrderDocument, previous: PurchaseOrderItem, revised: PurchaseOrderItem,
    session: ClientSession,
  ) {
    const assignments = await this.assignmentModel.find({
      tenant_id: po.tenant_id, po_id: po.po_id, item_id: previous.item_id,
      status: { $ne: 'CANCELLED' },
    }).sort({ created_at: 1, assignment_id: 1 }).session(session);
    if (!assignments.length) {
      if (previous.completed_cartons > 0 || previous.production_done) {
        throw new BadRequestException('Split quantities cannot change when recorded production has no supervisor assignments.');
      }
      return;
    }

    const oldTargets = assignmentPacketTargets(previous, assignments);
    const progress = assignments.map((assignment) => {
      const target = oldTargets.get(assignment.assignment_id) ?? 0;
      return {
        target,
        completed: completedAssignmentPackets(assignment, target, previous.packet_per_carton),
        done: isAssignmentProductionDone(assignment),
      };
    });
    const oldAssignedCartons = assignments.some((assignment) => assignment.assigned_cartons === 0)
      ? completedMixedCartons(productionCartonGroups(previous), [...oldTargets.values()].reduce((sum, count) => sum + count, 0))
      : assignments.reduce((sum, assignment) => sum + assignment.assigned_cartons, 0);
    const oldAssigned = progress.reduce((sum, entry) => sum + entry.target, 0);
    const completed = progress.reduce((sum, entry) => sum + entry.completed, 0);
    const target = productionPacketTarget(revised);
    const minimums = progress.map((entry) => Math.max(1, entry.completed));
    const minimum = minimums.reduce((sum, count) => sum + count, 0);
    if (target < minimum) {
      throw new BadRequestException(`Keep at least ${minimum} production packets to retain the existing supervisors and recorded progress.`);
    }

    // Keep each supervisor's share of unfinished work, including any unassigned share.
    const weights = progress.map((entry, index) => Math.max(0, entry.target - minimums[index]));
    const unassigned = Math.max(0, productionPacketTarget(previous) - oldAssigned);
    const totalWeight = weights.reduce((sum, weight) => sum + weight, unassigned);
    const extra = target - minimum;
    let cumulativeWeight = 0;
    let distributed = 0;
    for (const [index, assignment] of assignments.entries()) {
      cumulativeWeight += totalWeight > 0 ? weights[index] : 1;
      const throughThisAssignment = Math.floor(extra * cumulativeWeight / (totalWeight || assignments.length));
      const next = minimums[index] + throughThisAssignment - distributed;
      distributed = throughThisAssignment;
      const entry = progress[index];
      if (assignment.surplus_packets > 0 && next !== entry.target) {
        throw new BadRequestException('A supervisor target with recorded surplus cannot be resized.');
      }
      const complete = entry.completed === next;
      assignment.assigned_cartons = 0;
      assignment.assigned_carton_groups = undefined;
      assignment.assigned_packets = next;
      assignment.completed_cartons = 0;
      assignment.completed_packets = entry.completed;
      assignment.production_done = complete && entry.done;
      assignment.status = complete ? 'COMPLETED' : entry.completed > 0 ? 'IN_PROGRESS' : 'PENDING';
      assignment.completed_at = complete ? assignment.completed_at ?? new Date() : null;
      await assignment.save({ session });
    }

    const groups = productionCartonGroups(revised);
    revised.completed_cartons = completedMixedCartons(groups, completed);
    revised.production_done = completed >= target && assignments.every((assignment) => assignment.production_done);
    revised.item_status = revised.production_done ? 'PRODUCED' : completed > 0 ? 'IN_PRODUCTION' : 'PENDING';
    po.total_assigned_cartons = Math.max(0, (po.total_assigned_cartons ?? 0) +
      completedMixedCartons(groups, minimum + distributed) - oldAssignedCartons);
    po.total_completed_cartons = po.items.reduce((sum, item) => sum + (item.completed_cartons ?? 0), 0);
    po.markModified('items');
  }

  async updatePurchaseOrder(
    tenantId: string,
    poId: string,
    dto: UpdatePurchaseOrderDto,
    userId: string,
    draftWorkflow = false,
    department = 'Sales',
  ) {
    const po = await this.findOnePurchaseOrder(tenantId, poId);
    const previousItems = po.items ?? [];
    const previouslyUsedStock = previousItems.some((item) => stockPacketsForItem(item) > 0);
    if (po.status !== PurchaseOrderStatus.DRAFT && dto.status === PurchaseOrderStatus.DRAFT) {
      const includesOtherChanges = Object.entries(dto).some(([key, value]) =>
        key !== 'status' && value !== undefined,
      );
      if (draftWorkflow && includesOtherChanges) {
        throw new BadRequestException('Move the purchase order to draft before editing it.');
      }
      if (!includesOtherChanges) {
        const previousStatus = po.status;
        if (previousStatus === PurchaseOrderStatus.CANCELLED) {
          // Cancellation already returned these reservations to stock.
          for (const item of previousItems) item.stock_allocations = [];
        }
        po.status = PurchaseOrderStatus.DRAFT;
        po.activity.push({
          user_id: userId,
          department,
          action: movedToDraftAction,
          detail: `${previousStatus} → ${po.status}`,
          at: new Date(),
        });
        await po.save();
        return po;
      }
    }
    if (po.status !== PurchaseOrderStatus.DRAFT && previouslyUsedStock &&
        dto.status === PurchaseOrderStatus.DRAFT) {
      throw new BadRequestException('An order using store room stock cannot return to draft after release.');
    }
    if (po.status === PurchaseOrderStatus.CANCELLED && previouslyUsedStock &&
        dto.status !== undefined && dto.status !== po.status) {
      throw new BadRequestException('A cancelled order with stock allocations cannot be reopened.');
    }
    if (dto.status === PurchaseOrderStatus.CANCELLED && previouslyUsedStock &&
        previousItems.some((item) => item.packed_cartons > 0 || item.shipped_cartons > 0)) {
      throw new BadRequestException('An order using store room stock cannot be cancelled after packing starts.');
    }


    if (draftWorkflow && dto.status !== undefined && dto.status !== po.status &&
        (po.status !== PurchaseOrderStatus.DRAFT || dto.status !== PurchaseOrderStatus.CONFIRMED)) {
      throw new BadRequestException(`${department} can only confirm a draft purchase order`);
    }

    if (dto.po_number && dto.po_number.trim().toUpperCase() !== po.po_number) {
      const normalized = dto.po_number.trim().toUpperCase();
      const existing = await this.poModel.findOne({
        tenant_id: tenantId,
        po_number: normalized,
        po_id: { $ne: poId },
      });
      if (existing) {
        throw new ConflictException(
          `Purchase Order number '${normalized}' is already in use`,
        );
      }
      po.po_number = normalized;
    }

    if (dto.po_date !== undefined) {
      const d = new Date(dto.po_date);
      if (!isNaN(d.getTime())) po.po_date = d;
    }

    if (dto.expected_shipping_date !== undefined) {
      if (dto.expected_shipping_date) {
        const d = new Date(dto.expected_shipping_date);
        po.expected_shipping_date = !isNaN(d.getTime()) ? d : null;
      } else {
        po.expected_shipping_date = null;
      }
    }

    if (dto.customer_id !== undefined) po.customer_id = dto.customer_id;
    if (dto.customer_name !== undefined) po.customer_name = dto.customer_name.trim();
    if (dto.customer_address !== undefined) po.customer_address = dto.customer_address.trim();
    if (dto.customer_contact !== undefined) po.customer_contact = dto.customer_contact.trim();
    const previousStatus = po.status;
    if (dto.status !== undefined) po.status = dto.status;
    if (dto.notes !== undefined) po.notes = dto.notes.trim();

    const revisedSplitIds = new Set<string>();
    const previousAssignedCartons = po.total_assigned_cartons;
    if (dto.items !== undefined) {
      po.items = dto.items.map((it) => {
        const perCarton = Number(it.packet_per_carton) || 0;
        const cartons = Number(it.cartons) || 0;
        const qtyPerPacket =
          it.quantity_per_packet !== undefined && Number(it.quantity_per_packet) >= 0
            ? Number(it.quantity_per_packet)
            : 1;

        const existingItem = po.items.find((p) => p.item_id === it.item_id);

        const splits = it.carton_splits ?? existingItem?.carton_splits ?? [];
        const previousSplits = existingItem?.carton_splits ?? [];
        const splitChanged = JSON.stringify(splits.map((group) => [group.cartons, group.packets_per_carton])) !==
          JSON.stringify(previousSplits.map((group) => [group.cartons, group.packets_per_carton]));
        const released = previousStatus !== PurchaseOrderStatus.DRAFT ||
          po.activity.some((event) => event.action === movedToDraftAction);
        if ((splits.length || previousSplits.length) &&
            (splitChanged || existingItem?.cartons !== cartons || existingItem?.packet_per_carton !== perCarton)) {
          const closed = ![PurchaseOrderStatus.DRAFT, PurchaseOrderStatus.CONFIRMED,
            PurchaseOrderStatus.IN_PRODUCTION].includes(previousStatus);
          const hasProgress = existingItem && (existingItem.qa_checked_at || existingItem.qc_passed ||
            existingItem.packed_cartons > 0 || existingItem.shipped_cartons > 0 ||
            existingItem.packed_packets_by_carton?.some((count) => count > 0));
          if (closed || hasProgress) {
            throw new BadRequestException('Split quantities cannot change after work on this item has been recorded or the order is closed.');
          }
          if (released && existingItem) revisedSplitIds.add(it.item_id);
        }
        const totalPackets = this.orderedPackets({ cartons, packet_per_carton: perCarton, carton_splits: splits }, it.total_packets);
        const stock = it.stock_allocations ?? existingItem?.stock_allocations ?? [];
        if ((previousStatus !== PurchaseOrderStatus.DRAFT ||
            existingItem?.packed_cartons > 0 || existingItem?.shipped_cartons > 0 ||
            (released && previousSplits.length > 0)) &&
            (stock.length > 0 || existingItem?.stock_allocations?.length) &&
            (JSON.stringify(stock.map(({ store_room_id, packets }) => [store_room_id, packets])) !==
              JSON.stringify((existingItem?.stock_allocations ?? []).map(({ store_room_id, packets }) => [store_room_id, packets])) ||
              existingItem?.packet_per_carton !== perCarton || existingItem?.cartons !== cartons || splitChanged)) {
          throw new BadRequestException('Store room allocations and quantities are fixed after an order is released.');
        }

        return {
          item_id: it.item_id,
          stock_allocations: stock,
          carton_splits: splits,
          item_name: it.item_name.trim(),
          specification: it.specification?.trim() || '',
          packet_per_carton: perCarton,
          cartons: cartons,
          total_packets: totalPackets,
          quantity_per_packet: qtyPerPacket,
          unit: it.unit || '',
          completed_cartons: existingItem?.completed_cartons || 0,
          production_done: existingItem?.production_done === true && cartons > 0 &&
            existingItem.completed_cartons >= productionCartonsForItem({
              cartons, packet_per_carton: perCarton, stock_allocations: stock, carton_splits: splits,
            }),
          qa_user_id: existingItem?.qa_user_id,
          qa_target_date: existingItem?.qa_target_date,
          qa_checked_at: existingItem?.qa_checked_at,
          qa_note: existingItem?.qa_note,
          qa_completion_history: existingItem?.qa_completion_history,
          packing_assignment: existingItem?.packing_assignment,
          export_assignment: existingItem?.export_assignment,
          qc_passed: existingItem?.qc_passed || false,
          packed_cartons: existingItem?.packed_cartons || 0,
          packed_packets_by_carton: existingItem?.packed_packets_by_carton,
          shipped_cartons: existingItem?.shipped_cartons || 0,
          item_status: existingItem?.item_status || 'PENDING',
        };
      });

      if ((previousStatus !== PurchaseOrderStatus.DRAFT ||
          po.activity.some((event) => event.action === movedToDraftAction)) &&
          previousItems.some((item) => item.carton_splits?.length &&
            !po.items.some((next) => next.item_id === item.item_id))) {
        throw new BadRequestException('Mixed carton lines cannot be removed after the order has been released.');
      }

      if (previousItems.some((item) => stockPacketsForItem(item) > 0 &&
          (previousStatus !== PurchaseOrderStatus.DRAFT || item.packed_cartons > 0 || item.shipped_cartons > 0) &&
          !po.items.some((next) => next.item_id === item.item_id))) {
        throw new BadRequestException('Items using store room stock cannot be removed after an order is released.');
      }

      po.total_cartons = po.items.reduce(
        (sum, it) => sum + (it.cartons || 0),
        0,
      );
      po.total_packets = po.items.reduce(
        (sum, it) => sum + (it.total_packets || 0),
        0,
      );
      po.total_items_count = po.items.length;
    }

    po.activity.push({
      user_id: userId,
      department,
      action: 'Updated purchase order',
      detail: previousStatus === po.status ? '' : `${previousStatus} → ${po.status}`,
      at: new Date(),
    });
    await this.saveWithStock(
      tenantId,
      previousStatus === PurchaseOrderStatus.CANCELLED ? [] : previousItems,
      po.status === PurchaseOrderStatus.CANCELLED ? [] : po.items,
      async (session) => {
        if (revisedSplitIds.size) po.total_assigned_cartons = previousAssignedCartons;
        for (const itemId of revisedSplitIds) {
          await this.reviseSupervisorTargets(po,
            previousItems.find((item) => item.item_id === itemId)!,
            po.items.find((item) => item.item_id === itemId)!, session);
        }
        await po.save({ session });
      },
      revisedSplitIds.size > 0,
    );
    return po;
  }

  async updateItemProduction(
    tenantId: string,
    poId: string,
    itemId: string,
    completedCartons: number,
    itemStatus?: string,
    confirmedOnly = false,
  ) {
    const po = await this.findOnePurchaseOrder(tenantId, poId, confirmedOnly);
    const item = po.items.find((it) => it.item_id === itemId);
    if (!item) {
      throw new NotFoundException(
        `Item "${itemId}" not found in PO "${po.po_number}"`,
      );
    }

    if (item.production_done) {
      throw new BadRequestException('Production is already marked done for this item');
    }

    const target = productionCartonsForItem(item);
    if (stockPacketsForItem(item) > 0 && completedCartons > target) {
      throw new BadRequestException('Completed cartons cannot exceed the remaining production quantity.');
    }
    item.completed_cartons = Math.max(0, completedCartons);
    if (itemStatus) {
      item.item_status = itemStatus;
    } else {
      if (item.completed_cartons >= target) {
        item.item_status = 'PRODUCED';
      } else if (item.completed_cartons > 0) {
        item.item_status = 'IN_PRODUCTION';
      } else {
        item.item_status = 'PENDING';
      }
    }

    po.total_completed_cartons = po.items.reduce(
      (sum, it) => sum + (it.completed_cartons || 0),
      0,
    );

    // If any item is in production, transition PO status if currently CONFIRMED or DRAFT
    if (
      po.total_completed_cartons > 0 &&
      (po.status === PurchaseOrderStatus.CONFIRMED ||
        po.status === PurchaseOrderStatus.DRAFT)
    ) {
      po.status = PurchaseOrderStatus.IN_PRODUCTION;
    }

    po.markModified('items');
    await po.save();
    return { success: true, item, po };
  }

  async updateItemPacking(
    tenantId: string,
    poId: string,
    itemId: string,
    packedCartons: number,
    userId: string,
    isAdministrator = false,
    markPacked?: boolean,
    packedPackets?: number[],
  ) {
    const po = await this.findOnePurchaseOrder(tenantId, poId, true);
    const item = po.items.find((it) => it.item_id === itemId);
    if (!item) {
      throw new NotFoundException(`Item "${itemId}" not found in PO "${po.po_number}"`);
    }

    if (!isAdministrator && item.packing_assignment?.user_id !== userId) {
      throw new ForbiddenException('This item is not assigned to you for packing');
    }

    if (![PurchaseOrderStatus.CONFIRMED, PurchaseOrderStatus.IN_PRODUCTION].includes(po.status)) {
      throw new BadRequestException('This order is closed for packing');
    }
    if (!Number.isInteger(packedCartons) || packedCartons < 0 ||
        packedCartons > item.cartons || packedCartons < item.shipped_cartons) {
      throw new BadRequestException('Packed cartons must be between shipped and ordered cartons');
    }
    const finalize = markPacked ?? (item.cartons > 0 && packedCartons === item.cartons);
    const alreadyDone = isItemPackingDone(item);
    let packetCountsChanged = false;
    if (item.carton_splits?.length) {
      const capacities = orderedCartonGroups(item).flatMap((group) =>
        Array<number>(group.cartons).fill(group.packets_per_carton));
      const previous = packedPacketCounts(item);
      if (packedPackets === undefined) {
        if (packedCartons !== item.packed_cartons) {
          throw new BadRequestException('Update split cartons using their packet counts');
        }
      } else {
        if (!Array.isArray(packedPackets) || packedPackets.length !== capacities.length ||
            packedPackets.some((count, index) => !Number.isInteger(count) || count < 0 || count > capacities[index]) ||
            packedPackets.filter((count, index) => count === capacities[index]).length !== packedCartons) {
          throw new BadRequestException('Enter a valid packet count for each ordered carton');
        }
        packetCountsChanged = packedPackets.some((count, index) => count !== previous[index]);
        if (packetCountsChanged && (item.shipped_cartons > 0 || (!isAdministrator && alreadyDone))) {
          throw new BadRequestException('Packing is already closed for this item');
        }
        if (packedPackets.reduce((sum, count) => sum + count, 0) >
            previous.reduce((sum, count) => sum + count, 0)) {
          const assignments = await this.assignmentModel.find({
            tenant_id: tenantId, po_id: poId, item_id: itemId, status: { $ne: 'CANCELLED' },
          }).lean();
          if (packedPackets.reduce((sum, count) => sum + count, 0) > availablePackingPackets(item, assignments)) {
            throw new BadRequestException('Packed packets exceed available production and stock');
          }
        }
      }
    } else {
      if (packedPackets !== undefined) {
        throw new BadRequestException('Per-carton packet counts require split cartons');
      }
      const readyCartons = item.cartons - productionCartonsForItem(item) + (item.completed_cartons ?? 0);
      if (packedCartons > Math.max(item.packed_cartons ?? 0, readyCartons)) {
        throw new BadRequestException('Packed cartons exceed available production and stock');
      }
    }
    if (finalize && (item.cartons <= 0 || packedCartons !== item.cartons)) {
      throw new BadRequestException('Pack all ordered cartons before marking the item packed');
    }
    if (!isAdministrator && alreadyDone && item.packed_cartons !== packedCartons) {
      throw new BadRequestException('Packing is already marked done for this item');
    }
    if (!packetCountsChanged && item.packed_cartons === packedCartons && (!finalize || alreadyDone)) {
      return { success: true };
    }
    if (finalize && !item.qa_checked_at) {
      throw new BadRequestException('Waiting for QA to be marked done');
    }
    if (packetCountsChanged) item.packed_packets_by_carton = packedPackets;
    item.packed_cartons = packedCartons;
    if (item.qa_checked_at && !['PARTIALLY_SHIPPED', 'SHIPPED'].includes(item.item_status)) {
      item.item_status = finalize ? 'PACKED' : packedCartons > 0 ? 'PACKING' : 'QC_APPROVED';
    }

    po.total_packed_cartons = po.items.reduce(
      (sum, it) => sum + (it.packed_cartons || 0),
      0,
    );

    po.activity.push({
      user_id: userId, department: 'Packing', action: finalize ? 'Marked item packed' : 'Updated packed cartons',
      detail: `${item.item_name}: ${packedCartons} / ${item.cartons} cartons`, at: new Date(),
    });
    await po.save();
    return { success: true, item, po };
  }

  async updateItemShipping(
    tenantId: string,
    poId: string,
    itemId: string,
    shippedCartons: number,
    itemStatus: string | undefined,
    userId: string,
    isAdministrator = false,
  ) {
    const po = await this.findOnePurchaseOrder(tenantId, poId);
    const item = po.items.find((it) => it.item_id === itemId);
    if (!item) {
      throw new NotFoundException(`Item "${itemId}" not found in PO "${po.po_number}"`);
    }

    if (!isAdministrator) {
      if (item.export_assignment?.user_id !== userId) {
        throw new ForbiddenException('This item is not assigned to you for export');
      }
      if (item.cartons <= 0 || shippedCartons !== item.cartons ||
          !isItemPackingDone(item) ||
          (itemStatus !== undefined && itemStatus !== 'SHIPPED')) {
        throw new BadRequestException('The item must be marked packed before marking it shipped');
      }
      if (item.shipped_cartons === item.cartons && item.item_status === 'SHIPPED') {
        return { success: true, item, po };
      }
      if (![PurchaseOrderStatus.CONFIRMED, PurchaseOrderStatus.IN_PRODUCTION].includes(po.status)) {
        throw new BadRequestException('This order is closed for shipping');
      }
    }

    item.shipped_cartons = Math.max(0, shippedCartons);
    if (itemStatus) {
      item.item_status = itemStatus;
    } else {
      item.item_status =
        item.shipped_cartons >= item.cartons ? 'SHIPPED' : 'PARTIALLY_SHIPPED';
    }

    po.total_shipped_cartons = po.items.reduce(
      (sum, it) => sum + (it.shipped_cartons || 0),
      0,
    );

    // If all items are shipped, transition entire PO status to SHIPPED
    const allShipped = po.items.every(
      (it) => (it.shipped_cartons || 0) >= (it.cartons || 0) && it.cartons > 0,
    );
    if (allShipped && po.items.length > 0) {
      po.status = PurchaseOrderStatus.SHIPPED;
    }

    po.activity.push({
      user_id: userId, department: 'Export', action: 'Updated shipped cartons',
      detail: `${item.item_name}: ${shippedCartons} / ${item.cartons} cartons`, at: new Date(),
    });
    await po.save();
    return { success: true, item, po };
  }

  async removePurchaseOrder(tenantId: string, poId: string) {
    const po = await this.findOnePurchaseOrder(tenantId, poId);
    if (po.status !== PurchaseOrderStatus.DRAFT) {
      throw new ConflictException('Move the purchase order to draft before deleting it.');
    }
    const allocations = (po.items ?? []).filter((item) =>
      !item.packed_cartons && !item.shipped_cartons,
    );
    const scope = { tenant_id: tenantId, po_id: poId };
    await this.saveWithStock(tenantId, allocations, [], async (session) => {
      const result = await this.poModel.deleteOne(
        { ...scope, status: PurchaseOrderStatus.DRAFT, __v: po.get('__v') },
        { session },
      );
      if (result.deletedCount === 0) {
        throw new ConflictException('The order has changed. Refresh and retry.');
      }

      await this.assignmentModel.deleteMany(scope, { session });
      await this.qcReportModel.deleteMany(scope, { session });
    }, true);
    return { success: true, message: `Purchase order ${po.po_number} deleted` };
  }
}

