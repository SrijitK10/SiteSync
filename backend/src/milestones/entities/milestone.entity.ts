import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type MilestoneDocument = Milestone & Document;

export enum MilestoneStatus {
  PENDING = 'pending',
  IN_PROGRESS = 'in_progress',
  COMPLETED = 'completed',
}

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'milestones',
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
export class Milestone {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ type: String, required: true, index: true })
  project_id: string;

  @Prop({ required: true, trim: true })
  title: string;

  @Prop({ type: String, default: null })
  description: string;

  @Prop({ type: Number, default: 0 })
  order: number;

  @Prop({
    type: String,
    enum: MilestoneStatus,
    default: MilestoneStatus.PENDING,
  })
  status: MilestoneStatus;

  @Prop({ type: Date, default: null })
  start_date: Date;

  @Prop({ type: Date, default: null })
  target_date: Date;

  @Prop({ type: Date, default: null })
  completed_at: Date;

  @Prop({ type: String, default: null })
  created_by: string;

  created_at: Date;
  updated_at: Date;

  // Virtual progress metrics populated for frontend
  total_tasks?: number;
  completed_tasks?: number;
  progress?: number;
}

export const MilestoneSchema = SchemaFactory.createForClass(Milestone);
MilestoneSchema.index({ project_id: 1, order: 1 });
MilestoneSchema.index({ project_id: 1, status: 1 });
