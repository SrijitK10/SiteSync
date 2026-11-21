import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type MaterialRequestDocument = MaterialRequest & Document;

export enum MaterialRequestUrgency {
  LOW = 'low',
  MEDIUM = 'medium',
  HIGH = 'high',
  URGENT = 'urgent',
}

export enum MaterialRequestStatus {
  PENDING = 'pending',
  APPROVED = 'approved',
  ORDERED = 'ordered',
  DELIVERED = 'delivered',
  REJECTED = 'rejected',
}

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'material_requests',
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
export class MaterialRequest {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ type: String, required: true, index: true })
  project_id: string;

  @Prop({ type: String, default: null, index: true })
  flat_id: string;

  @Prop({ type: String, default: null })
  area_name: string;

  @Prop({ type: String, default: null, index: true })
  task_id: string;

  @Prop({ required: true })
  item_name: string;

  @Prop({ type: String, default: 'General' })
  category: string;

  @Prop({ type: Number, required: true })
  quantity: number;

  @Prop({ type: String, default: 'units' })
  unit: string;

  @Prop({
    type: String,
    enum: MaterialRequestUrgency,
    default: MaterialRequestUrgency.MEDIUM,
  })
  urgency: MaterialRequestUrgency;

  @Prop({
    type: String,
    enum: MaterialRequestStatus,
    default: MaterialRequestStatus.PENDING,
    index: true,
  })
  status: MaterialRequestStatus;

  @Prop({ type: Date, default: null })
  required_by: Date;

  @Prop({ type: String, default: null })
  notes: string;

  @Prop({ type: String, default: null, index: true })
  requested_by: string;

  @Prop({ type: String, default: null, index: true })
  approved_by: string;

  @Prop({ type: String, default: null })
  vendor_id: string;

  @Prop({ type: String, default: null })
  vendor_name: string;

  @Prop({ type: String, default: null })
  task_title: string;

  @Prop({ type: String, default: null, index: true })
  delivered_by: string;

  @Prop({ type: Date, default: null })
  delivered_at: Date;

  @Prop({ type: String, default: null })
  receipt_url: string;

  @Prop({ type: String, default: null })
  receipt_note: string;

  @Prop({ type: Buffer, default: null })
  receipt_file_data: Buffer;

  @Prop({ type: String, default: null })
  receipt_mime_type: string;

  @Prop({ type: String, default: null, index: true })
  material_sku_id?: string;

  @Prop({ type: Number, required: false })
  expected_unit_rate?: number;

  @Prop({ type: Number, default: 0 })
  qty_received: number;

  @Prop({ type: Number, default: 0 })
  qty_damaged: number;

  @Prop({ type: String, required: false })
  po_number?: string;

  @Prop({ type: String, required: false })
  po_pdf_url?: string;

  @Prop({ type: Object, required: false })
  arbitrage_suggestion?: any;

  @Prop({ type: String, required: false, index: { unique: true, sparse: true } })
  client_sync_id?: string;

  created_at: Date;
  updated_at: Date;

  // Virtual relations
  project?: any;
  flat?: any;
  task?: any;
  requestedBy?: any;
  approvedBy?: any;
  deliveredBy?: any;
}

export const MaterialRequestSchema = SchemaFactory.createForClass(MaterialRequest);
MaterialRequestSchema.index({ project_id: 1, created_at: -1 });
MaterialRequestSchema.index({ project_id: 1, status: 1 });
MaterialRequestSchema.index({ task_id: 1, created_at: -1 });
MaterialRequestSchema.index({ requested_by: 1, created_at: -1 });
