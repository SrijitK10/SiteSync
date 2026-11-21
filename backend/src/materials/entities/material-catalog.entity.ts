import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type MaterialCatalogDocument = MaterialCatalog & Document;

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'material_catalog',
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
export class MaterialCatalog {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  name: string;

  @Prop({ required: true, index: true })
  category: string;

  @Prop({ required: true, default: 'units' })
  default_unit: string;

  @Prop({ type: String, default: 'category' })
  icon_key: string;

  @Prop({ type: Number, default: 0 })
  standard_rate_inr: number;

  @Prop({ type: Boolean, default: true, index: true })
  is_active: boolean;

  created_at: Date;
  updated_at: Date;
}

export const MaterialCatalogSchema = SchemaFactory.createForClass(MaterialCatalog);
MaterialCatalogSchema.index({ category: 1, name: 1 });
