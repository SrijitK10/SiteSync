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

    return {
      sku: finalSku,
      extractedQuantity: parsed.extractedQty,
      extractedUnit: parsed.extractedUnit,
      cleanedName: searchTarget,
      isNew,
      confidence: Math.round(highestScore) / 100,
      reasoning: matchReason,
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

  private formatFlatOrArea(populated: any, fallbackAreaName?: string | null): string {
    const rawFlat = String(populated?.flat?.flat_number || fallbackAreaName || '').trim();
    if (!rawFlat) return '';
    if (populated?.flat?.area_type === 'common_area') return ` for ${rawFlat}`;
    if (/^(flat|unit|shop|floor|block|room|lobby|terrace|roof|garage|parking|common)/i.test(rawFlat)) {
      return ` for ${rawFlat}`;
    }
    return ` for Flat ${rawFlat}`;
  }

  private formatShortDate(rawDate: any): string | null {
    if (!rawDate) return null;
    const d = new Date(rawDate);
    if (Number.isNaN(d.getTime())) return null;
    return d.toLocaleDateString('en-IN', { day: 'numeric', month: 'short' });
  }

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
      const areaInfo = this.formatFlatOrArea(populated, dto.area_name);
      const taskInfo = taskTitle ? ` (Task: ${taskTitle})` : '';
      const requiredByStr = this.formatShortDate(populated.required_by);
      const requiredPart = requiredByStr ? ` Required by ${requiredByStr}.` : '';
      const requesterName = populated.requestedBy?.name || user.name || 'Site Staff';
      const vendorPart = populated.vendor_name ? ` Vendor: ${populated.vendor_name}.` : '';
      const notesPart = populated.notes ? ` Note: "${String(populated.notes).trim()}"` : '';
      const title = `🚨 Material Request: ${populated.quantity} ${populated.unit} ${populated.item_name} (${projectName})`;
      const body = `${requesterName} requested ${populated.quantity} ${populated.unit} of ${populated.item_name}${areaInfo} in ${projectName}${taskInfo}. Urgency: ${urgency.toUpperCase()}.${requiredPart}${vendorPart}${notesPart}`;

      await this.notificationsService.sendNotification(
        title,
        body,
        ['admin', 'super_admin', 'site_manager'],
        user.id,
        {
          route: `/projects/${projectId}`,
          requestId: id,
          taskId: taskId || '',
          projectId,
          type: 'material_request',
          priority: urgency === 'urgent' || urgency === 'high' ? 'critical' : 'high',
          actorName: requesterName,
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

  private hasUploadedInvoice(
    request: Pick<MaterialRequest, 'receipt_url' | 'receipt_file_data'>,
  ): boolean {
    return (
      Boolean(request.receipt_url && request.receipt_url.trim().length > 0) ||
      Boolean(request.receipt_file_data)
    );
  }

  private isOrderLocked(
    request: Pick<MaterialRequest, 'status' | 'receipt_url' | 'receipt_file_data'>,
  ): boolean {
    return (
      request.status === MaterialRequestStatus.DELIVERED &&
      this.hasUploadedInvoice(request)
    );
  }

  async updateRequestStatus(
    id: string,
    status: MaterialRequestStatus | string,
    user: { id: string; name?: string; role?: string },
    notes?: string,
  ): Promise<MaterialRequest> {
    const request = await this.requestsRepo.findOne(buildIdFilter(id));
    if (!request) throw new NotFoundException('Material request not found');
    if (this.isOrderLocked(request)) {
      throw new BadRequestException(
        'Order status cannot be changed after delivery is recorded and the invoice is uploaded.',
      );
    }

    const update: any = { status };
    if (status === MaterialRequestStatus.APPROVED) {
      update.approved_by = user.id;
      if (!request.po_number) {
        update.po_number = `PO-${Date.now().toString(36).toUpperCase()}-${Math.floor(1000 + Math.random() * 9000)}`;
      }
      update.po_pdf_url = `/materials/requests/${id}/po-pdf`;
    } else if (status === MaterialRequestStatus.DELIVERED) {
      update.delivered_by = user.id;
      update.delivered_at = request.delivered_at || new Date();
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

    if (
      request.requested_by &&
      request.requested_by !== user.id &&
      typeof (this.notificationsService as any).sendToUsers === 'function'
    ) {
      try {
        const actorName = user.name || 'Admin';
        const projectName = populated.project?.name || 'Project';
        const areaInfo = this.formatFlatOrArea(populated);
        const qtyItem = `${populated.quantity} ${populated.unit} of ${populated.item_name}`;
        const poPart = populated.po_number ? ` (PO: ${populated.po_number})` : '';
        const notePart = notes ? ` Note: "${notes.trim()}"` : '';

        let notifTitle = `Order Updated: ${populated.item_name}`;
        let notifBody = `Your request for ${qtyItem}${areaInfo} in ${projectName} was updated to ${status} by ${actorName}.${notePart}`;
        let notifType = 'material_update';

        if (status === MaterialRequestStatus.APPROVED) {
          notifTitle = `Material Approved: ${populated.item_name}${poPart}`;
          notifBody = `${actorName} approved your request for ${qtyItem}${areaInfo} in ${projectName}${poPart}.${notePart}`;
          notifType = 'material_approved';
        } else if (status === MaterialRequestStatus.ORDERED) {
          notifTitle = `Material Ordered: ${populated.item_name}`;
          notifBody = `${qtyItem}${areaInfo} for ${projectName} has been marked as ordered by ${actorName}.${notePart}`;
          notifType = 'material_ordered';
        } else if (status === MaterialRequestStatus.REJECTED) {
          notifTitle = `Material Request Rejected: ${populated.item_name}`;
          notifBody = `${actorName} rejected your request for ${qtyItem}${areaInfo} in ${projectName}.${notePart}`;
          notifType = 'material_rejected';
        }

        await this.notificationsService.sendToUsers({
          userIds: [request.requested_by],
          title: notifTitle,
          body: notifBody,
          type: notifType,
          projectId: populated.project_id || null,
          flatId: populated.flat_id || null,
          taskId: populated.task_id || null,
          route: `/projects/${populated.project_id || ''}`,
          senderId: user.id,
          senderName: actorName,
          priority: 'high',
          channelId: 'high_importance_channel',
          metadata: {
            request_id: populated.id,
            status,
            po_number: populated.po_number || null,
            project_name: projectName,
          },
        });
      } catch (err) {
        this.logger.warn(`Failed to notify requester of status change for ${id}`, err);
      }
    }

    return populated;
  }

  async markDelivered(
    id: string,
    data: { receipt_url?: string; receipt_note?: string; file?: any },
    user: { id: string; name?: string; role?: string },
  ): Promise<MaterialRequest> {
    const request = await this.requestsRepo.findOne(buildIdFilter(id));
    if (!request) throw new NotFoundException('Material request not found');
    if (this.isOrderLocked(request)) {
      throw new BadRequestException(
        'Delivery and invoice have already been recorded for this order.',
      );
    }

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

    // ── AI Material Agent: SKU Resolution on Delivery ──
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

    const saved = await request.save();
    const [populated] = await this.populateRequests([toCleanObject(saved)]);

    // Notify admins & managers that materials arrived
    try {
      const projectName = populated.project?.name || 'Project';
      const areaInfo = this.formatFlatOrArea(populated);
      const taskTitle = populated.task?.title || populated.task_title;
      const taskStr = taskTitle ? ` for task "${taskTitle}"` : '';
      const poStr = populated.po_number ? ` (${populated.po_number})` : '';
      const actorName = user.name || 'Site Staff';
      const receiptNote = populated.receipt_note ? ` Note: "${String(populated.receipt_note).trim()}"` : '';
      const title = `📦 Materials Delivered: ${populated.quantity} ${populated.unit} ${populated.item_name} (${projectName})`;
      const body = `${populated.quantity} ${populated.unit} of ${populated.item_name} delivered${areaInfo} in ${projectName}${taskStr}${poStr}. Receipt recorded by ${actorName}.${receiptNote}`;

      await this.notificationsService.sendNotification(
        title,
        body,
        ['admin', 'super_admin', 'site_manager'],
        user.id,
        {
          route: `/projects/${populated.project_id || ''}`,
          requestId: id,
          taskId: populated.task_id || '',
          projectId: populated.project_id || '',
          type: 'material_delivered',
          actorName,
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
}
