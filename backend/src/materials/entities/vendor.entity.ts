import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type VendorDocument = Vendor & Document;

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'vendors',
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
export class Vendor {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  name: string;

  @Prop({ type: String, required: true, index: true })
  category: string; // 'Marble & Tiles', 'Cement & Aggregates', 'Electrical', 'Plumbing', 'Paint', etc.

  @Prop({ type: String, required: true })
  phone: string;

  @Prop({ type: String, default: null })
  alternate_phone: string;

  @Prop({ type: String, default: null })
  contact_person: string;

  @Prop({ type: String, default: null })
  address: string;

  @Prop({ type: String, default: null })
  notes: string;

  created_at: Date;
  updated_at: Date;
}

export const VendorSchema = SchemaFactory.createForClass(Vendor);
VendorSchema.index({ category: 1, name: 1 });
