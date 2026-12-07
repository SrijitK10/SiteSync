import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { Document } from 'mongoose';
import { randomUUID } from 'crypto';

export type UserNotificationDocument = UserNotification & Document;

@Schema({
  timestamps: { createdAt: 'created_at', updatedAt: false },
  collection: 'user_notifications',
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
export class UserNotification {
  @Prop({ type: String, default: () => randomUUID(), index: true })
  id: string;

  @Prop({ type: String, required: true, index: true })
  user_id: string;

  @Prop({ type: String, default: 'general', index: true })
  type: string; // 'task_assigned' | 'task_reminder' | 'task_completed' | 'task_blocker' | 'general'

  @Prop({ type: String, required: true })
  title: string;

  @Prop({ type: String, required: true })
  body: string;

  @Prop({ type: String, default: null, index: true })
  project_id: string | null;

  @Prop({ type: String, default: null })
  flat_id: string | null;

  @Prop({ type: String, default: null, index: true })
  task_id: string | null;

  @Prop({ type: [String], default: [] })
  task_ids: string[];

  @Prop({ type: String, default: null })
  route: string | null;

  @Prop({ type: String, default: null })
  sender_id: string | null;

  @Prop({ type: String, default: null })
  sender_name: string | null;

  @Prop({ type: Boolean, default: false, index: true })
  is_read: boolean;

  @Prop({ type: Date, default: null })
  read_at: Date | null;

  @Prop({ type: String, default: 'sent' })
  push_status: string; // 'sent' | 'no_token' | 'failed' | 'partial'

  @Prop({ type: Object, default: {} })
  metadata: Record<string, any>;

  created_at: Date;
}

export const UserNotificationSchema = SchemaFactory.createForClass(UserNotification);
UserNotificationSchema.index({ user_id: 1, created_at: -1 });
UserNotificationSchema.index({ user_id: 1, is_read: 1, created_at: -1 });
