import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { MaterialsService } from './materials.service';
import { MaterialRequest, MaterialRequestStatus } from './entities/material-request.entity';
import { Vendor } from './entities/vendor.entity';
import { MaterialCatalog } from './entities/material-catalog.entity';
import { Project } from '../projects/entities/project.entity';
import { Flat } from '../flats/entities/flat.entity';
import { User } from '../users/entities/user.entity';
import { Task } from '../tasks/entities/task.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { PoPdfService } from './po-pdf.service';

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
  let mockProjectsRepo: any;
  let mockFlatsRepo: any;
  let mockUsersRepo: any;
  let mockTasksRepo: any;
  let mockNotificationsService: any;
  let mockPoPdfService: any;

  // In-memory stores for realistic stateful lifecycle tests
  let requestStore: Map<string, any>;

  beforeEach(async () => {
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
      expect(mockNotificationsService.sendNotification).toHaveBeenCalledWith(
        expect.stringContaining('Tower A'),
        expect.stringContaining('Tower A'),
        ['admin', 'super_admin', 'site_manager'],
        'user-1',
        expect.objectContaining({ type: 'material_delivered' }),
        'proj-1',
      );
    });

    it('locks order status once delivered and invoice is uploaded', async () => {
      const lockedReq = {
        id: 'req-locked',
        status: MaterialRequestStatus.DELIVERED,
        receipt_url: 'https://cloudinary.com/invoice.jpg',
        receipt_file_data: null,
      };
      mockRequestsRepo.findOne.mockResolvedValueOnce(lockedReq);

      await expect(
        service.updateRequestStatus(
          'req-locked',
          MaterialRequestStatus.ORDERED,
          { id: 'admin-1', name: 'Admin', role: 'admin' },
        ),
      ).rejects.toThrow('Order status cannot be changed after delivery is recorded and the invoice is uploaded.');

      mockRequestsRepo.findOne.mockResolvedValueOnce(lockedReq);
      await expect(
        service.markDelivered(
          'req-locked',
          { receipt_url: 'https://cloudinary.com/other.jpg' },
          { id: 'admin-1', name: 'Admin', role: 'admin' },
        ),
      ).rejects.toThrow('Delivery and invoice have already been recorded for this order.');
    });

    it('allows attaching an invoice when delivered without an invoice, then locks', async () => {
      const deliveredWithoutInvoice: any = {
        id: 'req-no-invoice',
        status: MaterialRequestStatus.DELIVERED,
        item_name: 'River Sand',
        category: 'Aggregates',
        unit: 'CFT',
        quantity: 100,
        project_id: 'proj-1',
        receipt_url: null,
        receipt_file_data: null,
        save: jest.fn().mockImplementation(function (this: any) {
          return Promise.resolve({ ...this, _id: 'req-no-invoice' });
        }),
      };
      mockRequestsRepo.findOne.mockResolvedValueOnce(deliveredWithoutInvoice);

      const updated = await service.markDelivered(
        'req-no-invoice',
        { receipt_url: 'https://cloudinary.com/invoice-added.jpg' },
        { id: 'admin-1', name: 'Admin', role: 'admin' },
      );

      expect(updated.status).toBe(MaterialRequestStatus.DELIVERED);
      expect(deliveredWithoutInvoice.receipt_url).toBe('https://cloudinary.com/invoice-added.jpg');

      mockRequestsRepo.findOne.mockResolvedValueOnce(deliveredWithoutInvoice);
      await expect(
        service.updateRequestStatus(
          'req-no-invoice',
          MaterialRequestStatus.PENDING,
          { id: 'admin-1', name: 'Admin', role: 'admin' },
        ),
      ).rejects.toThrow('Order status cannot be changed after delivery is recorded and the invoice is uploaded.');
    });
  });
});
