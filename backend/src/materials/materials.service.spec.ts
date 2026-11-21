import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { MaterialsService } from './materials.service';
import { MaterialRequest, MaterialRequestStatus } from './entities/material-request.entity';
import { Vendor } from './entities/vendor.entity';
import { MaterialCatalog } from './entities/material-catalog.entity';
import { SiteInventory } from './entities/site-inventory.entity';
import { InventoryTransaction } from './entities/inventory-transaction.entity';
import { MaterialInvoice } from './entities/material-invoice.entity';
import { MaterialTransfer, TransferStatus } from './entities/material-transfer.entity';
import { Project } from '../projects/entities/project.entity';
import { Flat } from '../flats/entities/flat.entity';
import { User } from '../users/entities/user.entity';
import { Task } from '../tasks/entities/task.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { PoPdfService } from './po-pdf.service';
import { ForbiddenException, NotFoundException } from '@nestjs/common';

function makeQuery<T>(val: T) {
  const p = Promise.resolve(val);
  return Object.assign(p, {
    lean: () => ({
      exec: () => Promise.resolve(val),
    }),
    exec: () => Promise.resolve(val),
  });
}

function extractIdFromQuery(query: any): string | null {
  if (!query) return null;
  if (typeof query.id === 'string') return query.id;
  if (query.$or && Array.isArray(query.$or)) {
    for (const part of query.$or) {
      if (part.id) return String(part.id);
      if (part._id) return String(part._id);
    }
  }
  return null;
}

describe('MaterialsService', () => {
  let service: MaterialsService;
  let mockRequestsRepo: any;
  let mockVendorsRepo: any;
  let mockCatalogRepo: any;
  let mockSiteInventoryRepo: any;
  let mockInventoryTransactionsRepo: any;
  let mockInvoicesRepo: any;
  let mockTransfersRepo: any;
  let mockProjectsRepo: any;
  let mockFlatsRepo: any;
  let mockUsersRepo: any;
  let mockTasksRepo: any;
  let mockNotificationsService: any;
  let mockPoPdfService: any;

  // In-memory stores for realistic stateful lifecycle tests
  let inventoryStore: Map<string, any>;
  let transactionStore: any[];
  let transferStore: Map<string, any>;
  let invoiceStore: Map<string, any>;
  let requestStore: Map<string, any>;

  beforeEach(async () => {
    inventoryStore = new Map();
    transactionStore = [];
    transferStore = new Map();
    invoiceStore = new Map();
    requestStore = new Map();

    mockRequestsRepo = function (data: any) {
      const doc = {
        ...data,
        id: data.id || `req-${Date.now()}-${Math.random()}`,
        save: jest.fn().mockImplementation(function () {
          requestStore.set(this.id, this);
          return Promise.resolve(this);
        }),
        toObject: function () {
          return { ...this };
        },
      };
      return doc;
    };
    mockRequestsRepo.find = jest.fn().mockReturnValue({
      sort: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockImplementation(() => Promise.resolve(Array.from(requestStore.values()))),
        }),
      }),
    });
    mockRequestsRepo.findOne = jest.fn().mockImplementation((query: any) => {
      let doc: any = null;
      if (query.client_sync_id) {
        for (const d of requestStore.values()) {
          if (d.client_sync_id === query.client_sync_id) {
            doc = d;
            break;
          }
        }
      } else {
        const targetId = extractIdFromQuery(query);
        if (targetId) {
          doc = requestStore.get(targetId) || null;
        }
      }
      return makeQuery(doc);
    });
    mockRequestsRepo.findOneAndUpdate = jest.fn().mockImplementation((query: any, update: any) => {
      const targetId = extractIdFromQuery(query);
      const doc = targetId ? requestStore.get(targetId) : null;
      if (doc) {
        const fieldsToSet = update.$set || update;
        Object.assign(doc, fieldsToSet);
        return makeQuery(doc);
      }
      return makeQuery(null);
    });
    mockRequestsRepo.findOneAndDelete = jest.fn();

    mockVendorsRepo = {
      find: jest.fn().mockReturnValue({
        sort: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue([]) }),
        }),
      }),
      findOne: jest.fn().mockResolvedValue(null),
    };

    mockCatalogRepo = function (data: any) {
      return {
        ...data,
        id: data.id || `cat-${Date.now()}`,
        save: jest.fn().mockResolvedValue(data),
      };
    };
    mockCatalogRepo.countDocuments = jest.fn().mockResolvedValue(0);
    mockCatalogRepo.insertMany = jest.fn().mockResolvedValue([]);
    const sampleCatalog = [
      { id: 'sku-cement', name: 'Cement PPC (Ultratech / Ambuja)', category: 'Cement & Concrete', default_unit: 'Bags' },
      { id: 'sku-steel-12', name: 'TMT Steel Fe 550D - 12mm', category: 'Steel & Metals', default_unit: 'Kg' },
    ];
    mockCatalogRepo.find = jest.fn().mockImplementation(() => {
      const q = makeQuery(sampleCatalog);
      (q as any).sort = jest.fn().mockReturnValue(makeQuery(sampleCatalog));
      return q;
    });

    mockSiteInventoryRepo = {
      find: jest.fn().mockImplementation((query: any) => ({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockImplementation(() => {
            const results = Array.from(inventoryStore.values()).filter(
              (item) => !query.project_id || item.project_id === query.project_id,
            );
            return Promise.resolve(results);
          }),
        }),
      })),
      findOne: jest.fn().mockImplementation((query: any) => {
        const key = `${query.project_id}_${query.material_sku_id}`;
        const doc = inventoryStore.get(key) || null;
        return makeQuery(doc);
      }),
      findOneAndUpdate: jest.fn().mockImplementation((query: any, update: any, options: any) => {
        const key = `${query.project_id}_${query.material_sku_id}`;
        let item = inventoryStore.get(key);
        if (!item && options?.upsert) {
          item = {
            id: `inv-${Date.now()}-${Math.random()}`,
            project_id: query.project_id,
            material_sku_id: query.material_sku_id,
            current_qty: 0,
            low_stock_threshold: update.$setOnInsert?.low_stock_threshold || 10,
          };
          inventoryStore.set(key, item);
        }
        if (item && update.$inc) {
          item.current_qty = (item.current_qty || 0) + (update.$inc.current_qty || 0);
        }
        return makeQuery(item);
      }),
    };

    mockInventoryTransactionsRepo = function (data: any) {
      const doc = {
        ...data,
        id: `tx-${Date.now()}-${Math.random()}`,
        save: jest.fn().mockImplementation(function () {
          transactionStore.push(this);
          return Promise.resolve(this);
        }),
      };
      return doc;
    };
    mockInventoryTransactionsRepo.findOne = jest.fn().mockImplementation((query: any) => {
      let found: any = null;
      if (query.client_sync_id) {
        found = transactionStore.find((t) => t.client_sync_id === query.client_sync_id) || null;
      }
      return makeQuery(found);
    });
    mockInventoryTransactionsRepo.find = jest.fn().mockReturnValue({
      sort: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockImplementation(() => Promise.resolve(transactionStore)),
        }),
      }),
    });

    mockInvoicesRepo = function (data: any) {
      const doc = {
        ...data,
        id: `inv-bill-${Date.now()}`,
        save: jest.fn().mockImplementation(function () {
          invoiceStore.set(this.id, this);
          return Promise.resolve(this);
        }),
      };
      return doc;
    };
    mockInvoicesRepo.findOne = jest.fn().mockImplementation((query: any) => {
      let found: any = null;
      if (query.client_sync_id) {
        for (const doc of invoiceStore.values()) {
          if (doc.client_sync_id === query.client_sync_id) {
            found = doc;
            break;
          }
        }
      }
      return makeQuery(found);
    });
    mockInvoicesRepo.find = jest.fn().mockReturnValue({
      sort: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockImplementation(() => Promise.resolve(Array.from(invoiceStore.values()))),
        }),
      }),
    });

    mockTransfersRepo = function (data: any) {
      const doc = {
        ...data,
        id: `transfer-${Date.now()}`,
        status: data.status || TransferStatus.IN_TRANSIT,
        save: jest.fn().mockImplementation(function () {
          transferStore.set(this.id, this);
          return Promise.resolve(this);
        }),
      };
      return doc;
    };
    mockTransfersRepo.findOne = jest.fn().mockImplementation((query: any) => {
      let doc: any = null;
      if (query.client_sync_id) {
        for (const d of transferStore.values()) {
          if (d.client_sync_id === query.client_sync_id) {
            doc = d;
            break;
          }
        }
      } else {
        const targetId = extractIdFromQuery(query);
        if (targetId) {
          doc = transferStore.get(targetId) || null;
        }
      }
      return makeQuery(doc);
    });
    mockTransfersRepo.find = jest.fn().mockReturnValue({
      sort: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockImplementation(() => Promise.resolve(Array.from(transferStore.values()))),
        }),
      }),
    });

    mockProjectsRepo = {
      find: jest.fn().mockReturnValue({ select: jest.fn().mockReturnValue({ lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue([{ id: 'proj-1', name: 'Tower A' }, { id: 'proj-2', name: 'Tower B' }]) }) }) }),
      findOne: jest.fn().mockReturnValue({ lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue({ id: 'proj-1', name: 'Tower A', address: 'Plot 42' }) }) }),
    };
    mockFlatsRepo = { find: jest.fn().mockReturnValue({ select: jest.fn().mockReturnValue({ lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue([]) }) }) }), findOne: jest.fn().mockReturnValue({ lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue(null) }) }) };
    mockUsersRepo = { find: jest.fn().mockReturnValue({ select: jest.fn().mockReturnValue({ lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue([]) }) }) }), findOne: jest.fn().mockReturnValue({ lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue({ id: 'user-1', name: 'Raj' }) }) }) };
    mockTasksRepo = {
      findOne: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'task-1',
            title: 'Slab Casting Level 2',
            project_id: 'proj-1',
            assigned_to: 'user-1',
            assigned_user_ids: ['user-1'],
          }),
        }),
      }),
      find: jest.fn().mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue([]) }),
        }),
      }),
    };
    mockNotificationsService = { sendNotification: jest.fn().mockResolvedValue(undefined) };
    mockPoPdfService = {
      generatePurchaseOrderPdf: jest.fn().mockResolvedValue(Buffer.from('MOCK_PDF_STREAM')),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        MaterialsService,
        { provide: getModelToken(MaterialRequest.name), useValue: mockRequestsRepo },
        { provide: getModelToken(Vendor.name), useValue: mockVendorsRepo },
        { provide: getModelToken(MaterialCatalog.name), useValue: mockCatalogRepo },
        { provide: getModelToken(SiteInventory.name), useValue: mockSiteInventoryRepo },
        { provide: getModelToken(InventoryTransaction.name), useValue: mockInventoryTransactionsRepo },
        { provide: getModelToken(MaterialInvoice.name), useValue: mockInvoicesRepo },
        { provide: getModelToken(MaterialTransfer.name), useValue: mockTransfersRepo },
        { provide: getModelToken(Project.name), useValue: mockProjectsRepo },
        { provide: getModelToken(Flat.name), useValue: mockFlatsRepo },
        { provide: getModelToken(User.name), useValue: mockUsersRepo },
        { provide: getModelToken(Task.name), useValue: mockTasksRepo },
        { provide: NotificationsService, useValue: mockNotificationsService },
        { provide: PoPdfService, useValue: mockPoPdfService },
      ],
    }).compile();

    service = module.get<MaterialsService>(MaterialsService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  // ─────────────────────────────────────────────────────────────
  // Phase 3 End-to-End Lifecycle Test
  // ─────────────────────────────────────────────────────────────
  describe('Phase 3 End-to-End Inventory & Transfer Lifecycle', () => {
    it('executes full sequence: Request -> PO Generation -> 2-Photo Gate Delivery -> Consumption -> Transfer Out -> Transfer Receipt', async () => {
      // 1. Request 100 Cement Bags on Site A (proj-1)
      const request = await service.createRequest(
        {
          projectId: 'proj-1',
          taskId: 'task-1',
          materialSkuId: 'sku-cement',
          itemName: 'Cement PPC (Ultratech / Ambuja)',
          quantity: 100,
          unit: 'Bags',
          category: 'Cement & Concrete',
          client_sync_id: 'sync-req-1001',
        },
        { id: 'user-1', name: 'Site Manager Raj', role: 'site_manager' },
      );

      expect(request).toBeDefined();
      expect(request.quantity).toBe(100);
      expect(request.material_sku_id).toBe('sku-cement');
      expect(request.status).toBe(MaterialRequestStatus.PENDING);

      // Verify idempotent request deduplication
      const duplicateRequest = await service.createRequest(
        {
          projectId: 'proj-1',
          taskId: 'task-1',
          materialSkuId: 'sku-cement',
          itemName: 'Cement PPC',
          quantity: 100,
          client_sync_id: 'sync-req-1001',
        },
        { id: 'user-1', name: 'Site Manager Raj', role: 'site_manager' },
      );
      expect(duplicateRequest.id).toBe(request.id);

      // 2. Approve Request -> Verify PO Number and PO PDF URL are automatically generated
      const approved = await service.updateRequestStatus(
        request.id,
        MaterialRequestStatus.APPROVED,
        { id: 'admin-1', name: 'Project Admin', role: 'admin' },
        'Approved for foundation slab work',
      );

      expect(approved.status).toBe(MaterialRequestStatus.APPROVED);
      expect(approved.po_number).toBeDefined();
      expect(approved.po_number).toMatch(/^PO-[A-Z0-9]+-[A-Z0-9]+$/);
      expect(approved.po_pdf_url).toBe(`/materials/requests/${request.id}/po-pdf`);

      // 3. Receive 98 good + 2 damaged bags with Challan photo (2-Photo Gate Check)
      const deliveryResult = await service.receiveDelivery(
        {
          project_id: 'proj-1',
          material_sku_id: 'sku-cement',
          request_id: request.id,
          qty_received: 98,
          qty_damaged: 2,
          invoice_number: 'GST-INV-2026-908',
          bill_image_url: 'https://cloudinary.com/bill-gate-photo.jpg',
          delivery_photo_url: 'https://cloudinary.com/truck-unloading.jpg',
          notes: '2 bags split at lorry tailgate',
          client_sync_id: 'sync-gate-check-001',
        },
        { id: 'user-1', name: 'Site Manager Raj' },
      );

      expect(deliveryResult.inventory.current_qty).toBe(98);
      expect(deliveryResult.invoice).toBeDefined();
      expect(deliveryResult.invoice.qty_received).toBe(98);
      expect(deliveryResult.invoice.qty_damaged).toBe(2);
      expect(deliveryResult.invoice.bill_image_url).toBe('https://cloudinary.com/bill-gate-photo.jpg');

      // Assert Site A stock is now 98
      const siteAStock = await service.getSiteInventory('proj-1');
      const cementStockA = siteAStock.find((item: any) => item.material_sku_id === 'sku-cement');
      expect(cementStockA).toBeDefined();
      expect(cementStockA.current_qty).toBe(98);

      // 4. Consume 20 bags on Task
      const consumeResult = await service.logConsumption(
        {
          project_id: 'proj-1',
          material_sku_id: 'sku-cement',
          qty: 20,
          task_id: 'task-1',
          notes: 'Used in Level 2 beam concrete pour',
          client_sync_id: 'sync-consume-001',
        },
        { id: 'user-1', name: 'Site Manager Raj' },
      );

      expect(consumeResult.inventory.current_qty).toBe(78);
      expect(consumeResult.transaction.qty_delta).toBe(-20);

      // 5. Transfer 30 bags from Site A (proj-1) to Site B (proj-2)
      const transferResult = await service.transferStock(
        {
          from_project_id: 'proj-1',
          to_project_id: 'proj-2',
          material_sku_id: 'sku-cement',
          qty: 30,
          vehicle_number: 'WB 19 AF 8821',
          driver_name: 'Harish Kumar',
          challan_photo_url: 'https://cloudinary.com/challan-wb19.jpg',
          client_sync_id: 'sync-transfer-001',
        },
        { id: 'user-1', name: 'Site Manager Raj' },
      );

      expect(transferResult).toBeDefined();
      expect(transferResult.transfer.status).toBe(TransferStatus.IN_TRANSIT);
      expect(transferResult.transfer.qty).toBe(30);

      // Verify Site A stock decremented by 30 (78 - 30 = 48)
      const siteAStockAfterTransfer = await service.getSiteInventory('proj-1');
      const cementAfterTransfer = siteAStockAfterTransfer.find((item: any) => item.material_sku_id === 'sku-cement');
      expect(cementAfterTransfer.current_qty).toBe(48);

      // 6. Confirm Receipt of Transfer at Site B (proj-2)
      const receiptResult = await service.confirmTransferReceipt(
        transferResult.transfer.id,
        { id: 'user-2', name: 'Site Manager Priya' },
        'sync-receipt-confirm-001',
      );

      expect(receiptResult.transfer.status).toBe(TransferStatus.RECEIVED);
      expect(receiptResult.transfer.received_by).toBe('user-2');

      // Assert Site B now has 30 bags in stock
      const siteBStock = await service.getSiteInventory('proj-2');
      const cementStockB = siteBStock.find((item: any) => item.material_sku_id === 'sku-cement');
      expect(cementStockB).toBeDefined();
      expect(cementStockB.current_qty).toBe(30);

      // Final ledger assertion: Site A remains 48, Site B is 30
      const finalA = await service.getSiteInventory('proj-1');
      expect(finalA.find((i: any) => i.material_sku_id === 'sku-cement').current_qty).toBe(48);
    });

    it('rejects transfer if source site has insufficient stock', async () => {
      // Trying to transfer 500 when Site A has only 0
      await expect(
        service.transferStock(
          {
            from_project_id: 'proj-1',
            to_project_id: 'proj-2',
            material_sku_id: 'sku-steel-12',
            qty: 500,
          },
          { id: 'user-1', name: 'Site Manager Raj' },
        ),
      ).rejects.toThrow(ForbiddenException);
    });

    it('prevents duplicate transfer receipt confirmation idempotently', async () => {
      // Create a transfer directly in store
      const transferDoc = {
        id: 'transfer-already-received',
        from_project_id: 'proj-1',
        to_project_id: 'proj-2',
        material_sku_id: 'sku-cement',
        qty: 10,
        status: TransferStatus.RECEIVED,
        save: jest.fn().mockImplementation(function () { return Promise.resolve(this); }),
      };
      transferStore.set('transfer-already-received', transferDoc);

      const result = await service.confirmTransferReceipt(
        'transfer-already-received',
        { id: 'user-2', name: 'Priya' },
      );
      expect(result.status).toBe('already_received');
    });
  });

  // ─────────────────────────────────────────────────────────────
  // Backwards Compatibility Guardrail Test
  // ─────────────────────────────────────────────────────────────
  describe('Backwards Compatibility with Legacy Requests', () => {
    it('handles legacy requests without material_sku_id smoothly', async () => {
      mockTasksRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'task-legacy',
            title: 'Custom Wooden Door Frames',
            project_id: 'proj-1',
            assigned_to: 'user-1',
            assigned_user_ids: ['user-1'],
          }),
        }),
      });

      // Legacy request with no materialSkuId
      const legacyReq = await service.createRequest(
        {
          taskId: 'task-legacy',
          itemName: 'Teak Wood Frames',
          quantity: 12,
          unit: 'Units',
          category: 'Timber & Carpentry',
        },
        { id: 'user-1', name: 'Old App Worker', role: 'viewer' },
      );

      expect(legacyReq.material_sku_id).toBeFalsy();
      expect(legacyReq.item_name).toBe('Teak Wood Frames');
      expect(legacyReq.status).toBe(MaterialRequestStatus.PENDING);

      // Transition to ORDERED
      const ordered = await service.updateRequestStatus(
        legacyReq.id,
        MaterialRequestStatus.ORDERED,
        { id: 'admin-1', name: 'Admin', role: 'admin' },
        'Ordered with local carpenter',
      );
      expect(ordered.status).toBe(MaterialRequestStatus.ORDERED);

      // Deliver via legacy markDelivered
      const delivered = await service.markDelivered(
        legacyReq.id,
        {
          receipt_url: 'https://cloudinary.com/legacy-slip.jpg',
          receipt_note: 'Received 12 door frames',
        },
        { id: 'user-1', name: 'Old App Worker', role: 'viewer' },
      );

      expect(delivered.status).toBe(MaterialRequestStatus.DELIVERED);
      expect(delivered.receipt_note).toBe('Received 12 door frames');
    });
  });

  describe('Agent 2 & Agent 4: Phase 5 Arbitrage & OCR Verification', () => {
    it('should set ocr_status to manual when GEMINI_API_KEY is not configured', async () => {
      delete process.env.GEMINI_API_KEY;

      const mockInv = {
        id: 'inv-test-1',
        project_id: 'proj-1',
        bill_image_url: 'https://example.com/bill.jpg',
        ocr_status: 'pending',
        save: jest.fn().mockResolvedValue(true),
        toObject: () => ({ id: 'inv-test-1', ocr_status: 'manual' }),
      };
      mockInvoicesRepo.findOne.mockReturnValue(makeQuery(mockInv));

      const result = await service.verifyInvoiceOcr('inv-test-1');
      expect(result.ocr_status).toBe('manual');
    });

    it('should execute arbitrage transfer when sibling project surplus is present', async () => {
      inventoryStore.set('proj-source_sku-cement', {
        id: 'inv-s1',
        project_id: 'proj-source',
        material_sku_id: 'sku-cement',
        current_qty: 120,
        low_stock_threshold: 10,
      });

      const mockReq = {
        id: 'req-arb-1',
        project_id: 'proj-destination',
        item_name: 'Cement',
        material_sku_id: 'sku-cement',
        quantity: 50,
        unit: 'bags',
        arbitrage_suggestion: {
          sibling_project_id: 'proj-source',
          sibling_project_name: 'Rupayan Aster',
          available_qty: 120,
        },
        save: jest.fn().mockResolvedValue(true),
        toObject: () => ({ id: 'req-arb-1', status: MaterialRequestStatus.ORDERED }),
      };
      mockRequestsRepo.findOne.mockReturnValue(makeQuery(mockReq));

      const res = await service.executeArbitrageTransfer('req-arb-1', { id: 'admin-1', name: 'Owner' });
      expect(res.transfer).toBeDefined();
      expect(res.message).toContain('Rupayan Aster');
    });
  });
});
