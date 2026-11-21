import { Injectable, Logger, NotFoundException, ForbiddenException, BadRequestException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { randomUUID } from 'crypto';
import {
  MaterialRequest,
  MaterialRequestDocument,
  MaterialRequestStatus,
  MaterialRequestUrgency,
} from './entities/material-request.entity';
import { Vendor, VendorDocument } from './entities/vendor.entity';
import { MaterialCatalog, MaterialCatalogDocument } from './entities/material-catalog.entity';
import { SiteInventory, SiteInventoryDocument } from './entities/site-inventory.entity';
import {
  InventoryTransaction,
  InventoryTransactionDocument,
  InventoryTransactionType,
} from './entities/inventory-transaction.entity';
import {
  MaterialInvoice,
  MaterialInvoiceDocument,
  InvoiceOcrStatus,
  InvoicePaymentStatus,
} from './entities/material-invoice.entity';
import {
  MaterialTransfer,
  MaterialTransferDocument,
  TransferStatus,
} from './entities/material-transfer.entity';
import { PoPdfService } from './po-pdf.service';
import { Project, ProjectDocument } from '../projects/entities/project.entity';
import { Flat, FlatDocument } from '../flats/entities/flat.entity';
import { User, UserDocument } from '../users/entities/user.entity';
import { Task, TaskDocument } from '../tasks/entities/task.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { buildIdFilter, buildIdsFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

@Injectable()
export class MaterialsService {
  private readonly logger = new Logger(MaterialsService.name);

  constructor(
    @InjectModel(MaterialRequest.name)
    private requestsRepo: Model<MaterialRequestDocument>,
    @InjectModel(Vendor.name)
    private vendorsRepo: Model<VendorDocument>,
    @InjectModel(MaterialCatalog.name)
    private catalogRepo: Model<MaterialCatalogDocument>,
    @InjectModel(SiteInventory.name)
    private siteInventoryRepo: Model<SiteInventoryDocument>,
    @InjectModel(InventoryTransaction.name)
    private inventoryTransactionsRepo: Model<InventoryTransactionDocument>,
    @InjectModel(MaterialInvoice.name)
    private invoicesRepo: Model<MaterialInvoiceDocument>,
    @InjectModel(MaterialTransfer.name)
    private transfersRepo: Model<MaterialTransferDocument>,
    @InjectModel(Project.name)
    private projectsRepo: Model<ProjectDocument>,
    @InjectModel(Flat.name)
    private flatsRepo: Model<FlatDocument>,
    @InjectModel(User.name)
    private usersRepo: Model<UserDocument>,
    @InjectModel(Task.name)
    private tasksRepo: Model<TaskDocument>,
    private readonly notificationsService: NotificationsService,
    private readonly poPdfService: PoPdfService,
  ) {}

  private async populateRequests(requests: any[]): Promise<any[]> {
    if (!requests || !requests.length) return [];

    const projectIds = new Set<string>();
    const flatIds = new Set<string>();
    const taskIds = new Set<string>();
    const userIds = new Set<string>();

    for (const r of requests) {
      if (r.project_id) projectIds.add(r.project_id);
      if (r.flat_id) flatIds.add(r.flat_id);
      if (r.task_id) taskIds.add(r.task_id);
      if (r.requested_by) userIds.add(r.requested_by);
      if (r.approved_by) userIds.add(r.approved_by);
      if (r.delivered_by) userIds.add(r.delivered_by);
    }

    const [projects, flats, tasks, users] = await Promise.all([
      projectIds.size > 0
        ? this.projectsRepo.find(buildIdsFilter(Array.from(projectIds))).select('id name location').lean().exec()
        : [],
      flatIds.size > 0
        ? this.flatsRepo.find(buildIdsFilter(Array.from(flatIds))).select('id flat_number category').lean().exec()
        : [],
      taskIds.size > 0
        ? this.tasksRepo.find(buildIdsFilter(Array.from(taskIds))).select('id title milestone_name status assigned_to assigned_user_ids').lean().exec()
        : [],
      userIds.size > 0
        ? this.usersRepo.find(buildIdsFilter(Array.from(userIds))).select('id name phone role').lean().exec()
        : [],
    ]);

    const projectMap = new Map<string, any>();
    for (const p of projects) {
      const clean = toCleanObject(p);
      projectMap.set(clean.id, clean);
      if (p._id) projectMap.set(p._id.toString(), clean);
    }

    const flatMap = new Map<string, any>();
    for (const f of flats) {
      const clean = toCleanObject(f);
      flatMap.set(clean.id, clean);
      if (f._id) flatMap.set(f._id.toString(), clean);
    }

    const taskMap = new Map<string, any>();
    for (const t of tasks) {
      const clean = toCleanObject(t);
      taskMap.set(clean.id, clean);
      if (t._id) taskMap.set(t._id.toString(), clean);
    }

    const userMap = new Map<string, any>();
    for (const u of users) {
      const clean = toCleanObject(u);
      userMap.set(clean.id, clean);
      if (u._id) userMap.set(u._id.toString(), clean);
    }

    return requests.map(r => {
      const clean = toCleanObject<any>(r);
      clean.project = projectMap.get(r.project_id) || (r.project_id ? { id: r.project_id, name: '' } : null);
      clean.flat = flatMap.get(r.flat_id) || (r.flat_id ? { id: r.flat_id, flat_number: '' } : null);
      clean.task = taskMap.get(r.task_id) || (r.task_title ? { id: r.task_id, title: r.task_title } : null);
      clean.requestedBy = userMap.get(r.requested_by) || null;
      clean.approvedBy = userMap.get(r.approved_by) || null;
      clean.deliveredBy = userMap.get(r.delivered_by) || null;
      return clean;
    });
  }

  // ── AI Material Agent: Parsing, Semantic Matching & Stock Continuity ──

  private normalizeUnit(rawUnit?: string): string {
    if (!rawUnit) return 'units';
    const u = rawUnit.toLowerCase().trim();
    if (/^(bag|bags|bori|katta)$/i.test(u)) return 'Bags';
    if (/^(ton|tons|mt|tonne|tonnes)$/i.test(u)) return 'MT';
    if (/^(kg|kgs|kilogram|kilograms)$/i.test(u)) return 'Kg';
    if (/^(cft|cuft|cubic\s*feet|feet)$/i.test(u)) return 'CFT';
    if (/^(no|nos|pc|pcs|piece|pieces|number|numbers)$/i.test(u)) return 'Nos';
    if (/^(sq\.?\s*ft\.?|sqft|sqmtr|sqm|sq\s*mtr)$/i.test(u)) return 'Sq. Ft.';
    if (/^(m|mtr|mtrs|meter|meters|metre|metres)$/i.test(u)) return 'Mtrs';
    if (/^(l|lt|ltr|ltrs|liter|liters|litre|litres)$/i.test(u)) return 'Liters';
    if (/^(box|boxes|carton|cartons)$/i.test(u)) return 'Boxes';
    if (/^(coil|coils|bundle|bundles)$/i.test(u)) return 'Coils';
    if (/^(truck|trucks|dumper|dumpers|trolley|trolleys|tipper)$/i.test(u)) return 'Trucks';
    return rawUnit;
  }

  private inferCategoryAndUnit(text: string): { category: string; defaultUnit: string; iconKey: string } {
    const t = text.toLowerCase();
    if (/cement|opc|ppc|acc|ultratech|ambuja|dalmia|shree|coromandel|grade\s*53|grade\s*43/.test(t)) {
      return { category: 'Cement', defaultUnit: 'Bags', iconKey: 'cement' };
    }
    if (/steel|tmt|sariya|rebar|rod|fe500|fe550|tiscon|jindal|kamdhenu|sail|binding\s*wire/.test(t)) {
      return { category: 'Steel', defaultUnit: 'MT', iconKey: 'steel' };
    }
    if (/sand|balu|reti|m-sand|p-sand|river\s*sand|aggregate|stone\s*chips|gitti|bajri|dust|gravel/.test(t)) {
      return { category: 'Aggregates', defaultUnit: 'CFT', iconKey: 'aggregate' };
    }
    if (/brick|bricks|eet|eent|aac|block|blocks|clay\s*brick|paver/.test(t)) {
      return { category: 'Masonry', defaultUnit: 'Nos', iconKey: 'brick' };
    }
    if (/paint|putty|apex|primer|royale|asian\s*paints|berger|nerolac|dulux|waterproof|dr\.?\s*fixit|sika|fosroc|enamel|distemper/.test(t)) {
      return { category: 'Finishing', defaultUnit: 'Liters', iconKey: 'paint' };
    }
    if (/tile|tiles|vitrified|ceramic|marble|granite|kota|flooring/.test(t)) {
      return { category: 'Finishing', defaultUnit: 'Boxes', iconKey: 'tile' };
    }
    if (/pipe|pipes|cpvc|upvc|pvc\s*pipe|astral|ashirvad|finolex|supreme|plumb|valve|elbow|tee|drain/.test(t)) {
      return { category: 'Plumbing', defaultUnit: 'Mtrs', iconKey: 'pipe' };
    }
    if (/wire|cable|conduit|switch|mcb|polycab|havells|kei|rr\s*kabel|anchor|frls|socket|electrical/.test(t)) {
      return { category: 'Electrical', defaultUnit: 'Coils', iconKey: 'wire' };
    }
    if (/plywood|ply|wood|timber|shuttering|door|hinge|screw|hardware|fevicol|laminate/.test(t)) {
      return { category: 'Carpentry & Hardware', defaultUnit: 'Nos', iconKey: 'hardware' };
    }
    if (/safety|helmet|gloves|jacket|boot|goggles|trowel|spade|wheelbarrow/.test(t)) {
      return { category: 'Safety & Tools', defaultUnit: 'Nos', iconKey: 'safety' };
    }
    return { category: 'General Supplies', defaultUnit: 'units', iconKey: 'category' };
  }

  private capitalizeWords(str: string): string {
    return str
      .replace(/\s+/g, ' ')
      .trim()
      .split(' ')
      .map((w) => (w.length > 0 ? w[0].toUpperCase() + w.slice(1).toLowerCase() : ''))
      .join(' ');
  }

  private parseMaterialInput(rawText: string): {
    cleanedName: string;
    extractedQty?: number;
    extractedUnit?: string;
  } {
    let text = (rawText || '').trim();
    if (!text) return { cleanedName: '' };

    let extractedQty: number | undefined;
    let extractedUnit: string | undefined;

    // Pattern 1: Leading quantity & unit (e.g. "50 bags ACC Cement" or "2 MT 12mm TMT Steel")
    const prefixMatch = text.match(/^(\d+(?:\.\d+)?)\s*([a-zA-Z\.\/\s]+?)(?:\s+(?:of\s+)?|\s+|$)(.*)$/i);
    if (prefixMatch) {
      const qty = parseFloat(prefixMatch[1]);
      const possibleUnit = prefixMatch[2].trim();
      const remainder = prefixMatch[3]?.trim();

      const normalized = this.normalizeUnit(possibleUnit);
      if (
        normalized !== possibleUnit ||
        /^(bags?|tons?|mt|kg|nos?|pcs?|cft|sq\s*ft|mtrs?|liters?|ltrs?|boxes?|coils?|trucks?)$/i.test(possibleUnit)
      ) {
        extractedQty = qty;
        extractedUnit = normalized;
        text = remainder || '';
      }
    }

    // Pattern 2: Trailing quantity & unit (e.g. "ACC Cement 50 bags" or "12mm sariya 2 MT")
    if (!extractedQty) {
      const suffixMatch = text.match(/^(.*?)(?:\s+|,|-)(\d+(?:\.\d+)?)\s*([a-zA-Z\.\/\s]+)$/i);
      if (suffixMatch) {
        const remainder = suffixMatch[1].trim();
        const qty = parseFloat(suffixMatch[2]);
        const possibleUnit = suffixMatch[3].trim();
        const normalized = this.normalizeUnit(possibleUnit);
        if (
          normalized !== possibleUnit ||
          /^(bags?|tons?|mt|kg|nos?|pcs?|cft|sq\s*ft|mtrs?|liters?|ltrs?|boxes?|coils?|trucks?)$/i.test(possibleUnit)
        ) {
          extractedQty = qty;
          extractedUnit = normalized;
          text = remainder;
        }
      }
    }

    // Pattern 3: Leading bare quantity (e.g. "50 ACC Cement")
    if (!extractedQty) {
      const barePrefix = text.match(/^(\d+(?:\.\d+)?)\s+(.*)$/i);
      if (barePrefix && barePrefix[2].length > 2) {
        extractedQty = parseFloat(barePrefix[1]);
        text = barePrefix[2];
      }
    }

    return {
      cleanedName: text.trim() || rawText.trim(),
      extractedQty,
      extractedUnit,
    };
  }

  async resolveOrCreateMaterialSku(
    rawText: string,
    fallbackCategory?: string,
    fallbackUnit?: string,
    projectId?: string,
  ): Promise<{
    sku: any;
    extractedQuantity?: number;
    extractedUnit?: string;
    cleanedName: string;
    isNew: boolean;
    confidence: number;
    reasoning: string;
    currentSiteStock: number;
    stockStatus: string;
  }> {
    const parsed = this.parseMaterialInput(rawText);
    const searchTarget = (parsed.cleanedName || rawText || '').trim();
    const normalizedTarget = searchTarget.toLowerCase();

    const allCatalog = await this.catalogRepo.find({ is_active: true }).lean().exec();

    let bestSku: any = null;
    let highestScore = 0;
    let matchReason = '';

    const queryTokens = normalizedTarget
      .replace(/[(),\/\-]/g, ' ')
      .split(/\s+/)
      .filter((t) => t.length > 1);

    for (const item of allCatalog) {
      const itemNameLower = (item.name || '').toLowerCase();
      let score = 0;

      if (itemNameLower === normalizedTarget) {
        score = 100;
        matchReason = `Exact match with catalog item "${item.name}"`;
      } else if (itemNameLower.includes(normalizedTarget) || normalizedTarget.includes(itemNameLower)) {
        score = 85;
        matchReason = `Direct substring match with "${item.name}"`;
      } else {
        const itemTokens = itemNameLower
          .replace(/[(),\/\-]/g, ' ')
          .split(/\s+/)
          .filter((t) => t.length > 1);

        let matchedCount = 0;
        let hasSizeMatch = false;

        for (const q of queryTokens) {
          if (/^\d+(?:mm|sq|inch|"|x\d+)/.test(q)) {
            if (itemTokens.some((it) => it.includes(q))) {
              hasSizeMatch = true;
              matchedCount += 2;
            }
          } else if (itemTokens.includes(q)) {
            matchedCount++;
          } else if (itemTokens.some((it) => it.startsWith(q) || q.startsWith(it))) {
            matchedCount += 0.7;
          }
        }

        const overlapRatio = queryTokens.length > 0 ? matchedCount / queryTokens.length : 0;
        score = Math.min(95, Math.round(overlapRatio * 80 + (hasSizeMatch ? 20 : 0)));

        if (score > 60 && !matchReason) {
          matchReason = `Matched attributes & tokens with catalog item "${item.name}"`;
        }
      }

      if (score > highestScore) {
        highestScore = score;
        bestSku = item;
      }
    }

    let isNew = false;
    let finalSku: any = null;

    if (bestSku && highestScore >= 60) {
      finalSku = toCleanObject(bestSku);
    } else {
      isNew = true;
      const inferred = this.inferCategoryAndUnit(searchTarget);
      const cleanTitle = this.capitalizeWords(searchTarget);
      const category =
        fallbackCategory && fallbackCategory !== 'General Supplies' && fallbackCategory !== 'General'
          ? fallbackCategory
          : inferred.category;
      const unit = parsed.extractedUnit || fallbackUnit || inferred.defaultUnit;

      const created = await new this.catalogRepo({
        id: randomUUID(),
        name: cleanTitle,
        category,
        default_unit: unit,
        icon_key: inferred.iconKey,
        standard_rate_inr: 0,
        is_active: true,
      }).save();

      finalSku = toCleanObject(created);
      matchReason = `Novel material identified. Auto-registered "${cleanTitle}" under ${category} (${unit}) for ongoing stock tracking.`;
      highestScore = 90;
    }

    let currentSiteStock = 0;
    let stockStatus = 'out_of_stock';

    if (projectId && finalSku) {
      const siteInv = await this.siteInventoryRepo
        .findOne({ project_id: projectId, material_sku_id: finalSku.id })
        .lean()
        .exec();

      if (siteInv) {
        currentSiteStock = Number(siteInv.current_qty) || 0;
        const threshold = Number(siteInv.low_stock_threshold) || 10;
        if (currentSiteStock <= 0) {
          stockStatus = 'out_of_stock';
        } else if (currentSiteStock <= threshold) {
          stockStatus = 'low_stock';
        } else {
          stockStatus = 'healthy';
        }
      }
    }

    return {
      sku: finalSku,
      extractedQuantity: parsed.extractedQty,
      extractedUnit: parsed.extractedUnit,
      cleanedName: searchTarget,
      isNew,
      confidence: Math.round(highestScore) / 100,
      reasoning: matchReason,
      currentSiteStock,
      stockStatus,
    };
  }

  async aiMatchMaterial(
    text: string,
    projectId?: string,
    category?: string,
    unit?: string,
  ): Promise<any> {
    if (!text || !text.trim()) {
      return { matched: false, message: 'Please provide material text' };
    }
    return this.resolveOrCreateMaterialSku(text, category, unit, projectId);
  }

  // ── Material Requests ──

  async createRequest(
    dto: any,
    user: { id: string; name?: string; role?: string },
  ): Promise<MaterialRequest> {
    const clientSyncId = dto.client_sync_id || dto.clientSyncId;
    if (clientSyncId) {
      const existing = await this.requestsRepo.findOne({ client_sync_id: clientSyncId }).lean().exec();
      if (existing) {
        const [populated] = await this.populateRequests([existing]);
        return populated;
      }
    }

    const id = randomUUID();
    let projectId = dto.projectId || dto.project_id;
    let flatId = dto.flatId || dto.flat_id || null;
    const taskId = dto.taskId || dto.task_id || null;
    let taskTitle = dto.taskTitle || dto.task_title || null;

    if (taskId) {
      const task = await this.tasksRepo.findOne(buildIdFilter(taskId)).lean().exec();
      if (task) {
        projectId = projectId || task.project_id;
        flatId = flatId || task.flat_id;
        taskTitle = taskTitle || task.title;

        if (user.role === 'viewer') {
          const isAssigned =
            task.assigned_to === user.id ||
            (Array.isArray(task.assigned_user_ids) && task.assigned_user_ids.includes(user.id));
          if (!isAssigned) {
            throw new ForbiddenException('You can only request materials for tasks assigned to you');
          }
        }
      }
    }

    const urgency = (dto.urgency || MaterialRequestUrgency.MEDIUM).toLowerCase();

    // ── AI Material Agent: Smart SKU & Quantity/Unit Resolution ──
    let rawSkuId = dto.materialSkuId || dto.material_sku_id;
    let skuId = rawSkuId ? rawSkuId.toString().replace(/^virtual_/, '') : undefined;
    let itemName = (dto.itemName || dto.item_name || '').trim();
    let category = dto.category || 'General Supplies';
    let unit = dto.unit || 'units';
    let quantity = Number(dto.quantity) || 1;

    if (itemName) {
      try {
        const resolved = await this.resolveOrCreateMaterialSku(
          itemName,
          category,
          unit,
          projectId,
        );
        if (!skuId && resolved?.sku?.id) {
          skuId = resolved.sku.id;
        }
        if (resolved?.extractedQuantity && (!dto.quantity || Number(dto.quantity) === 1)) {
          quantity = resolved.extractedQuantity;
        }
        if (resolved?.extractedUnit && (!dto.unit || dto.unit === 'units')) {
          unit = resolved.extractedUnit;
        }
        if (resolved?.sku?.category && (category === 'General Supplies' || category === 'General')) {
          category = resolved.sku.category;
        }
        if (resolved?.sku?.name && (!itemName || itemName.length < 3)) {
          itemName = resolved.sku.name;
        }
      } catch (err) {
        this.logger.warn(`AI resolution for "${itemName}" failed:`, err);
      }
    }

    // ── Agent 4: Cross-Site Stock Arbitrage ──
    let arbitrageSuggestion: any = null;
    if (skuId && projectId) {
      try {
        const siblingInventories = await this.siteInventoryRepo
          .find({
            project_id: { $ne: projectId },
            material_sku_id: skuId,
          })
          .lean()
          .exec();

        for (const sibInv of siblingInventories) {
          const threshold = sibInv.low_stock_threshold || 10;
          if (sibInv.current_qty > threshold * 2) {
            const surplus = sibInv.current_qty - threshold * 2;
            const sibProject = await this.projectsRepo.findOne(buildIdFilter(sibInv.project_id)).select('id name location').lean().exec();
            if (sibProject) {
              const reqQty = Number(quantity) || 1;
              arbitrageSuggestion = {
                sibling_project_id: sibProject.id,
                sibling_project_name: sibProject.name || 'Sibling Site',
                available_qty: sibInv.current_qty,
                surplus_qty: surplus,
                unit: unit || 'units',
                distance_km: 12.5,
                recommendation: `Transfer ${Math.min(reqQty, surplus)} ${unit || 'units'} from ${sibProject.name} (Surplus: ${surplus}) instead of ordering new stock.`,
              };
              break;
            }
          }
        }
      } catch (err) {
        this.logger.warn('Failed to calculate stock arbitrage', err);
      }
    }

    const request = new this.requestsRepo({
      id,
      project_id: projectId,
      flat_id: flatId,
      area_name: dto.areaName || dto.area_name || null,
      task_id: taskId,
      task_title: taskTitle,
      material_sku_id: skuId || null,
      expected_unit_rate: dto.expectedUnitRate != null ? Number(dto.expectedUnitRate) : (dto.expected_unit_rate != null ? Number(dto.expected_unit_rate) : undefined),
      item_name: itemName,
      category: category,
      quantity: quantity,
      unit: unit,
      urgency,
      status: MaterialRequestStatus.PENDING,
      required_by: dto.requiredBy || dto.required_by ? new Date(dto.requiredBy || dto.required_by) : null,
      notes: dto.notes || null,
      arbitrage_suggestion: arbitrageSuggestion,
      requested_by: user.id,
      approved_by: null,
      delivered_by: null,
      delivered_at: null,
      receipt_url: null,
      receipt_note: null,
      vendor_id: dto.vendorId || dto.vendor_id || null,
      vendor_name: dto.vendorName || dto.vendor_name || null,
      client_sync_id: clientSyncId || randomUUID(),
    });

    const saved = await request.save();
    const [populated] = await this.populateRequests([toCleanObject(saved)]);

    // Send Push Notification to all Admins and Super Admins
    try {
      const projectName = populated.project?.name || 'Project';
      const areaInfo = populated.flat ? ` for Flat ${populated.flat.flat_number}` : (dto.area_name ? ` for ${dto.area_name}` : '');
      const taskInfo = taskTitle ? ` (Task: ${taskTitle})` : '';
      const title = `🚨 Material Request: ${populated.item_name}`;
      const body = `${populated.quantity} ${populated.unit} needed${taskInfo}${areaInfo} in ${projectName}. Urgency: ${urgency.toUpperCase()}. Requested by ${user.name || 'Site Staff'}.`;

      await this.notificationsService.sendNotification(
        title,
        body,
        ['admin', 'super_admin', 'site_manager'],
        user.id,
        {
          route: `/projects/${projectId}`,
          requestId: id,
          taskId: taskId || '',
          type: 'material_request',
        },
        projectId,
      );
    } catch (err) {
      console.error('Failed to dispatch material request notification:', err);
    }

    return populated;
  }

  async findAllRequests(
    projectId?: string,
    status?: string,
    taskId?: string,
    requestedBy?: string,
  ): Promise<MaterialRequest[]> {
    const filter: any = {};
    if (projectId && projectId !== 'all') filter.project_id = projectId;
    if (status && status !== 'all') filter.status = status;
    if (taskId) filter.task_id = taskId;
    if (requestedBy) filter.requested_by = requestedBy;

    const list = await this.requestsRepo.find(filter).sort({ created_at: -1 }).lean().exec();
    return this.populateRequests(list);
  }

  async findOneRequest(id: string): Promise<MaterialRequest> {
    const item = await this.requestsRepo.findOne(buildIdFilter(id)).lean().exec();
    if (!item) throw new NotFoundException('Material request not found');
    const [populated] = await this.populateRequests([item]);
    return populated;
  }

  async updateRequestStatus(
    id: string,
    status: MaterialRequestStatus | string,
    user: { id: string; name?: string; role?: string },
    notes?: string,
  ): Promise<MaterialRequest> {
    const request = await this.requestsRepo.findOne(buildIdFilter(id));
    if (!request) throw new NotFoundException('Material request not found');

    const update: any = { status };
    if (status === MaterialRequestStatus.APPROVED) {
      update.approved_by = user.id;
      if (!request.po_number) {
        update.po_number = `PO-${Date.now().toString(36).toUpperCase()}-${Math.floor(1000 + Math.random() * 9000)}`;
      }
      update.po_pdf_url = `/materials/requests/${id}/po-pdf`;
    }
    if (notes) {
      update.notes = notes;
    }

    const updated = await this.requestsRepo
      .findOneAndUpdate(buildIdFilter(id), { $set: update }, { returnDocument: 'after' })
      .lean()
      .exec();

    if (!updated) throw new NotFoundException('Material request not found');
    const [populated] = await this.populateRequests([updated]);
    return populated;
  }

  async markDelivered(
    id: string,
    data: { receipt_url?: string; receipt_note?: string; file?: any },
    user: { id: string; name?: string; role?: string },
  ): Promise<MaterialRequest> {
    const request = await this.requestsRepo.findOne(buildIdFilter(id));
    if (!request) throw new NotFoundException('Material request not found');

    if (user.role === 'viewer') {
      let isAllowed = request.requested_by === user.id;
      if (!isAllowed && request.task_id) {
        const task = await this.tasksRepo.findOne(buildIdFilter(request.task_id)).lean().exec();
        if (task) {
          isAllowed =
            task.assigned_to === user.id ||
            (Array.isArray(task.assigned_user_ids) && task.assigned_user_ids.includes(user.id));
        }
      }
      if (!isAllowed) {
        throw new ForbiddenException('You can only mark delivery for your assigned requests');
      }
    }

    request.status = MaterialRequestStatus.DELIVERED;
    request.delivered_by = user.id;
    request.delivered_at = new Date();
    if (data.receipt_url) {
      request.receipt_url = data.receipt_url;
    }
    if (data.receipt_note) {
      request.receipt_note = data.receipt_note;
    }
    if (data.file?.buffer?.length) {
      request.receipt_file_data = data.file.buffer;
      request.receipt_mime_type = data.file.mimetype || 'image/jpeg';
      if (!request.receipt_url) {
        request.receipt_url = `/materials/requests/${request.id}/receipt-file`;
      }
    }

    // ── AI Material Agent: Automatic Site Stock Update on Delivery ──
    let rawReqSkuId = request.material_sku_id;
    let skuId = rawReqSkuId ? rawReqSkuId.toString().replace(/^virtual_/, '') : undefined;
    if (!skuId && request.item_name) {
      try {
        const resolved = await this.resolveOrCreateMaterialSku(
          request.item_name,
          request.category,
          request.unit,
          request.project_id,
        );
        if (resolved?.sku?.id) {
          skuId = (resolved.sku.id || '').toString().replace(/^virtual_/, '');
          request.material_sku_id = skuId;
        }
      } catch (err) {
        this.logger.warn(`Failed to resolve SKU on delivery for request ${request.id}`, err);
      }
    } else if (skuId) {
      request.material_sku_id = skuId;
    }

    if (skuId && request.project_id) {
      const qtyReceived = Number(request.quantity) || 1;
      await this.siteInventoryRepo
        .findOneAndUpdate(
          { project_id: request.project_id, material_sku_id: skuId },
          {
            $inc: { current_qty: qtyReceived },
            $setOnInsert: { id: randomUUID(), low_stock_threshold: 10 },
            $set: { updated_at: new Date() },
          },
          { upsert: true, new: true },
        )
        .lean()
        .exec();

      await new this.inventoryTransactionsRepo({
        id: randomUUID(),
        project_id: request.project_id,
        material_sku_id: skuId,
        type: InventoryTransactionType.RECEIVED,
        qty_delta: qtyReceived,
        linked_request_id: request.id,
        linked_task_id: request.task_id || null,
        linked_flat_id: request.flat_id || null,
        logged_by: user.id,
        notes: `AI agent auto-updated site stock upon delivery confirmation: ${request.item_name} (+${qtyReceived} ${request.unit})`,
        client_sync_id: randomUUID(),
      }).save();
    }

    const saved = await request.save();
    const [populated] = await this.populateRequests([toCleanObject(saved)]);

    // Notify admins & managers that materials arrived
    try {
      const taskStr = populated.task?.title || populated.task_title ? ` for "${populated.task?.title || populated.task_title}"` : '';
      const title = `📦 Materials Delivered: ${populated.item_name}`;
      const body = `${populated.quantity} ${populated.unit} delivered on site${taskStr}. Receipt recorded by ${user.name || 'Site Staff'}.`;

      await this.notificationsService.sendNotification(
        title,
        body,
        ['admin', 'super_admin', 'site_manager'],
        user.id,
        {
          route: `/projects/${populated.project_id || ''}`,
          requestId: id,
          taskId: populated.task_id || '',
          type: 'material_delivered',
        },
        populated.project_id,
      );
    } catch (err) {
      console.error('Failed to send material delivery notification:', err);
    }

    return populated;
  }

  async getReceiptFile(id: string): Promise<{ data: Buffer; mimeType: string }> {
    const request = await this.requestsRepo.findOne(buildIdFilter(id)).exec();
    if (!request || !request.receipt_file_data) {
      throw new NotFoundException('Delivery receipt not found');
    }
    return {
      data: request.receipt_file_data,
      mimeType: request.receipt_mime_type || 'image/jpeg',
    };
  }

  async deleteRequest(id: string): Promise<void> {
    const res = await this.requestsRepo.findOneAndDelete(buildIdFilter(id)).exec();
    if (!res) throw new NotFoundException('Material request not found');
  }

  // ── Vendors ──

  async findAllVendors(category?: string): Promise<Vendor[]> {
    const filter: any = {};
    if (category && category !== 'all') filter.category = category;
    const vendors = await this.vendorsRepo.find(filter).sort({ name: 1 }).lean().exec();
    return toCleanObjects<Vendor>(vendors);
  }

  async createVendor(dto: any): Promise<Vendor> {
    const vendor = new this.vendorsRepo({
      id: randomUUID(),
      name: (dto.name || '').trim(),
      category: dto.category || 'General Supplies',
      phone: (dto.phone || '').trim(),
      alternate_phone: dto.alternatePhone || dto.alternate_phone || null,
      contact_person: dto.contactPerson || dto.contact_person || null,
      address: dto.address || null,
      notes: dto.notes || null,
    });
    const saved = await vendor.save();
    return toCleanObject<Vendor>(saved);
  }

  async updateVendor(id: string, dto: any): Promise<Vendor> {
    const updated = await this.vendorsRepo
      .findOneAndUpdate(buildIdFilter(id), { $set: dto }, { returnDocument: 'after' })
      .lean()
      .exec();
    if (!updated) throw new NotFoundException('Vendor not found');
    return toCleanObject<Vendor>(updated);
  }

  async deleteVendor(id: string): Promise<void> {
    const res = await this.vendorsRepo.findOneAndDelete(buildIdFilter(id)).exec();
    if (!res) throw new NotFoundException('Vendor not found');
  }

  async seedStandardVendors(): Promise<Vendor[]> {
    const count = await this.vendorsRepo.countDocuments().exec();
    if (count > 0) {
      return this.findAllVendors();
    }

    const initialVendors = [
      {
        name: 'Bengal Granite & Italian Marble Co.',
        category: 'Marble & Tiles',
        phone: '+919830112233',
        contact_person: 'Rajesh Sharma',
        address: 'Rajarhat Main Road, Kolkata',
        notes: 'Slab cutting, high-end Italian marble, granites, and tile adhesives',
      },
      {
        name: 'Ultratech & Ambuja Cement Depot',
        category: 'Cement & Aggregates',
        phone: '+919830223344',
        contact_person: 'Subir Mondal',
        address: 'EM Bypass Depot, Kolkata',
        notes: 'PPC & OPC 53 Grade Cement, Sand, Stone chips 10mm/20mm',
      },
      {
        name: 'Tata Tiscon Steel Stockist',
        category: 'Steel & Rebar',
        phone: '+919830334455',
        contact_person: 'Amitabh Sen',
        address: 'Howrah Industrial Area',
        notes: 'Fe 550D TMT Bars, binding wires, structural steel',
      },
      {
        name: 'Finolex & Havells Electrical Supplies',
        category: 'Electrical',
        phone: '+919830445566',
        contact_person: 'Pradeep Agarwal',
        address: 'Ezra Street, Kolkata',
        notes: 'Copper wires, PVC conduits, modular switches, DB boxes',
      },
      {
        name: 'Supreme & Astral Plumbing Wholesale',
        category: 'Plumbing',
        phone: '+919830556677',
        contact_person: 'Debashis Roy',
        address: 'Chandni Chowk Market, Kolkata',
        notes: 'CPVC/UPVC pipes, drainage fittings, water tank fixtures',
      },
      {
        name: 'Asian Paints Color World',
        category: 'Paint & Putty',
        phone: '+919830667788',
        contact_person: 'Koushik Mukherjee',
        address: 'Gariahat Road, Kolkata',
        notes: 'Acrylic wall putty, exterior apex weather guard, interior royal emulsion',
      },
    ];

    const docs = initialVendors.map(v => ({
      id: randomUUID(),
      ...v,
      alternate_phone: null,
    }));

    const inserted = await this.vendorsRepo.insertMany(docs);
    return toCleanObjects<Vendor>(inserted);
  }

  // ── Purchase Order PDF Generator ──

  async getPoPdf(id: string): Promise<Buffer> {
    const request = await this.requestsRepo.findOne(buildIdFilter(id)).lean().exec();
    if (!request) throw new NotFoundException('Material request not found');

    const project = await this.projectsRepo.findOne(buildIdFilter(request.project_id)).lean().exec();
    const vendor = request.vendor_id
      ? await this.vendorsRepo.findOne(buildIdFilter(request.vendor_id)).lean().exec()
      : null;
    const approver = request.approved_by
      ? await this.usersRepo.findOne(buildIdFilter(request.approved_by)).lean().exec()
      : null;

    const poNumber = request.po_number || `PO-${Date.now().toString(36).toUpperCase()}`;

    return this.poPdfService.generatePurchaseOrderPdf({
      poNumber,
      projectName: project?.name || 'Project',
      projectLocation: project?.location,
      itemName: request.item_name,
      category: request.category,
      quantity: request.quantity,
      unit: request.unit,
      expectedUnitRate: request.expected_unit_rate,
      notes: request.notes,
      requiredBy: request.required_by,
      vendorName: vendor?.name || request.vendor_name,
      vendorPhone: vendor?.phone,
      approvedByName: approver?.name || 'Purchasing Admin',
      approvedAt: request.updated_at || new Date(),
    });
  }

  // ── Material Catalog (Indian Construction SKUs) ──

  async seedCatalog(): Promise<MaterialCatalog[]> {
    const standardSkus = [
      { name: 'Cement (PPC 50kg Bag)', category: 'Cement', default_unit: 'Bags', icon_key: 'cement', standard_rate_inr: 380 },
      { name: 'Cement (OPC 53 Grade 50kg)', category: 'Cement', default_unit: 'Bags', icon_key: 'cement', standard_rate_inr: 410 },
      { name: 'TMT Steel Fe550D (8mm)', category: 'Steel', default_unit: 'MT', icon_key: 'steel', standard_rate_inr: 62000 },
      { name: 'TMT Steel Fe550D (10mm)', category: 'Steel', default_unit: 'MT', icon_key: 'steel', standard_rate_inr: 61000 },
      { name: 'TMT Steel Fe550D (12mm)', category: 'Steel', default_unit: 'MT', icon_key: 'steel', standard_rate_inr: 60000 },
      { name: 'TMT Steel Fe550D (16mm)', category: 'Steel', default_unit: 'MT', icon_key: 'steel', standard_rate_inr: 60000 },
      { name: 'River Sand (Plastering / Coarse)', category: 'Aggregates', default_unit: 'CFT', icon_key: 'sand', standard_rate_inr: 55 },
      { name: 'Stone Chips (20mm Down)', category: 'Aggregates', default_unit: 'CFT', icon_key: 'aggregate', standard_rate_inr: 48 },
      { name: 'Stone Chips (10mm Down)', category: 'Aggregates', default_unit: 'CFT', icon_key: 'aggregate', standard_rate_inr: 52 },
      { name: 'First Class Red Clay Bricks', category: 'Masonry', default_unit: 'Nos', icon_key: 'brick', standard_rate_inr: 9.5 },
      { name: 'AAC Lightweight Blocks (600x200x150mm)', category: 'Masonry', default_unit: 'Nos', icon_key: 'block', standard_rate_inr: 65 },
      { name: 'Polymer Wall Putty (40kg Bag)', category: 'Finishing', default_unit: 'Bags', icon_key: 'paint', standard_rate_inr: 850 },
      { name: 'Vitrified Floor Tiles (600x600mm)', category: 'Finishing', default_unit: 'Boxes', icon_key: 'tile', standard_rate_inr: 650 },
      { name: 'Ceramic Wall Tiles (300x450mm)', category: 'Finishing', default_unit: 'Boxes', icon_key: 'tile', standard_rate_inr: 420 },
      { name: 'PVC Electrical Conduit (25mm)', category: 'Electrical', default_unit: 'Mtrs', icon_key: 'wire', standard_rate_inr: 45 },
      { name: 'Copper Wire FRLS (2.5 sq mm)', category: 'Electrical', default_unit: 'Coils', icon_key: 'wire', standard_rate_inr: 2200 },
      { name: 'CPVC Plumbing Pipe (1" SDR 11)', category: 'Plumbing', default_unit: 'Mtrs', icon_key: 'pipe', standard_rate_inr: 110 },
    ];

    const results: MaterialCatalog[] = [];
    for (const item of standardSkus) {
      const existing = await this.catalogRepo.findOne({ name: item.name }).lean().exec();
      if (!existing) {
        const created = await new this.catalogRepo({
          id: randomUUID(),
          ...item,
          is_active: true,
        }).save();
        results.push(toCleanObject<MaterialCatalog>(created));
      } else {
        results.push(toCleanObject<MaterialCatalog>(existing));
      }
    }
    return results;
  }

  async findAllCatalog(category?: string, query?: string): Promise<MaterialCatalog[]> {
    const filter: any = { is_active: true };
    if (category && category !== 'all') {
      filter.category = category;
    }
    if (query && query.trim().length > 0) {
      filter.name = { $regex: query.trim(), $options: 'i' };
    }

    const items = await this.catalogRepo.find(filter).sort({ category: 1, name: 1 }).lean().exec();
    return toCleanObjects<MaterialCatalog>(items);
  }

  async createCatalogItem(dto: any): Promise<MaterialCatalog> {
    const created = await new this.catalogRepo({
      id: randomUUID(),
      name: (dto.name || '').trim(),
      category: dto.category || 'General',
      default_unit: dto.default_unit || dto.defaultUnit || 'units',
      icon_key: dto.icon_key || dto.iconKey || 'category',
      standard_rate_inr: Number(dto.standard_rate_inr || dto.standardRateInr || 0),
      is_active: true,
    }).save();
    return toCleanObject<MaterialCatalog>(created);
  }

  async updateCatalogItem(id: string, dto: any): Promise<MaterialCatalog> {
    const update: any = {};
    if (dto.name !== undefined) update.name = dto.name.trim();
    if (dto.category !== undefined) update.category = dto.category;
    if (dto.default_unit !== undefined || dto.defaultUnit !== undefined) {
      update.default_unit = dto.default_unit || dto.defaultUnit;
    }
    if (dto.standard_rate_inr !== undefined || dto.standardRateInr !== undefined) {
      update.standard_rate_inr = Number(dto.standard_rate_inr ?? dto.standardRateInr);
    }
    if (dto.icon_key !== undefined || dto.iconKey !== undefined) {
      update.icon_key = dto.icon_key || dto.iconKey;
    }
    if (dto.is_active !== undefined) update.is_active = Boolean(dto.is_active);

    const updated = await this.catalogRepo
      .findOneAndUpdate(buildIdFilter(id), { $set: update }, { new: true })
      .lean()
      .exec();
    if (!updated) throw new NotFoundException('Catalog item not found');
    return toCleanObject<MaterialCatalog>(updated);
  }

  async deleteCatalogItem(id: string): Promise<void> {
    const res = await this.catalogRepo.findOneAndDelete(buildIdFilter(id)).exec();
    if (!res) throw new NotFoundException('Catalog item not found');
  }

  async getGlobalInventoryOverview(): Promise<any> {
    const [allCatalog, allStock, allProjects, allRequests] = await Promise.all([
      this.catalogRepo.find({ is_active: true }).lean().exec(),
      this.siteInventoryRepo.find().lean().exec(),
      this.projectsRepo.find({ status: { $ne: 'archived' } }).select('id name location').lean().exec(),
      this.requestsRepo.find().lean().exec(),
    ]);

    const catalogMap = new Map<string, any>();
    for (const c of allCatalog) {
      const clean = toCleanObject<any>(c);
      catalogMap.set(clean.id, clean);
      if (c._id) catalogMap.set(c._id.toString(), clean);
    }

    let totalValuation = 0;
    let criticalLowStockCount = 0;
    let outOfStockCount = 0;
    let totalStockItems = 0;

    const projectRollupMap = new Map<string, {
      project_id: string;
      project_name: string;
      location?: string;
      total_items: number;
      total_valuation: number;
      healthy_count: number;
      low_stock_count: number;
      out_of_stock_count: number;
    }>();

    for (const p of allProjects) {
      const cleanP = toCleanObject<any>(p);
      projectRollupMap.set(cleanP.id, {
        project_id: cleanP.id,
        project_name: cleanP.name || 'Unnamed Site',
        location: cleanP.location,
        total_items: 0,
        total_valuation: 0,
        healthy_count: 0,
        low_stock_count: 0,
        out_of_stock_count: 0,
      });
    }

    for (const s of allStock) {
      const cleanS = toCleanObject<any>(s);
      const sku = catalogMap.get(cleanS.material_sku_id);
      const currentQty = Number(cleanS.current_qty) || 0;
      const rate = Number(sku?.standard_rate_inr) || 0;
      const threshold = Number(cleanS.low_stock_threshold) || 10;
      const itemValuation = currentQty * rate;

      totalValuation += itemValuation;
      totalStockItems++;

      let status = 'healthy';
      if (currentQty <= 0) {
        status = 'out_of_stock';
        outOfStockCount++;
      } else if (currentQty <= threshold) {
        status = 'low_stock';
        criticalLowStockCount++;
      }

      const pRollup = projectRollupMap.get(cleanS.project_id);
      if (pRollup) {
        pRollup.total_items++;
        pRollup.total_valuation += itemValuation;
        if (status === 'healthy') pRollup.healthy_count++;
        if (status === 'low_stock') pRollup.low_stock_count++;
        if (status === 'out_of_stock') pRollup.out_of_stock_count++;
      }
    }

    const categoryBreakdown: Record<string, { count: number; total_qty: number; valuation: number }> = {};
    for (const s of allStock) {
      const cleanS = toCleanObject<any>(s);
      const sku = catalogMap.get(cleanS.material_sku_id);
      const category = sku?.category || 'General';
      const currentQty = Number(cleanS.current_qty) || 0;
      const rate = Number(sku?.standard_rate_inr) || 0;

      if (!categoryBreakdown[category]) {
        categoryBreakdown[category] = { count: 0, total_qty: 0, valuation: 0 };
      }
      categoryBreakdown[category].count++;
      categoryBreakdown[category].total_qty += currentQty;
      categoryBreakdown[category].valuation += (currentQty * rate);
    }

    const pendingOrdersCount = allRequests.filter((r) => r.status === 'pending').length;
    const approvedOrdersCount = allRequests.filter((r) => r.status === 'approved').length;
    const deliveredOrdersCount = allRequests.filter((r) => r.status === 'delivered').length;

    return {
      total_catalog_skus: allCatalog.length,
      total_stock_positions: totalStockItems,
      total_valuation_inr: Math.round(totalValuation),
      critical_low_stock_count: criticalLowStockCount,
      out_of_stock_count: outOfStockCount,
      pending_orders_count: pendingOrdersCount,
      approved_orders_count: approvedOrdersCount,
      delivered_orders_count: deliveredOrdersCount,
      project_rollups: Array.from(projectRollupMap.values()),
      category_breakdown: categoryBreakdown,
    };
  }

  // ── Site Inventory & Traffic-Light Stock ──

  async getSiteInventory(projectId: string): Promise<any[]> {
    const [allCatalog, siteStock] = await Promise.all([
      this.catalogRepo.find({ is_active: true }).lean().exec(),
      this.siteInventoryRepo.find({ project_id: projectId }).lean().exec(),
    ]);

    const stockMap = new Map<string, any>();
    for (const s of siteStock) {
      if (s.material_sku_id) {
        stockMap.set(s.material_sku_id, s);
      }
    }

    const cleanCatalog = toCleanObjects(allCatalog);
    const catalogSkuIds = new Set<string>();

    const results = cleanCatalog.map((sku) => {
      catalogSkuIds.add(sku.id);
      const stock = stockMap.get(sku.id);
      const currentQty = stock ? Number(stock.current_qty || 0) : 0;
      const threshold = stock ? Number(stock.low_stock_threshold ?? 10) : 10;

      let trafficStatus = 'healthy';
      if (currentQty <= 0) {
        trafficStatus = 'out_of_stock';
      } else if (currentQty <= threshold) {
        trafficStatus = 'low_stock';
      }

      return {
        id: stock?.id || `virtual_${sku.id}`,
        project_id: projectId,
        material_sku_id: sku.id,
        current_qty: currentQty,
        low_stock_threshold: threshold,
        traffic_status: trafficStatus,
        sku: sku,
        updated_at: stock?.updated_at || sku.updated_at || new Date(),
      };
    });

    for (const s of siteStock) {
      if (s.material_sku_id && !catalogSkuIds.has(s.material_sku_id)) {
        const cleanS = toCleanObject(s);
        const currentQty = Number(cleanS.current_qty || 0);
        const threshold = Number(cleanS.low_stock_threshold ?? 10);
        let trafficStatus = 'healthy';
        if (currentQty <= 0) {
          trafficStatus = 'out_of_stock';
        } else if (currentQty <= threshold) {
          trafficStatus = 'low_stock';
        }
        results.push({
          id: cleanS.id,
          project_id: projectId,
          material_sku_id: cleanS.material_sku_id,
          current_qty: currentQty,
          low_stock_threshold: threshold,
          traffic_status: trafficStatus,
          sku: {
            id: cleanS.material_sku_id,
            name: cleanS.material_sku_id,
            category: 'General Supplies',
            default_unit: 'units',
            icon_key: 'category',
          },
          updated_at: cleanS.updated_at || new Date(),
        });
      }
    }

    return results;
  }

  async updateInventoryThreshold(id: string, lowStockThreshold: number): Promise<SiteInventory> {
    const updated = await this.siteInventoryRepo
      .findOneAndUpdate(buildIdFilter(id), { $set: { low_stock_threshold: lowStockThreshold } }, { new: true })
      .lean()
      .exec();
    if (!updated) throw new NotFoundException('Inventory record not found');
    return toCleanObject<SiteInventory>(updated);
  }

  async adjustSiteInventory(
    dto: { projectId: string; materialSkuId: string; currentQty?: number; lowStockThreshold?: number },
    user?: { id: string; name?: string },
  ): Promise<SiteInventory> {
    const cleanSkuId = (dto.materialSkuId || '').toString().replace(/^virtual_/, '');
    const filter = { project_id: dto.projectId, material_sku_id: cleanSkuId };
    const update: any = { updated_at: new Date() };
    if (dto.currentQty !== undefined) update.current_qty = Math.max(0, Number(dto.currentQty));
    if (dto.lowStockThreshold !== undefined) update.low_stock_threshold = Math.max(0, Number(dto.lowStockThreshold));

    const inventory = await this.siteInventoryRepo
      .findOneAndUpdate(
        filter,
        {
          $set: update,
          $setOnInsert: { id: randomUUID(), low_stock_threshold: dto.lowStockThreshold ?? 10 },
        },
        { upsert: true, new: true },
      )
      .lean()
      .exec();

    return toCleanObject<SiteInventory>(inventory);
  }

  // ── 2-Photo Gate Check Delivery Receiving ──

  async receiveDelivery(
    dto: any,
    user: { id: string; name?: string; role?: string },
  ): Promise<any> {
    const clientSyncId = dto.client_sync_id || dto.clientSyncId;
    if (clientSyncId) {
      const existing = await this.invoicesRepo.findOne({ client_sync_id: clientSyncId }).lean().exec();
      if (existing) {
        return { invoice: toCleanObject(existing), status: 'already_processed' };
      }
    }

    let projectId = dto.project_id || dto.projectId;
    let materialSkuId = (dto.material_sku_id || dto.materialSkuId || '').toString().replace(/^virtual_/, '') || undefined;
    const requestId = dto.request_id || dto.requestId || dto.material_request_id;
    const qtyReceived = Number(dto.qty_received ?? dto.qtyReceived ?? dto.quantity ?? 0);
    const qtyDamaged = Number(dto.qty_damaged ?? dto.qtyDamaged ?? 0);
    const billImageUrl = dto.bill_image_url || dto.billImageUrl || dto.receipt_url;
    const deliveryPhotoUrl = dto.delivery_photo_url || dto.deliveryPhotoUrl;

    if (!billImageUrl) {
      throw new BadRequestException('Mandatory GST invoice or delivery challan photo (Photo 1) is required');
    }

    let linkedRequest: any = null;
    if (requestId) {
      linkedRequest = await this.requestsRepo.findOne(buildIdFilter(requestId)).exec();
      if (linkedRequest) {
        projectId = projectId || linkedRequest.project_id;
        materialSkuId = (materialSkuId || linkedRequest.material_sku_id || '').toString().replace(/^virtual_/, '') || undefined;
      }
    }

    if (!projectId) {
      throw new BadRequestException('Project ID is required for delivery receipt');
    }

    // 1. Atomic Stock Increment
    let updatedInventory: any = null;
    if (materialSkuId) {
      updatedInventory = await this.siteInventoryRepo
        .findOneAndUpdate(
          { project_id: projectId, material_sku_id: materialSkuId },
          {
            $inc: { current_qty: qtyReceived },
            $setOnInsert: { id: randomUUID(), low_stock_threshold: 10 },
            $set: { updated_at: new Date() },
          },
          { upsert: true, new: true },
        )
        .lean()
        .exec();

      // 2. Log Immutable InventoryTransaction
      await new this.inventoryTransactionsRepo({
        id: randomUUID(),
        project_id: projectId,
        material_sku_id: materialSkuId,
        type: InventoryTransactionType.RECEIVED,
        qty_delta: qtyReceived,
        linked_request_id: requestId || null,
        logged_by: user.id,
        notes: qtyDamaged > 0 ? `Received ${qtyReceived}, Damaged ${qtyDamaged}` : 'Received in full',
        client_sync_id: clientSyncId || randomUUID(),
      }).save();
    }

    // 3. Create MaterialInvoice in Vault
    const invoice = await new this.invoicesRepo({
      id: randomUUID(),
      project_id: projectId,
      material_request_id: requestId || null,
      vendor_id: dto.vendor_id || dto.vendorId || linkedRequest?.vendor_id || null,
      vendor_name: dto.vendor_name || dto.vendorName || linkedRequest?.vendor_name || null,
      invoice_no: dto.invoice_no || dto.invoiceNo || null,
      bill_image_url: billImageUrl,
      delivery_photo_url: deliveryPhotoUrl || null,
      uploaded_by: user.id,
      qty_received: qtyReceived,
      qty_damaged: qtyDamaged,
      ocr_status: InvoiceOcrStatus.PENDING,
      payment_status: InvoicePaymentStatus.PENDING,
      received_at: new Date(),
      client_sync_id: clientSyncId || randomUUID(),
    }).save();

    // 4. Update linked MaterialRequest if present
    if (linkedRequest) {
      linkedRequest.status = MaterialRequestStatus.DELIVERED;
      linkedRequest.qty_received = (linkedRequest.qty_received || 0) + qtyReceived;
      linkedRequest.qty_damaged = (linkedRequest.qty_damaged || 0) + qtyDamaged;
      linkedRequest.delivered_by = user.id;
      linkedRequest.delivered_at = new Date();
      linkedRequest.receipt_url = billImageUrl;
      await linkedRequest.save();
    }

    // 5. Trigger Async Agent 2: Vision OCR Invoice & Challan Verifier
    this.verifyInvoiceOcr(invoice.id).catch(err =>
      this.logger.warn(`Auto OCR background trigger failed for invoice ${invoice.id}: ${err.message}`),
    );

    return {
      invoice: toCleanObject(invoice),
      inventory: updatedInventory ? toCleanObject(updatedInventory) : null,
      status: 'delivered',
    };
  }

  // ── Daily Consumption (- Used) ──

  async logConsumption(
    dto: any,
    user: { id: string; name?: string; role?: string },
  ): Promise<any> {
    const clientSyncId = dto.client_sync_id || dto.clientSyncId;
    if (clientSyncId) {
      const existing = await this.inventoryTransactionsRepo.findOne({ client_sync_id: clientSyncId }).lean().exec();
      if (existing) {
        return { transaction: toCleanObject(existing), status: 'already_processed' };
      }
    }

    const projectId = dto.project_id || dto.projectId;
    const rawSkuId = dto.material_sku_id || dto.materialSkuId || '';
    const materialSkuId = rawSkuId.toString().replace(/^virtual_/, '');
    const quantity = Number(dto.quantity || dto.qty || 0);

    if (!projectId || !materialSkuId || quantity <= 0) {
      throw new BadRequestException('Project ID, Material SKU ID, and a positive quantity are required');
    }

    // Atomic stock decrement
    const updatedStock = await this.siteInventoryRepo
      .findOneAndUpdate(
        { project_id: projectId, material_sku_id: materialSkuId },
        {
          $inc: { current_qty: -quantity },
          $setOnInsert: { id: randomUUID(), low_stock_threshold: 10 },
          $set: { updated_at: new Date() },
        },
        { upsert: true, new: true },
      )
      .lean()
      .exec();

    const transaction = await new this.inventoryTransactionsRepo({
      id: randomUUID(),
      project_id: projectId,
      material_sku_id: materialSkuId,
      type: InventoryTransactionType.CONSUMED,
      qty_delta: -quantity,
      linked_task_id: dto.task_id || dto.taskId || null,
      linked_flat_id: dto.flat_id || dto.flatId || null,
      notes: dto.notes || null,
      logged_by: user.id,
      client_sync_id: clientSyncId || randomUUID(),
    }).save();

    return {
      transaction: toCleanObject(transaction),
      inventory: toCleanObject(updatedStock),
    };
  }

  async getInventoryTransactions(
    projectId?: string,
    materialSkuId?: string,
    taskId?: string,
  ): Promise<any[]> {
    const filter: any = {};
    if (projectId) filter.project_id = projectId;
    if (materialSkuId) filter.material_sku_id = materialSkuId;
    if (taskId) filter.linked_task_id = taskId;

    const list = await this.inventoryTransactionsRepo.find(filter).sort({ created_at: -1 }).limit(100).lean().exec();
    return toCleanObjects(list);
  }

  // ── Inter-Site Material Transfers ──

  async transferStock(
    dto: any,
    user: { id: string; name?: string; role?: string },
  ): Promise<any> {
    const clientSyncId = dto.client_sync_id || dto.clientSyncId;
    if (clientSyncId) {
      const existing = await this.transfersRepo.findOne({ client_sync_id: clientSyncId }).lean().exec();
      if (existing) {
        return { transfer: toCleanObject(existing), status: 'already_processed' };
      }
    }

    const fromProjectId = dto.from_project_id || dto.fromProjectId;
    const toProjectId = dto.to_project_id || dto.toProjectId;
    const rawSkuId = dto.material_sku_id || dto.materialSkuId || '';
    const materialSkuId = rawSkuId.toString().replace(/^virtual_/, '');
    const qty = Number(dto.qty || dto.quantity || 0);

    if (!fromProjectId || !toProjectId || !materialSkuId || qty <= 0) {
      throw new BadRequestException('Source Project, Destination Project, SKU, and positive quantity are required');
    }

    if (fromProjectId === toProjectId) {
      throw new BadRequestException('Cannot transfer materials to the same project');
    }

    // Check source inventory has sufficient stock
    const sourceInventory = await this.siteInventoryRepo
      .findOne({ project_id: fromProjectId, material_sku_id: materialSkuId })
      .lean()
      .exec();
    const availableQty = sourceInventory?.current_qty || 0;
    if (availableQty < qty) {
      throw new ForbiddenException(
        `Insufficient stock at source site. Available: ${availableQty}, Requested: ${qty}`,
      );
    }

    // Decrement source inventory
    const updatedSource = await this.siteInventoryRepo
      .findOneAndUpdate(
        { project_id: fromProjectId, material_sku_id: materialSkuId },
        {
          $inc: { current_qty: -qty },
          $set: { updated_at: new Date() },
        },
        { new: true },
      )
      .lean()
      .exec();

    // Create in-transit transfer record
    const transfer = await new this.transfersRepo({
      id: randomUUID(),
      from_project_id: fromProjectId,
      to_project_id: toProjectId,
      material_sku_id: materialSkuId,
      qty,
      challan_photo_url: dto.challan_photo_url || dto.challanPhotoUrl || null,
      status: TransferStatus.IN_TRANSIT,
      initiated_by: user.id,
      client_sync_id: clientSyncId || randomUUID(),
    }).save();

    // Log source transfer_out transaction
    await new this.inventoryTransactionsRepo({
      id: randomUUID(),
      project_id: fromProjectId,
      material_sku_id: materialSkuId,
      type: InventoryTransactionType.TRANSFER_OUT,
      qty_delta: -qty,
      linked_transfer_id: transfer.id,
      logged_by: user.id,
      notes: `Transfer dispatched to destination project`,
      client_sync_id: randomUUID(),
    }).save();

    return {
      transfer: toCleanObject(transfer),
      sourceInventory: updatedSource ? toCleanObject(updatedSource) : null,
    };
  }

  async confirmTransferReceipt(
    transferId: string,
    user: { id: string; name?: string; role?: string },
    clientSyncId?: string,
  ): Promise<any> {
    const transfer = await this.transfersRepo.findOne(buildIdFilter(transferId));
    if (!transfer) throw new NotFoundException('Transfer record not found');

    if (transfer.status === TransferStatus.RECEIVED) {
      return { transfer: toCleanObject(transfer), status: 'already_received' };
    }

    // Increment destination inventory atomically
    const updatedDestination = await this.siteInventoryRepo
      .findOneAndUpdate(
        { project_id: transfer.to_project_id, material_sku_id: transfer.material_sku_id },
        {
          $inc: { current_qty: transfer.qty },
          $setOnInsert: { id: randomUUID(), low_stock_threshold: 10 },
          $set: { updated_at: new Date() },
        },
        { upsert: true, new: true },
      )
      .lean()
      .exec();

    transfer.status = TransferStatus.RECEIVED;
    transfer.received_by = user.id;
    transfer.received_at = new Date();
    const saved = await transfer.save();

    // Log destination transfer_in transaction
    await new this.inventoryTransactionsRepo({
      id: randomUUID(),
      project_id: transfer.to_project_id,
      material_sku_id: transfer.material_sku_id,
      type: InventoryTransactionType.TRANSFER_IN,
      qty_delta: transfer.qty,
      linked_transfer_id: transfer.id,
      logged_by: user.id,
      notes: `Transfer received on-site`,
      client_sync_id: clientSyncId || randomUUID(),
    }).save();

    return {
      transfer: toCleanObject(saved),
      destinationInventory: toCleanObject(updatedDestination),
    };
  }

  async findAllTransfers(projectId?: string, status?: string): Promise<any[]> {
    const filter: any = {};
    if (projectId) {
      filter.$or = [{ from_project_id: projectId }, { to_project_id: projectId }];
    }
    if (status && status !== 'all') {
      filter.status = status;
    }

    const list = await this.transfersRepo.find(filter).sort({ created_at: -1 }).lean().exec();

    // Populate project names and SKU details
    const projectIds = new Set<string>();
    const skuIds = new Set<string>();
    for (const t of list) {
      if (t.from_project_id) projectIds.add(t.from_project_id);
      if (t.to_project_id) projectIds.add(t.to_project_id);
      if (t.material_sku_id) skuIds.add(t.material_sku_id);
    }

    const [projects, skus] = await Promise.all([
      projectIds.size > 0
        ? this.projectsRepo.find(buildIdsFilter(Array.from(projectIds))).select('id name location').lean().exec()
        : [],
      skuIds.size > 0
        ? this.catalogRepo.find(buildIdsFilter(Array.from(skuIds))).lean().exec()
        : [],
    ]);

    const projectMap = new Map<string, any>();
    for (const p of projects) {
      const clean = toCleanObject(p);
      projectMap.set(clean.id, clean);
      if (p._id) projectMap.set(p._id.toString(), clean);
    }

    const skuMap = new Map<string, any>();
    for (const s of skus) {
      const clean = toCleanObject(s);
      skuMap.set(clean.id, clean);
      if (s._id) skuMap.set(s._id.toString(), clean);
    }

    return list.map((t) => {
      const clean: any = toCleanObject(t);
      clean.fromProject = projectMap.get(t.from_project_id) || null;
      clean.toProject = projectMap.get(t.to_project_id) || null;
      clean.sku = skuMap.get(t.material_sku_id) || null;
      return clean;
    });
  }

  // ── Invoice Vault ──

  async findAllInvoices(projectId?: string, paymentStatus?: string): Promise<any[]> {
    const filter: any = {};
    if (projectId && projectId !== 'all') filter.project_id = projectId;
    if (paymentStatus && paymentStatus !== 'all') filter.payment_status = paymentStatus;

    const list = await this.invoicesRepo.find(filter).sort({ created_at: -1 }).lean().exec();
    return toCleanObjects(list);
  }

  async updateInvoicePaymentStatus(id: string, paymentStatus: string): Promise<MaterialInvoice> {
    const updated = await this.invoicesRepo
      .findOneAndUpdate(buildIdFilter(id), { $set: { payment_status: paymentStatus } }, { new: true })
      .lean()
      .exec();
    if (!updated) throw new NotFoundException('Invoice not found');
    return toCleanObject<MaterialInvoice>(updated);
  }

  // ── Agent 2: Vision OCR Invoice & Challan Verifier ──

  async verifyInvoiceOcr(invoiceId: string): Promise<MaterialInvoice> {
    const invoice = await this.invoicesRepo.findOne(buildIdFilter(invoiceId));
    if (!invoice) {
      throw new NotFoundException('Invoice not found');
    }

    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey) {
      this.logger.warn('GEMINI_API_KEY is not configured for invoice OCR');
      invoice.ocr_status = InvoiceOcrStatus.MANUAL;
      await invoice.save();
      return toCleanObject<MaterialInvoice>(invoice);
    }

    try {
      let base64Data: string | null = null;
      let mimeType = 'image/jpeg';

      if (invoice.bill_image_url) {
        if (invoice.bill_image_url.startsWith('data:')) {
          const parts = invoice.bill_image_url.split(',');
          base64Data = parts[1];
          const match = parts[0].match(/data:(.*?);base64/);
          if (match) mimeType = match[1];
        } else if (invoice.bill_image_url.startsWith('http')) {
          const resp = await fetch(invoice.bill_image_url);
          if (resp.ok) {
            const arrayBuf = await resp.arrayBuffer();
            base64Data = Buffer.from(arrayBuf).toString('base64');
            const cType = resp.headers.get('content-type');
            if (cType) mimeType = cType;
          }
        }
      }

      if (!base64Data) {
        invoice.ocr_status = InvoiceOcrStatus.MANUAL;
        await invoice.save();
        return toCleanObject<MaterialInvoice>(invoice);
      }

      const systemPrompt = `You are an expert civil construction invoice and GST delivery challan OCR verifier.
Inspect this construction delivery challan / invoice image carefully.
Extract:
- vendor_name: name of supplier / vendor / company
- invoice_no: invoice number or delivery challan number
- gstin: 15-character Indian GSTIN if present
- unit_rate: unit rate / price per unit/bag/ton as a number if visible
- total_amount: total invoice amount as a number
- line_items: array of { item_name: string, quantity: number, unit: string, unit_rate: number, total_amount: number }

Respond with STRICTLY valid JSON conforming to this schema:
{
  "vendor_name": string | null,
  "invoice_no": string | null,
  "gstin": string | null,
  "unit_rate": number | null,
  "total_amount": number | null,
  "line_items": [
    {
      "item_name": string,
      "quantity": number,
      "unit": string,
      "unit_rate": number,
      "total_amount": number
    }
  ]
}`;

      const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt },
                {
                  inlineData: {
                    mimeType,
                    data: base64Data,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (!response.ok) {
        invoice.ocr_status = InvoiceOcrStatus.MANUAL;
        await invoice.save();
        return toCleanObject<MaterialInvoice>(invoice);
      }

      const resData = await response.json();
      const content = resData?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!content) {
        invoice.ocr_status = InvoiceOcrStatus.MANUAL;
        await invoice.save();
        return toCleanObject<MaterialInvoice>(invoice);
      }

      const extracted = JSON.parse(content);
      invoice.ocr_extracted = extracted;
      if (extracted.vendor_name && !invoice.vendor_name) invoice.vendor_name = extracted.vendor_name;
      if (extracted.invoice_no && !invoice.invoice_no) invoice.invoice_no = extracted.invoice_no;

      // Rate variance & quantity checks against linked MaterialRequest
      let isMismatch = false;
      let mismatchNote = '';

      if (invoice.material_request_id) {
        const linkedReq = await this.requestsRepo.findOne(buildIdFilter(invoice.material_request_id));
        if (linkedReq) {
          const expectedRate = linkedReq.expected_unit_rate;
          const extractedRate = extracted.unit_rate || extracted.line_items?.[0]?.unit_rate;

          if (expectedRate && extractedRate && expectedRate > 0) {
            const variance = Math.abs(extractedRate - expectedRate) / expectedRate;
            if (variance > 0.02) {
              isMismatch = true;
              const pct = (variance * 100).toFixed(1);
              const dir = extractedRate > expectedRate ? '+' : '-';
              mismatchNote = `Rate discrepancy: PO expected ₹${expectedRate} vs Invoice rate ₹${extractedRate} (${dir}${pct}%).`;
            }
          }

          if (extracted.line_items && extracted.line_items.length > 0 && invoice.qty_received > 0) {
            const extractedQty = extracted.line_items[0].quantity;
            if (extractedQty && extractedQty !== invoice.qty_received) {
              isMismatch = true;
              mismatchNote += (mismatchNote ? ' | ' : '') + `Qty discrepancy: Gate received ${invoice.qty_received} vs Invoice billed ${extractedQty}.`;
            }
          }
        }
      }

      if (isMismatch) {
        invoice.ocr_status = InvoiceOcrStatus.MISMATCH_FLAGGED;
        invoice.mismatch_note = mismatchNote;

        // Instant FCM Push Notification to Admins
        try {
          await this.notificationsService.sendNotification(
            '🚨 Invoice Rate / Qty Discrepancy',
            `Discrepancy for ${invoice.vendor_name || 'Vendor'} invoice #${invoice.invoice_no || invoice.id}: ${mismatchNote}`,
            ['admin', 'super_admin'],
            invoice.uploaded_by,
            {
              type: 'invoice_mismatch',
              invoiceId: invoice.id,
              projectId: invoice.project_id,
            },
            invoice.project_id,
          );
        } catch (pushErr) {
          this.logger.warn('Failed to send OCR discrepancy FCM alert', pushErr);
        }
      } else {
        invoice.ocr_status = InvoiceOcrStatus.VERIFIED;
      }

      await invoice.save();
      return toCleanObject<MaterialInvoice>(invoice);
    } catch (err: any) {
      this.logger.error('Gemini Vision OCR error', err);
      invoice.ocr_status = InvoiceOcrStatus.MANUAL;
      await invoice.save();
      return toCleanObject<MaterialInvoice>(invoice);
    }
  }

  // ── Agent 4: 1-Tap Stock Arbitrage Transfer Execution ──

  async executeArbitrageTransfer(requestId: string, user: { id: string; name?: string }): Promise<any> {
    const request = await this.requestsRepo.findOne(buildIdFilter(requestId));
    if (!request) {
      throw new NotFoundException('Material request not found');
    }

    const arb = request.arbitrage_suggestion;
    if (!arb || !arb.sibling_project_id) {
      throw new BadRequestException('No sibling site stock arbitrage available for this request');
    }

    const qtyToTransfer = Math.min(request.quantity, arb.available_qty || request.quantity);

    // 1. Initiate transfer from sibling site to current project
    const transfer = await this.transferStock(
      {
        from_project_id: arb.sibling_project_id,
        to_project_id: request.project_id,
        material_sku_id: request.material_sku_id,
        quantity: qtyToTransfer,
        notes: `Arbitrage transfer fulfilling request #${request.id} for ${request.item_name}`,
      },
      user,
    );

    // 2. Mark material request as ORDERED with transfer note
    request.status = MaterialRequestStatus.ORDERED;
    request.notes = (request.notes ? `${request.notes} | ` : '') + `Fulfilled via Transfer from ${arb.sibling_project_name}`;
    await request.save();

    return {
      transfer,
      request: toCleanObject(request),
      message: `Inter-site transfer of ${qtyToTransfer} ${request.unit || 'units'} initiated from ${arb.sibling_project_name}`,
    };
  }
}
