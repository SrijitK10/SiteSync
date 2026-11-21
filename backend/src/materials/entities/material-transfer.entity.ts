import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type MaterialTransferDocument = MaterialTransfer & Document;

export enum TransferStatus {
  IN_TRANSIT = 'in_transit',
  RECEIVED = 'received',
  CANCELLED = 'cancelled',
}

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'material_transfers',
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
export class MaterialTransfer {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  from_project_id: string;

  @Prop({ required: true, index: true })
  to_project_id: string;

  @Prop({ required: true, index: true })
  material_sku_id: string;

  @Prop({ type: Number, required: true })
  qty: number;

  @Prop({ type: String, default: null })
  challan_photo_url?: string;

  @Prop({ type: String, enum: TransferStatus, default: TransferStatus.IN_TRANSIT, index: true })
  status: TransferStatus;

  @Prop({ required: true, index: true })
  initiated_by: string;

  @Prop({ type: String, default: null, index: true })
  received_by?: string;

  @Prop({ type: Date, default: null })
  received_at?: Date;

  @Prop({ type: String, required: false, index: { unique: true, sparse: true } })
  client_sync_id?: string;

  created_at: Date;
  updated_at: Date;

  // Virtual relations
  fromProject?: any;
  toProject?: any;
  sku?: any;
  initiatedByUser?: any;
  receivedByUser?: any;
}

export const MaterialTransferSchema = SchemaFactory.createForClass(MaterialTransfer);
MaterialTransferSchema.index({ from_project_id: 1, created_at: -1 });
MaterialTransferSchema.index({ to_project_id: 1, created_at: -1 });
MaterialTransferSchema.index({ status: 1 });
