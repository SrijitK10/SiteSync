import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type InventoryTransactionDocument = InventoryTransaction & Document;

export enum InventoryTransactionType {
  RECEIVED = 'received',
  CONSUMED = 'consumed',
  TRANSFER_OUT = 'transfer_out',
  TRANSFER_IN = 'transfer_in',
  ADJUSTMENT = 'adjustment',
}

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: false },
  collection: 'inventory_transactions',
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
export class InventoryTransaction {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  project_id: string;

  @Prop({ required: true, index: true })
  material_sku_id: string;

  @Prop({ type: String, enum: InventoryTransactionType, required: true, index: true })
  type: InventoryTransactionType;

  @Prop({ type: Number, required: true })
  qty_delta: number;

  @Prop({ type: String, default: null, index: true })
  linked_task_id?: string;

  @Prop({ type: String, default: null, index: true })
  linked_flat_id?: string;

  @Prop({ type: String, default: null, index: true })
  linked_request_id?: string;

  @Prop({ type: String, default: null, index: true })
  linked_transfer_id?: string;

  @Prop({ type: String, default: null })
  notes?: string;

  @Prop({ type: String, required: true, index: true })
  logged_by: string;

  @Prop({ type: String, required: false, index: { unique: true, sparse: true } })
  client_sync_id?: string;

  created_at: Date;

  // Virtual relations
  sku?: any;
  project?: any;
  loggedByUser?: any;
  task?: any;
  flat?: any;
}

export const InventoryTransactionSchema = SchemaFactory.createForClass(InventoryTransaction);
InventoryTransactionSchema.index({ project_id: 1, created_at: -1 });
InventoryTransactionSchema.index({ project_id: 1, material_sku_id: 1 });
InventoryTransactionSchema.index({ linked_task_id: 1, created_at: -1 });
