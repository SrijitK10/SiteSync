import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type SiteInventoryDocument = SiteInventory & Document;

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'site_inventory',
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
export class SiteInventory {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  project_id: string;

  @Prop({ required: true, index: true })
  material_sku_id: string;

  @Prop({ type: Number, default: 0 })
  current_qty: number;

  @Prop({ type: Number, default: 10 })
  low_stock_threshold: number;

  @Prop({ type: Date, default: () => new Date() })
  updated_at: Date;

  created_at: Date;

  // Virtual relations
  sku?: any;
  project?: any;
}

export const SiteInventorySchema = SchemaFactory.createForClass(SiteInventory);
SiteInventorySchema.index({ project_id: 1, material_sku_id: 1 }, { unique: true });
SiteInventorySchema.index({ project_id: 1, current_qty: 1 });
