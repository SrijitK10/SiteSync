import {
  Controller,
  Get,
  Post,
  Patch,
  Delete,
  Body,
  Param,
  Query,
  Request,
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { FileInterceptor } from '@nestjs/platform-express';
import type { Response } from 'express';
import { MaterialsService } from './materials.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';

@Controller('materials')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class MaterialsController {
  constructor(private readonly materialsService: MaterialsService) {}

  // ── AI Material Agent Matcher ──

  @Post('ai-match')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  aiMatchMaterial(
    @Body() body: { text: string; projectId?: string; category?: string; unit?: string },
  ) {
    return this.materialsService.aiMatchMaterial(body.text, body.projectId, body.category, body.unit);
  }

  // ── Requests ──

  @Post('requests')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  createRequest(@Request() req: any, @Body() body: any) {
    return this.materialsService.createRequest(body, {
      id: req.user?.id,
      name: req.user?.name,
      role: req.user?.role,
    });
  }

  @Get('requests')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAllRequests(
    @Query('projectId') projectId?: string,
    @Query('status') status?: string,
    @Query('taskId') taskId?: string,
    @Query('requestedBy') requestedBy?: string,
  ) {
    return this.materialsService.findAllRequests(projectId, status, taskId, requestedBy);
  }

  @Get('requests/:id/po-pdf')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async getPoPdf(
    @Param('id') id: string,
    @Res() res: Response,
  ) {
    const buffer = await this.materialsService.getPoPdf(id);
    res.setHeader('Content-Type', 'application/pdf');
    res.setHeader('Content-Disposition', `inline; filename="PO-${id}.pdf"`);
    return res.send(buffer);
  }

  @Get('requests/:id')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findOneRequest(@Param('id') id: string) {
    return this.materialsService.findOneRequest(id);
  }

  @Patch('requests/:id/status')
  @Roles('admin', 'super_admin', 'site_manager')
  updateRequestStatus(
    @Request() req: any,
    @Param('id') id: string,
    @Body() body: { status: string; notes?: string },
  ) {
    return this.materialsService.updateRequestStatus(
      id,
      body.status,
      {
        id: req.user?.id,
        name: req.user?.name,
        role: req.user?.role,
      },
      body.notes,
    );
  }

  @Post('requests/:id/deliver')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  @UseInterceptors(FileInterceptor('file'))
  markDelivered(
    @Request() req: any,
    @Param('id') id: string,
    @UploadedFile() file: any,
    @Body() body: any,
  ) {
    return this.materialsService.markDelivered(
      id,
      {
        receipt_url: body.receipt_url || body.receiptUrl,
        receipt_note: body.receipt_note || body.receiptNote,
        file,
      },
      {
        id: req.user?.id,
        name: req.user?.name,
        role: req.user?.role,
      },
    );
  }

  @Patch('requests/:id/deliver')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  @UseInterceptors(FileInterceptor('file'))
  markDeliveredPatch(
    @Request() req: any,
    @Param('id') id: string,
    @UploadedFile() file: any,
    @Body() body: any,
  ) {
    return this.materialsService.markDelivered(
      id,
      {
        receipt_url: body.receipt_url || body.receiptUrl,
        receipt_note: body.receipt_note || body.receiptNote,
        file,
      },
      {
        id: req.user?.id,
        name: req.user?.name,
        role: req.user?.role,
      },
    );
  }

  @Get('requests/:id/receipt-file')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async getReceiptFile(
    @Param('id') id: string,
    @Res() res: Response,
  ) {
    const file = await this.materialsService.getReceiptFile(id);
    res.setHeader('Content-Type', file.mimeType || 'image/jpeg');
    res.setHeader('Content-Disposition', `inline; filename="receipt-${id}.jpg"`);
    return res.send(file.data);
  }

  @Delete('requests/:id')
  @Roles('admin', 'super_admin')
  deleteRequest(@Param('id') id: string) {
    return this.materialsService.deleteRequest(id);
  }

  // ── Vendors ──

  @Get('vendors')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAllVendors(@Query('category') category?: string) {
    return this.materialsService.findAllVendors(category);
  }

  @Post('vendors')
  @Roles('admin', 'super_admin', 'site_manager')
  createVendor(@Body() body: any) {
    return this.materialsService.createVendor(body);
  }

  @Patch('vendors/:id')
  @Roles('admin', 'super_admin', 'site_manager')
  updateVendor(@Param('id') id: string, @Body() body: any) {
    return this.materialsService.updateVendor(id, body);
  }

  @Delete('vendors/:id')
  @Roles('admin', 'super_admin')
  deleteVendor(@Param('id') id: string) {
    return this.materialsService.deleteVendor(id);
  }

  @Post('vendors/seed')
  @Roles('admin', 'super_admin', 'site_manager')
  seedVendors() {
    return this.materialsService.seedStandardVendors();
  }

  // ── Catalog ──

  @Get('catalog')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAllCatalog(
    @Query('category') category?: string,
    @Query('query') query?: string,
  ) {
    return this.materialsService.findAllCatalog(category, query);
  }

  @Post('catalog')
  @Roles('admin', 'super_admin', 'site_manager')
  createCatalogItem(@Body() body: any) {
    return this.materialsService.createCatalogItem(body);
  }

  @Patch('catalog/:id')
  @Roles('admin', 'super_admin')
  updateCatalogItem(@Param('id') id: string, @Body() body: any) {
    return this.materialsService.updateCatalogItem(id, body);
  }

  @Delete('catalog/:id')
  @Roles('super_admin')
  deleteCatalogItem(@Param('id') id: string) {
    return this.materialsService.deleteCatalogItem(id);
  }

  @Post('catalog/seed')
  @Roles('admin', 'super_admin', 'site_manager')
  seedCatalog() {
    return this.materialsService.seedCatalog();
  }

  // ── Site Inventory & Transactions ──

  @Get('inventory/global-overview')
  @Roles('admin', 'super_admin')
  getGlobalInventoryOverview() {
    return this.materialsService.getGlobalInventoryOverview();
  }

  @Get('inventory')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  getSiteInventory(@Query('projectId') projectId: string) {
    return this.materialsService.getSiteInventory(projectId);
  }

  @Patch('inventory/:id/threshold')
  @Roles('admin', 'super_admin', 'site_manager')
  updateInventoryThreshold(
    @Param('id') id: string,
    @Body('threshold') threshold: number,
  ) {
    return this.materialsService.updateInventoryThreshold(id, threshold);
  }

  @Post('inventory/adjust')
  @Roles('admin', 'super_admin', 'site_manager')
  adjustSiteInventory(
    @Request() req: any,
    @Body()
    body: {
      projectId: string;
      materialSkuId: string;
      currentQty?: number;
      lowStockThreshold?: number;
    },
  ) {
    return this.materialsService.adjustSiteInventory(body, {
      id: req.user?.id,
      name: req.user?.name,
    });
  }

  @Post('inventory/receive')
  @Roles('admin', 'super_admin', 'site_manager')
  receiveDelivery(@Request() req: any, @Body() body: any) {
    return this.materialsService.receiveDelivery(body, {
      id: req.user?.id,
      name: req.user?.name,
    });
  }

  @Post('inventory/consume')
  @Roles('admin', 'super_admin', 'site_manager')
  logConsumption(@Request() req: any, @Body() body: any) {
    return this.materialsService.logConsumption(body, {
      id: req.user?.id,
      name: req.user?.name,
    });
  }

  @Get('inventory/transactions')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  getInventoryTransactions(
    @Query('projectId') projectId?: string,
    @Query('materialSkuId') materialSkuId?: string,
    @Query('taskId') taskId?: string,
  ) {
    return this.materialsService.getInventoryTransactions(
      projectId,
      materialSkuId,
      taskId,
    );
  }

  // ── Inter-Site Transfers ──

  @Get('transfers')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAllTransfers(
    @Query('projectId') projectId?: string,
    @Query('status') status?: string,
  ) {
    return this.materialsService.findAllTransfers(projectId, status);
  }

  @Post('transfers')
  @Roles('admin', 'super_admin', 'site_manager')
  transferStock(@Request() req: any, @Body() body: any) {
    return this.materialsService.transferStock(body, {
      id: req.user?.id,
      name: req.user?.name,
    });
  }

  @Patch('transfers/:id/confirm-receipt')
  @Roles('admin', 'super_admin', 'site_manager')
  confirmTransferReceipt(
    @Request() req: any,
    @Param('id') id: string,
    @Body('client_sync_id') clientSyncId?: string,
  ) {
    return this.materialsService.confirmTransferReceipt(
      id,
      {
        id: req.user?.id,
        name: req.user?.name,
      },
      clientSyncId,
    );
  }

  // ── Invoice Vault ──

  @Get('invoices')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAllInvoices(
    @Query('projectId') projectId?: string,
    @Query('paymentStatus') paymentStatus?: string,
  ) {
    return this.materialsService.findAllInvoices(projectId, paymentStatus);
  }

  @Patch('invoices/:id/payment-status')
  @Roles('admin', 'super_admin', 'site_manager')
  updateInvoicePaymentStatus(
    @Param('id') id: string,
    @Body('payment_status') paymentStatus: string,
  ) {
    return this.materialsService.updateInvoicePaymentStatus(id, paymentStatus);
  }

  // ── Agent 2: OCR Re-Check Endpoint ──

  @Post('invoices/:id/ocr')
  @Roles('admin', 'super_admin', 'site_manager')
  verifyInvoiceOcr(@Param('id') id: string) {
    return this.materialsService.verifyInvoiceOcr(id);
  }

  // ── Agent 4: 1-Tap Stock Arbitrage Transfer ──

  @Post('requests/:id/arbitrage-transfer')
  @Roles('admin', 'super_admin', 'site_manager')
  executeArbitrageTransfer(@Param('id') id: string, @Request() req: any) {
    return this.materialsService.executeArbitrageTransfer(id, {
      id: req.user?.id,
      name: req.user?.name,
    });
  }
}
