import { Injectable, NotFoundException, BadRequestException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { randomUUID } from 'crypto';
import { MilestoneDocument, Milestone, MilestoneStatus } from './entities/milestone.entity';
import { TaskDocument, Task } from '../tasks/entities/task.entity';
import { buildIdFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

@Injectable()
export class MilestonesService {
  constructor(
    @InjectModel(Milestone.name)
    private milestonesRepo: Model<MilestoneDocument>,
    @InjectModel(Task.name)
    private tasksRepo: Model<TaskDocument>,
  ) {}

  async findAllByProject(projectId: string): Promise<Milestone[]> {
    if (!projectId) return [];

    const [milestones, tasks] = await Promise.all([
      this.milestonesRepo
        .find({ project_id: projectId })
        .sort({ order: 1, created_at: 1 })
        .lean()
        .exec(),
      this.tasksRepo
        .find({ project_id: projectId })
        .select('id status milestone_id milestone_name')
        .lean()
        .exec(),
    ]);

    // Map tasks to calculate metrics per milestone
    const statsMap = new Map<string, { total: number; completed: number }>();
    for (const t of tasks) {
      const mId = t.milestone_id || t.milestone_name;
      if (!mId) continue;
      const current = statsMap.get(mId) || { total: 0, completed: 0 };
      current.total += 1;
      if (t.status === 'completed') {
        current.completed += 1;
      }
      statsMap.set(mId, current);
    }

    const cleanMilestones = toCleanObjects<Milestone>(milestones);
    return cleanMilestones.map((m) => {
      // Check both by id and by title for backward compatibility
      const statsById = statsMap.get(m.id);
      const statsByTitle = statsMap.get(m.title);
      const total = (statsById?.total || 0) + (statsById ? 0 : (statsByTitle?.total || 0));
      const completed = (statsById?.completed || 0) + (statsById ? 0 : (statsByTitle?.completed || 0));
      const progress = total > 0 ? Number((completed / total).toFixed(2)) : 0;

      return {
        ...m,
        total_tasks: total,
        completed_tasks: completed,
        progress,
      };
    });
  }

  async findOne(id: string): Promise<Milestone> {
    const milestone = await this.milestonesRepo.findOne(buildIdFilter(id)).lean().exec();
    if (!milestone) throw new NotFoundException('Milestone not found');
    const clean = toCleanObject<Milestone>(milestone);

    const tasks = await this.tasksRepo
      .find({
        $or: [{ milestone_id: clean.id }, { milestone_name: clean.title }],
      })
      .select('id status')
      .lean()
      .exec();

    const total = tasks.length;
    const completed = tasks.filter((t) => t.status === 'completed').length;
    const progress = total > 0 ? Number((completed / total).toFixed(2)) : 0;

    return {
      ...clean,
      total_tasks: total,
      completed_tasks: completed,
      progress,
    };
  }

  async create(projectId: string, dto: any, userId?: string): Promise<Milestone> {
    if (!projectId) throw new BadRequestException('Project ID is required');
    const title = (dto.title || '').trim();
    if (!title) throw new BadRequestException('Milestone title is required');

    let order = dto.order;
    if (order === undefined || order === null) {
      const last = await this.milestonesRepo
        .findOne({ project_id: projectId })
        .sort({ order: -1 })
        .lean()
        .exec();
      order = last ? (last.order || 0) + 1 : 1;
    }

    const newMilestone = new this.milestonesRepo({
      id: randomUUID(),
      project_id: projectId,
      title,
      description: dto.description || null,
      order,
      status: dto.status || MilestoneStatus.PENDING,
      start_date: dto.start_date ? new Date(dto.start_date) : null,
      target_date: dto.target_date ? new Date(dto.target_date) : null,
      created_by: userId || null,
    });

    const saved = await newMilestone.save();
    return toCleanObject<Milestone>(saved);
  }

  async update(id: string, dto: any): Promise<Milestone> {
    const updates: any = {};
    if (dto.title !== undefined) updates.title = dto.title.trim();
    if (dto.description !== undefined) updates.description = dto.description;
    if (dto.order !== undefined) updates.order = Number(dto.order);
    if (dto.start_date !== undefined) {
      updates.start_date = dto.start_date ? new Date(dto.start_date) : null;
    }
    if (dto.target_date !== undefined) {
      updates.target_date = dto.target_date ? new Date(dto.target_date) : null;
    }
    if (dto.status !== undefined) {
      updates.status = dto.status;
      if (dto.status === MilestoneStatus.COMPLETED || dto.status === 'completed') {
        updates.completed_at = new Date();
      } else {
        updates.completed_at = null;
      }
    }

    const updated = await this.milestonesRepo
      .findOneAndUpdate(buildIdFilter(id), { $set: updates }, { returnDocument: 'after' })
      .lean()
      .exec();

    if (!updated) throw new NotFoundException('Milestone not found');

    // If title changed, also sync tasks milestone_name
    if (dto.title) {
      await this.tasksRepo
        .updateMany(
          { milestone_id: updated.id },
          { $set: { milestone_name: dto.title.trim() } },
        )
        .exec();
    }

    return toCleanObject<Milestone>(updated);
  }

  async remove(id: string): Promise<void> {
    const milestone = await this.milestonesRepo.findOne(buildIdFilter(id)).lean().exec();
    if (!milestone) throw new NotFoundException('Milestone not found');

    await this.milestonesRepo.deleteOne(buildIdFilter(id)).exec();

    // Unlink tasks
    await this.tasksRepo
      .updateMany(
        { $or: [{ milestone_id: milestone.id }, { milestone_name: milestone.title }] },
        { $set: { milestone_id: null, milestone_name: null } },
      )
      .exec();
  }

  async seedDefaults(projectId: string, userId?: string): Promise<Milestone[]> {
    if (!projectId) throw new BadRequestException('Project ID is required');

    const existingCount = await this.milestonesRepo.countDocuments({ project_id: projectId });
    if (existingCount > 0) {
      return this.findAllByProject(projectId);
    }

    const defaultPhases = [
      {
        title: 'Phase 1: Foundation & Substructure',
        description: 'Excavation, PCC, footing reinforcement, and plinth beam casting.',
      },
      {
        title: 'Phase 2: RCC Superstructure & Slabs',
        description: 'Columns, shear walls, beams, and floor slab shuttering and casting.',
      },
      {
        title: 'Phase 3: Brickwork & Civil Masonry',
        description: 'Internal and external AAC/brick masonry, lintels, and sill bands.',
      },
      {
        title: 'Phase 4: Concealed MEP & Waterproofing',
        description: 'Electrical conduits, plumbing stacks, wet area and sunken slab waterproofing.',
      },
      {
        title: 'Phase 5: Internal & External Plastering',
        description: 'Cement plastering, corner bead fixing, and external weather plaster.',
      },
      {
        title: 'Phase 6: Flooring, Tiling & Marble Work',
        description: 'Vitrified tiles, granite counter tops, bathroom dado, and skirting.',
      },
      {
        title: 'Phase 7: Doors, Windows & Carpentry',
        description: 'Door frames, flush doors, UPVC/aluminum windows, and hardware fixing.',
      },
      {
        title: 'Phase 8: Painting & Surface Finishing',
        description: 'Wall putty, primer coats, 2-coat emulsion painting, and exterior texture.',
      },
      {
        title: 'Phase 9: Snagging, Testing & Handover',
        description: 'Electrical fittings, sanitaryware installation, final snagging, and client handover.',
      },
    ];

    const docs = defaultPhases.map((phase, idx) => ({
      id: randomUUID(),
      project_id: projectId,
      title: phase.title,
      description: phase.description,
      order: idx + 1,
      status: idx === 0 ? MilestoneStatus.IN_PROGRESS : MilestoneStatus.PENDING,
      created_by: userId || null,
    }));

    await this.milestonesRepo.insertMany(docs);
    return this.findAllByProject(projectId);
  }
}
