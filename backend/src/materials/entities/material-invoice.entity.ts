import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type MaterialInvoiceDocument = MaterialInvoice & Document;

export enum InvoiceOcrStatus {
  PENDING = 'pending',
  VERIFIED = 'verified',
  MISMATCH_FLAGGED = 'mismatch_flagged',
  MANUAL = 'manual',
}

export enum InvoicePaymentStatus {
  PENDING = 'pending',
  PAID = 'paid',
  DISPUTED = 'disputed',
}

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'material_invoices',
  toJSON: {
    virtuals: true,
    transform: (_doc, ret: any) => {
      ret.id = ret.id || ret._id?.toString();
      delete ret.__v;
      return ret;
    },
  },
  toObject: {
    virtuals: true,
    transform: (_doc, ret: any) => {
      ret.id = ret.id || ret._id?.toString();
      delete ret.__v;
      return ret;
    },
  },
})
export class MaterialInvoice {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  project_id: string;

  @Prop({ type: String, default: null, index: true })
  material_request_id?: string;

  @Prop({ type: String, default: null, index: true })
  vendor_id?: string;

  @Prop({ type: String, default: null })
  vendor_name?: string;

  @Prop({ type: String, default: null })
  invoice_no?: string;

  @Prop({ required: true })
  bill_image_url: string; // Photo 1: Mandatory GST Invoice / Delivery Challan

  @Prop({ type: String, default: null })
  delivery_photo_url?: string; // Photo 2: Optional material/truck photo

  @Prop({ required: true, index: true })
  uploaded_by: string;

  @Prop({ type: Number, default: 0 })
  qty_received: number;

  @Prop({ type: Number, default: 0 })
  qty_damaged: number;

  @Prop({ type: Object, default: {} })
  ocr_extracted: {
    vendor_name?: string;
    invoice_no?: string;
    gstin?: string;
    unit_rate?: number;
    total_amount?: number;
    line_items?: any[];
  };

  @Prop({ type: String, enum: InvoiceOcrStatus, default: InvoiceOcrStatus.PENDING, index: true })
  ocr_status: InvoiceOcrStatus;

  @Prop({ type: String, default: null })
  mismatch_note?: string;

  @Prop({ type: String, enum: InvoicePaymentStatus, default: InvoicePaymentStatus.PENDING, index: true })
  payment_status: InvoicePaymentStatus;

  @Prop({ type: Date, default: () => new Date() })
  received_at: Date;

  @Prop({ type: String, required: false, index: { unique: true, sparse: true } })
  client_sync_id?: string;

  created_at: Date;
  updated_at: Date;

  // Virtual relations
  project?: any;
  vendor?: any;
  materialRequest?: any;
  uploadedByUser?: any;
}

export const MaterialInvoiceSchema = SchemaFactory.createForClass(MaterialInvoice);
MaterialInvoiceSchema.index({ project_id: 1, created_at: -1 });
MaterialInvoiceSchema.index({ project_id: 1, payment_status: 1 });
MaterialInvoiceSchema.index({ material_request_id: 1 });
