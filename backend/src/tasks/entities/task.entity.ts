import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type TaskDocument = Task & Document;

export interface TaskSubtask {
  id: string;
  title: string;
  status: TaskStatus | 'todo' | 'in_progress' | 'completed';
  order: number;
  completed_by?: string | null;
  completed_at?: Date | null;
}

export interface TaskNote {
  id: string;
  author_id: string;
  author_name: string;
  author_role: string;
  content: string;
  created_at: Date;
  needs_follow_up: boolean;
  follow_up_status: 'pending' | 'followed_up' | 'resolved';
  followed_up_by?: string | null;
  followed_up_name?: string | null;
  followed_up_at?: Date | null;
  follow_up_note?: string | null;
}

export enum TaskStatus {
  TODO = 'todo',
  IN_PROGRESS = 'in_progress',
  COMPLETED = 'completed',
}

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: 'updated_at' },
  collection: 'tasks',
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
export class Task {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ required: true })
  title: string;

  @Prop({ type: String, default: null })
  description: string;

  @Prop({ type: Object, default: {} })
  title_translations: any;

  @Prop({ type: Object, default: {} })
  description_translations: any;

  @Prop({
    type: String,
    enum: TaskStatus,
    default: TaskStatus.TODO,
  })
  status: TaskStatus;

  @Prop({ type: Date, default: null })
  due_date: Date;

  @Prop({ type: String, required: true, index: true })
  project_id: string;

  @Prop({ type: String, default: null, index: true })
  flat_id: string;

  @Prop({ type: String, default: null, index: true })
  assigned_to: string;

  @Prop({ type: [String], default: [], index: true })
  assigned_user_ids: string[];

  @Prop({ type: String, default: null, index: true })
  created_by: string;

  @Prop({ type: String, default: null, index: true })
  completed_by: string;

  @Prop({ type: Date, default: null })
  completed_at: Date;

  @Prop({ type: String, default: 'medium' })
  priority: string; // 'low' | 'medium' | 'high'

  @Prop({ type: String, default: null, index: true })
  milestone_id: string;

  @Prop({ type: String, default: null })
  milestone_name: string;

  @Prop({ type: String, default: 'flat' })
  area_type: string; // 'flat' | 'common_area'

  @Prop({ type: String, default: null })
  area_name: string;

  @Prop({ type: Array, default: [] })
  subtasks: TaskSubtask[];

  @Prop({ type: Array, default: [] })
  notes: TaskNote[];

  @Prop({ type: Boolean, default: false, index: true })
  needs_follow_up: boolean;

  @Prop({ type: String, default: null, index: true })
  prerequisite_task_id?: string;

  @Prop({ type: Number, min: 0, max: 100, default: 0 })
  progress_pct: number;

  @Prop({ type: Number, required: false })
  target_qty?: number;

  @Prop({ type: Number, default: 0 })
  completed_qty: number;

  @Prop({ type: String, required: false })
  unit?: string;

  @Prop({
    type: String,
    enum: ['material_shortage', 'labour', 'design', 'weather', 'other'],
    required: false,
  })
  blocker_category?: string;

  @Prop({ type: String, required: false, index: { unique: true, sparse: true } })
  client_sync_id?: string;

  created_at: Date;
  updated_at: Date;

  // Virtual relation holders attached by service for frontend
  project?: any;
  flat?: any;
  assignee?: any;
  assignees?: any[];
  createdBy?: any;
  completedBy?: any;
}

export const TaskSchema = SchemaFactory.createForClass(Task);
TaskSchema.index({ project_id: 1, created_at: -1 });
TaskSchema.index({ project_id: 1, flat_id: 1 });
TaskSchema.index({ project_id: 1, milestone_id: 1 });
TaskSchema.index({ project_id: 1, needs_follow_up: 1 });
TaskSchema.index({ assigned_to: 1, created_at: -1 });
TaskSchema.index({ assigned_user_ids: 1, created_at: -1 });
