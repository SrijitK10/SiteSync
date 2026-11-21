import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type DailyDigestDocument = DailyDigest & Document;

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: false },
  collection: 'daily_digests',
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
export class DailyDigest {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true, index: true })
  date: string; // YYYY-MM-DD

  @Prop({ required: true })
  title: string;

  @Prop({ required: true })
  summary: string;

  @Prop({
    type: {
      total_crew: { type: Number, default: 0 },
      tasks_completed: { type: Number, default: 0 },
      photos_uploaded: { type: Number, default: 0 },
      active_sites: { type: Number, default: 0 },
      open_blockers: { type: Number, default: 0 },
      pending_pos: { type: Number, default: 0 },
    },
    _id: false,
    default: () => ({
      total_crew: 0,
      tasks_completed: 0,
      photos_uploaded: 0,
      active_sites: 0,
      open_blockers: 0,
      pending_pos: 0,
    }),
  })
  metrics: {
    total_crew: number;
    tasks_completed: number;
    photos_uploaded: number;
    active_sites: number;
    open_blockers: number;
    pending_pos: number;
  };

  @Prop({ type: [String], default: [] })
  top_risks: string[];

  @Prop({ type: [Object], default: [] })
  site_summaries: Array<{
    project_id: string;
    project_name: string;
    crew_count: number;
    tasks_completed: number;
    photos_uploaded: number;
    risks: string[];
  }>;

  created_at: Date;
}

export const DailyDigestSchema = SchemaFactory.createForClass(DailyDigest);
DailyDigestSchema.index({ date: -1, created_at: -1 });
