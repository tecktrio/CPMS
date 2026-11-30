import {
  Controller,
  Get,
  Post,
  Put,
  Delete,
  Param,
  Body,
  UseGuards,
} from '@nestjs/common';
import {
  ApiTags,
  ApiOperation,
  ApiResponse,
  ApiBearerAuth,
  ApiHeader,
} from '@nestjs/swagger';
import { StoreRoomsService } from './store-rooms.service';
import { CreateStoreRoomDto } from './dtos/create-store-room.dto';
import { MoveStoreRoomItemDto, UpdateStoreRoomDto, StoreRoomItemDto } from './dtos/update-store-room.dto';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard';
import { TenantGuard } from '../../common/guards/tenant.guard';
import { PermissionsGuard } from '../../common/guards/permissions.guard';
import {
  RequirePermissions,
  RequireAnyPermissions,
} from '../../common/decorators/require-permissions.decorator';
import { CurrentTenant } from '../../common/decorators/current-tenant.decorator';

@ApiTags('Store Rooms (Cold Storage)')
@ApiBearerAuth('jwt-auth')
@ApiHeader({
  name: 'X-Tenant-ID',
  description: 'Active tenant UUID',
  required: true,
})
@Controller('store-rooms')
@UseGuards(JwtAuthGuard, TenantGuard, PermissionsGuard)
export class StoreRoomsController {
  constructor(private readonly storeRoomsService: StoreRoomsService) {}

  @Post()
  @RequirePermissions('permission.storeroom.create')
  @ApiOperation({
    summary: 'Create store room / cold room',
    description: 'Creates a cold storage room. Enforces unique room_code per tenant. Requires permission.storeroom.create.',
  })
  @ApiResponse({ status: 201, description: 'Store room created' })
  @ApiResponse({ status: 403, description: 'Forbidden - Missing required permission' })
  @ApiResponse({ status: 409, description: 'Room code already exists in tenant' })
  async create(
    @CurrentTenant() tenantId: string,
    @Body() dto: CreateStoreRoomDto,
  ) {
    return this.storeRoomsService.create(tenantId, dto);
  }

  @Get()
  @RequireAnyPermissions(
    'permission.po.create',
    'permission.po.update',
    'permission.storeroom.read',
    'permission.storeroom.create',
    'permission.storeroom.update',
    'permission.storeroom.delete',
  )
  @ApiOperation({
    summary: 'List all store rooms',
    description: 'Returns live stock by active store room for users with store room access or purchase order editing permissions.',
  })
  @ApiResponse({ status: 200, description: 'List of cold rooms with capacity stats' })
  @ApiResponse({ status: 403, description: 'Forbidden - Missing required permission' })
  async findAll(@CurrentTenant() tenantId: string) {
    return this.storeRoomsService.findAll(tenantId);
  }

  @Get(':id')
  @RequireAnyPermissions(
    'permission.storeroom.read',
    'permission.storeroom.create',
    'permission.storeroom.update',
    'permission.storeroom.delete',
  )
  @ApiOperation({
    summary: 'Get store room details',
    description: 'Returns details and active inventory batch count for a specific cold room. Requires permission.storeroom.read.',
  })
  @ApiResponse({ status: 200, description: 'Store room details' })
  @ApiResponse({ status: 403, description: 'Forbidden - Missing required permission' })
  @ApiResponse({ status: 404, description: 'Store room not found' })
  async findOne(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
  ) {
    return this.storeRoomsService.findOne(tenantId, storeRoomId);
  }

  @Put(':id')
  @RequirePermissions('permission.storeroom.manage')
  @ApiOperation({
    summary: 'Update store room',
    description: 'Updates room properties. Capacity cannot be reduced below current allocated stock. Requires permission.storeroom.update.',
  })
  @ApiResponse({ status: 200, description: 'Store room updated' })
  @ApiResponse({ status: 400, description: 'Capacity underflow error' })
  @ApiResponse({ status: 403, description: 'Forbidden - Missing required permission' })
  async update(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
    @Body() dto: UpdateStoreRoomDto,
  ) {
    return this.storeRoomsService.update(tenantId, storeRoomId, dto);
  }

  @Post(':id/items')
  @RequirePermissions('permission.storeroom.update')
  @ApiOperation({
    summary: 'Add item to store room',
    description: 'Assigns an item from catalog into this store room.',
  })
  async addItem(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
    @Body() dto: StoreRoomItemDto,
  ) {
    return this.storeRoomsService.addItem(
      tenantId,
      storeRoomId,
      dto.item_id,
      dto.division,
      dto.quantity,
      dto.min_count,
      dto.division_id,
    );
  }

  @Put(':id/items/:itemId/quantity')
  @RequirePermissions('permission.storeroom.update')
  @ApiOperation({
    summary: 'Update item quantity in store room',
    description: 'Adjusts the stored quantity of an item within this store room.',
  })
  async updateItemQuantity(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
    @Param('itemId') itemId: string,
    @Body('quantity') quantity: number,
    @Body('division') division?: string,
    @Body('min_count') minCount?: number,
    @Body('division_id') divisionId?: string,
  ) {
    return this.storeRoomsService.updateItemQuantity(
      tenantId,
      storeRoomId,
      itemId,
      quantity,
      division,
      minCount,
      divisionId,
    );
  }

  @Put(':id/items/:itemId/division')
  @RequirePermissions('permission.storeroom.update')
  async moveItem(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
    @Param('itemId') itemId: string,
    @Body() dto: MoveStoreRoomItemDto,
  ) {
    return this.storeRoomsService.moveItem(
      tenantId,
      storeRoomId,
      itemId,
      dto.source_division_id ?? '',
      dto.source_division ?? '',
      dto.division_id,
    );
  }

  @Delete(':id/items/:itemId')
  @RequirePermissions('permission.storeroom.update')
  @ApiOperation({
    summary: 'Remove item from store room',
    description: 'Removes an item assignment from this store room.',
  })
  async removeItem(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
    @Param('itemId') itemId: string,
  ) {
    return this.storeRoomsService.removeItem(tenantId, storeRoomId, itemId);
  }

  @Delete(':id')
  @RequirePermissions('permission.storeroom.delete')
  @ApiOperation({
    summary: 'Deactivate store room',
    description: 'Deactivates the room and removes it from active lists. Blocks if stock or active inventory batches are present.',
  })
  @ApiResponse({ status: 200, description: 'Store room deactivated' })
  @ApiResponse({ status: 400, description: 'Stock or active batches present inside room' })
  @ApiResponse({ status: 403, description: 'Forbidden - Missing required permission' })
  async remove(
    @CurrentTenant() tenantId: string,
    @Param('id') storeRoomId: string,
  ) {
    return this.storeRoomsService.remove(tenantId, storeRoomId);
  }
}
