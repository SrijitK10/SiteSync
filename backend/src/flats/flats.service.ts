import { Injectable, NotFoundException, ConflictException, BadRequestException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { randomUUID } from 'crypto';
import { FlatDocument, Flat } from './entities/flat.entity';
import { TaskDocument, Task } from '../tasks/entities/task.entity';
import { buildIdFilter, buildIdsFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

@Injectable()
export class FlatsService {
  constructor(
    @InjectModel(Flat.name)
    private flatsRepo: Model<FlatDocument>,
    @InjectModel(Task.name)
    private tasksRepo: Model<TaskDocument>,
  ) {}

  async findAllByProject(projectId: string): Promise<Flat[]> {
    const flats = await this.flatsRepo
      .find({ project_id: projectId })
      .sort({ flat_number: 1 })
      .lean()
      .exec();
    return toCleanObjects<Flat>(flats);
  }

  async create(projectId: string, flatNumber: string, category: string = 'flat'): Promise<Flat> {
    const trimmed = (flatNumber || '').trim();
    if (!trimmed) throw new ConflictException('Area or Flat name is required');

    const existing = await this.flatsRepo.findOne({
      project_id: projectId,
      flat_number: trimmed,
    }).lean().exec();

    if (existing) throw new ConflictException('This flat or common area already exists in this project');

    const flat = new this.flatsRepo({
      id: randomUUID(),
      flat_number: trimmed,
      project_id: projectId,
      is_completed: false,
      category: category || 'flat',
    });
    const saved = await flat.save();
    return toCleanObject<Flat>(saved);
  }

  async seedCommonAreas(projectId: string): Promise<Flat[]> {
    const defaultAreas = [
      'Roof / Terrace',
      'Garage / Parking',
      'Lift & Machine Room',
      'Lobby & Staircase',
      'Boundary & External Facade',
    ];

    const results: Flat[] = [];
    for (const area of defaultAreas) {
      const existing = await this.flatsRepo.findOne({
        project_id: projectId,
        flat_number: area,
      }).lean().exec();

      if (!existing) {
        const item = new this.flatsRepo({
          id: randomUUID(),
          flat_number: area,
          project_id: projectId,
          is_completed: false,
          category: 'common_area',
        });
        const saved = await item.save();
        results.push(toCleanObject<Flat>(saved));
      }
    }
    return results;
  }

  async toggleCompleted(id: string, isCompleted: boolean): Promise<Flat> {
    const flat = await this.flatsRepo
      .findOneAndUpdate(
        buildIdFilter(id),
        { $set: { is_completed: isCompleted } },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();

    if (!flat) throw new NotFoundException('Flat not found');
    return toCleanObject<Flat>(flat);
  }

  async remove(id: string): Promise<void> {
    const result = await this.flatsRepo.findOneAndDelete(buildIdFilter(id)).exec();
    if (!result) throw new NotFoundException('Flat not found');
  }

  async replicateTasksToFlats(
    sourceFlatId: string,
    targetFlatIds: string[],
    userId?: string,
  ): Promise<{ replicatedTasksCount: number; targetFlatsCount: number }> {
    if (!targetFlatIds || !targetFlatIds.length) {
      throw new BadRequestException('At least one target flat must be selected');
    }

    const sourceTasks = await this.tasksRepo
      .find({ flat_id: sourceFlatId })
      .lean()
      .exec();

    if (!sourceTasks.length) {
      return { replicatedTasksCount: 0, targetFlatsCount: targetFlatIds.length };
    }

    const targetFlats = await this.flatsRepo
      .find(buildIdsFilter(targetFlatIds))
      .lean()
      .exec();

    let count = 0;
    const newTasks: any[] = [];
    for (const targetFlat of targetFlats) {
      for (const st of sourceTasks) {
        let cleanTitle = st.title;
        const prefixMatch = cleanTitle.match(/^Flat\s+[^:]+:\s*(.+)$/i);
        if (prefixMatch) {
          cleanTitle = prefixMatch[1];
        }

        newTasks.push({
          id: randomUUID(),
          project_id: targetFlat.project_id,
          flat_id: targetFlat.id,
          area_name: targetFlat.flat_number,
          area_type: targetFlat.category || 'flat',
          title: `${targetFlat.flat_number}: ${cleanTitle}`,
          description: st.description || null,
          priority: st.priority || 'medium',
          status: 'todo',
          milestone_id: st.milestone_id || null,
          milestone_name: st.milestone_name || null,
          subtasks: Array.isArray(st.subtasks)
            ? st.subtasks.map((sub: any, idx: number) => ({
                id: randomUUID(),
                title: sub.title,
                order: idx + 1,
                status: 'todo',
              }))
            : [],
          created_by: userId || null,
        });
        count++;
      }
    }

    if (newTasks.length > 0) {
      await this.tasksRepo.insertMany(newTasks);
    }

    return { replicatedTasksCount: count, targetFlatsCount: targetFlats.length };
  }
}
