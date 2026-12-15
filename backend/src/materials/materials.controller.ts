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
  @Roles('admin', 'super_admin')
  deleteCatalogItem(@Param('id') id: string) {
    return this.materialsService.deleteCatalogItem(id);
  }

  @Post('catalog/seed')
  @Roles('admin', 'super_admin', 'site_manager')
  seedCatalog() {
    return this.materialsService.seedCatalog();
  }
}
