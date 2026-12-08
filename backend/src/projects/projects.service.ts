import {
  Injectable,
  Logger,
  NotFoundException,
  BadRequestException,
  UnauthorizedException,
  ForbiddenException,
} from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model, Types } from 'mongoose';
import { randomUUID } from 'crypto';

import { ProjectDocument, Project } from './entities/project.entity';
import { ProjectMemberDocument, ProjectMember } from './entities/project-member.entity';
import { ProjectImageDocument, ProjectImage } from './entities/project-image.entity';
import { UserDocument, User } from '../users/entities/user.entity';
import { FlatDocument, Flat } from '../flats/entities/flat.entity';
import { MilestoneDocument, Milestone, MilestoneStatus } from '../milestones/entities/milestone.entity';
import { TaskDocument, Task, TaskStatus } from '../tasks/entities/task.entity';
import { AttendanceDocument, Attendance } from '../attendance/entities/attendance.entity';
import {
  MaterialRequestDocument,
  MaterialRequest,
  MaterialRequestStatus,
} from '../materials/entities/material-request.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { UsersService } from '../users/users.service';
import { buildIdFilter, buildIdsFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

@Injectable()
export class ProjectsService {
  private readonly logger = new Logger(ProjectsService.name);

  constructor(
    @InjectModel(Project.name)
    private projectsRepository: Model<ProjectDocument>,
    @InjectModel(ProjectMember.name)
    private membersRepository: Model<ProjectMemberDocument>,
    @InjectModel(ProjectImage.name)
    private imagesRepository: Model<ProjectImageDocument>,
    @InjectModel(User.name)
    private usersRepository: Model<UserDocument>,
    @InjectModel(Flat.name)
    private flatsRepository: Model<FlatDocument>,
    @InjectModel(Milestone.name)
    private milestonesRepository: Model<MilestoneDocument>,
    @InjectModel(Task.name)
    private tasksRepository: Model<TaskDocument>,
    @InjectModel(Attendance.name)
    private attendanceRepository: Model<AttendanceDocument>,
    @InjectModel(MaterialRequest.name)
    private materialRequestsRepository: Model<MaterialRequestDocument>,
    private readonly notificationsService: NotificationsService,
    private readonly usersService: UsersService,
  ) {}

  private async resolveActorNameSafe(userId?: string | null): Promise<string> {
    if (!userId) return 'A team member';
    try {
      const q: any = this.usersRepository.find(buildIdFilter(userId));
      const selected = typeof q?.select === 'function' ? q.select('id name') : q;
      const leaned = typeof selected?.lean === 'function' ? selected.lean() : selected;
      const users = typeof leaned?.exec === 'function' ? await leaned.exec() : await leaned;
      const name = Array.isArray(users) ? users[0]?.name : users?.name;
      return name ? String(name).trim() : 'A team member';
    } catch {
      return 'A team member';
    }
  }

  private async resolveProjectNameSafe(projectId: string): Promise<string> {
    try {
      const q: any = this.projectsRepository.findOne(buildIdFilter(projectId));
      if (!q) return 'Project';
      const selected = typeof q?.select === 'function' ? q.select('id name') : q;
      const leaned = typeof selected?.lean === 'function' ? selected.lean() : selected;
      const project = typeof leaned?.exec === 'function' ? await leaned.exec() : await leaned;
      return project?.name ? String(project.name).trim() : 'Project';
    } catch {
      return 'Project';
    }
  }

  private formatImageStageLabel(stage?: string | null): string {
    switch (String(stage || 'general').toLowerCase()) {
      case 'before':
        return 'before-work';
      case 'during':
        return 'in-progress';
      case 'after':
        return 'completed-work';
      case 'blocker':
        return 'blocker';
      default:
        return 'progress';
    }
  }

  async create(createProjectDto: any, userId: string): Promise<Project> {
    const projectId = randomUUID();
    const project = new this.projectsRepository({
      ...createProjectDto,
      id: projectId,
      created_by: userId,
    });
    const savedProject = await project.save();
    const result = toCleanObject<Project>(savedProject);

    const actorName = await this.resolveActorNameSafe(userId);
    const projectName = result.name || 'Untitled Project';
    const locationPart = result.location ? ` (${result.location})` : '';

    // Fire and forget notification
    this.notificationsService.sendNotification(
      `New Project Added: ${projectName}`,
      `${actorName} created project "${projectName}"${locationPart}.`,
      ['super_admin', 'admin'],
      userId,
      {
        route: `/projects/${result.id}`,
        type: 'project_created',
        projectId: result.id,
        actorName,
      },
      result.id,
    );

    return result;
  }

  // ── Project Listing (role-filtered with optional status) ──────────
  async findAll(userId: string, role: string, status?: string): Promise<Project[]> {
    const statusQuery: any = {};
    if (status === 'archived') {
      statusQuery.status = 'archived';
    } else if (status === 'all') {
      // no status filter
    } else {
      // default: active or legacy projects without status
      statusQuery.status = { $ne: 'archived' };
    }

    // Admins see everything
    if (role === 'super_admin' || role === 'admin') {
      const projects = await this.projectsRepository
        .find(statusQuery)
        .sort({ created_at: -1 })
        .lean()
        .exec();
      return toCleanObjects<Project>(projects);
    }

    // Non-admins only see projects they are assigned to
    const userFilter = buildIdFilter(userId);
    const userIdConditions: any[] = [{ user_id: userId }];
    if (userFilter.$or && userFilter.$or[1]?._id) {
      userIdConditions.push({ user_id: userFilter.$or[1]._id.toString() });
    }

    const memberships = await this.membersRepository
      .find({ $or: userIdConditions })
      .lean()
      .exec();

    if (!memberships || memberships.length === 0) return [];

    const projectIds = memberships.map(m => m.project_id).filter(Boolean);
    if (projectIds.length === 0) return [];

    const query = {
      ...statusQuery,
      ...buildIdsFilter(projectIds),
    };

    const projects = await this.projectsRepository
      .find(query)
      .sort({ created_at: -1 })
      .lean()
      .exec();

    return toCleanObjects<Project>(projects);
  }

  async assertProjectAccess(projectId: string, userId?: string, role?: string): Promise<void> {
    if (!userId || role === 'super_admin' || role === 'admin') {
      return;
    }
    const userFilter = buildIdFilter(userId);
    const userIdConditions: any[] = [{ user_id: userId }];
    if (userFilter.$or && userFilter.$or[1]?._id) {
      userIdConditions.push({ user_id: userFilter.$or[1]._id.toString() });
    }
    const membership = await this.membersRepository
      .findOne({ project_id: projectId, $or: userIdConditions })
      .lean()
      .exec();
    if (!membership) {
      throw new ForbiddenException('You do not have access to this project');
    }
  }

  async findOne(id: string, userId?: string, role?: string): Promise<Project> {
    const project = await this.projectsRepository.findOne(buildIdFilter(id)).lean().exec();
    if (!project) throw new NotFoundException('Project not found');
    const clean = toCleanObject<Project>(project);
    await this.assertProjectAccess(clean.id || id, userId, role);
    return clean;
  }

  async update(
    id: string,
    updateProjectDto: any,
    userId?: string,
    role?: string,
  ): Promise<Project> {
    const existing = await this.findOne(id, userId, role);
    const allowed: Record<string, any> = {};
    const whitelist = [
      'name',
      'location',
      'description',
      'status',
      'daily_media_limit',
      'budget',
      'start_date',
      'end_date',
      'client_name',
      'site_lat',
      'site_lng',
      'geofence_radius_m',
    ];
    for (const key of whitelist) {
      if (updateProjectDto?.[key] !== undefined) {
        allowed[key] = updateProjectDto[key];
      }
    }

    const project = await this.projectsRepository
      .findOneAndUpdate(
        buildIdFilter(existing.id || id),
        { $set: allowed },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();
    if (!project) throw new NotFoundException('Project not found');
    return toCleanObject<Project>(project);
  }

  async setArchived(id: string, archive: boolean = true): Promise<Project> {
    const project = await this.projectsRepository
      .findOneAndUpdate(
        buildIdFilter(id),
        { $set: { status: archive ? 'archived' : 'active' } },
        { returnDocument: 'after' },
      )
      .lean()
      .exec();
    if (!project) throw new NotFoundException('Project not found');
    return toCleanObject<Project>(project);
  }

  async remove(id: string): Promise<void> {
    const result = await this.projectsRepository.findOneAndDelete(buildIdFilter(id)).exec();
    if (!result) throw new NotFoundException('Project not found');
  }

  async removeWithPin(
    id: string,
    userId: string,
    projectName?: string,
    pin?: string,
  ): Promise<{ success: boolean; message: string }> {
    const project = await this.projectsRepository.findOne(buildIdFilter(id)).lean().exec();
    if (!project) throw new NotFoundException('Project not found');

    const cleanProjectName = (projectName || '').trim();
    if (!cleanProjectName || cleanProjectName !== project.name.trim()) {
      throw new BadRequestException('Project name confirmation does not match');
    }

    const hasPin = await this.usersService.hasAdminPin(userId);
    if (!hasPin) {
      if (!pin || !/^\d{4}$/.test(pin.trim())) {
        throw new BadRequestException('4-digit Admin PIN is required to confirm deletion');
      }
      await this.usersService.setAdminPin(userId, pin.trim());
    } else {
      if (!pin) {
        throw new BadRequestException('Admin PIN is required');
      }
      const isValid = await this.usersService.verifyAdminPin(userId, pin.trim());
      if (!isValid) {
        throw new UnauthorizedException('Invalid 4-digit Admin PIN');
      }
    }

    await this.projectsRepository.findOneAndDelete(buildIdFilter(id)).exec();
    await this.membersRepository.deleteMany({ project_id: project.id }).exec();

    return { success: true, message: 'Project permanently deleted' };
  }

  async getHealthSummary(userId: string, role: string): Promise<any[]> {
    const projects = await this.findAll(userId, role, 'active');
    if (!projects || projects.length === 0) return [];

    const now = new Date();
    const startOfToday = new Date();
    startOfToday.setHours(0, 0, 0, 0);

    const summaries = await Promise.all(
      projects.map(async (project) => {
        const [tasks, pendingRequests, todayAttendance] = await Promise.all([
          this.tasksRepository
            .find({ project_id: project.id })
            .select('id status due_date needs_follow_up blocker_category progress_pct subtasks')
            .lean()
            .exec(),
          this.materialRequestsRepository.countDocuments({
            project_id: project.id,
            status: MaterialRequestStatus.PENDING,
          }),
          this.attendanceRepository
            .find({
              project_id: project.id,
              date: { $gte: startOfToday },
            })
            .select('labourers_count mistris_count maati_kata_count santras_count')
            .lean()
            .exec(),
        ]);

        const totalTasks = tasks.length;
        let completedTasks = 0;
        let taskProgressSum = 0;
        for (const t of tasks) {
          const isDone = t.status === 'completed' || (t.status as any) === TaskStatus.COMPLETED;
          if (isDone) {
            completedTasks++;
            taskProgressSum += 1.0;
          } else if (typeof t.progress_pct === 'number' && t.progress_pct > 0) {
            taskProgressSum += Math.min(1.0, Math.max(0, t.progress_pct / 100));
          } else if (Array.isArray(t.subtasks) && t.subtasks.length > 0) {
            const subDone = t.subtasks.filter(
              (st: any) => st.status === 'completed' || st.status === TaskStatus.COMPLETED,
            ).length;
            taskProgressSum += subDone / t.subtasks.length;
          } else if (t.status === 'in_progress' || (t.status as any) === TaskStatus.IN_PROGRESS) {
            taskProgressSum += 0.5;
          }
        }
        const overdueTasks = tasks.filter(
          t => t.status !== 'completed' && t.due_date && new Date(t.due_date) < now,
        ).length;
        const openBlockers = tasks.filter(
          t => t.blocker_category || t.needs_follow_up,
        ).length;

        let todayCrew = 0;
        for (const a of todayAttendance) {
          todayCrew +=
            (a.labourers_count || 0) +
            (a.mistris_count || 0) +
            (a.maati_kata_count || 0) +
            (a.santras_count || 0);
        }

        const completionPct = totalTasks > 0 ? Math.round((taskProgressSum / totalTasks) * 100) : 0;
        const urgencyScore = (overdueTasks * 3) + (openBlockers * 4) + (pendingRequests * 2);

        return {
          id: project.id,
          name: project.name,
          location: project.location,
          accent_color: project.accent_color || '#1E3A8A',
          status: project.status || 'active',
          geofence_lat: project.geofence_lat,
          geofence_lng: project.geofence_lng,
          geofence_radius_m: project.geofence_radius_m || 200,
          total_tasks: totalTasks,
          completed_tasks: completedTasks,
          completion_pct: completionPct,
          completion_percentage: completionPct,
          overdue_tasks: overdueTasks,
          open_blockers: openBlockers,
          pending_material_requests: pendingRequests,
          today_crew: todayCrew,
          urgency_score: urgencyScore,
        };
      }),
    );

    return summaries.sort((a, b) => b.urgency_score - a.urgency_score);
  }

  async cloneTemplate(dto: any, userId: string): Promise<Project> {
    const name = (dto.name || '').trim();
    if (!name) throw new BadRequestException('Project name is required');

    const projectId = randomUUID();
    const blueprintType = dto.blueprint_type || 'blank';

    const project = new this.projectsRepository({
      id: projectId,
      name,
      location: (dto.location || '').trim(),
      accent_color: dto.accent_color || '#1E3A8A',
      geofence_lat: dto.geofence_lat !== undefined && dto.geofence_lat !== null ? Number(dto.geofence_lat) : null,
      geofence_lng: dto.geofence_lng !== undefined && dto.geofence_lng !== null ? Number(dto.geofence_lng) : null,
      geofence_radius_m: dto.geofence_radius_m ? Number(dto.geofence_radius_m) : 200,
      daily_media_limit: dto.daily_media_limit !== undefined && dto.daily_media_limit !== null ? Number(dto.daily_media_limit) : 5,
      blueprint_source: blueprintType,
      created_by: userId,
      status: 'active',
    });
    const saved = await project.save();
    const result = toCleanObject<Project>(saved);

    // Auto-assign creator
    await this.addMember(projectId, userId, 'admin');

    if (blueprintType === 'g_plus_4') {
      // 1. Seed Common Areas
      const commonAreaNames = [
        'Roof / Terrace',
        'Garage / Parking',
        'Lift & Machine Room',
        'Lobby & Staircase',
        'Boundary & External Facade',
      ];
      const commonAreaDocs = commonAreaNames.map(area => ({
        id: randomUUID(),
        project_id: projectId,
        flat_number: area,
        category: 'common_area',
        is_completed: false,
      }));
      await this.flatsRepository.insertMany(commonAreaDocs);

      // 2. Seed 8 Flats (101 to 402)
      const flatNumbers = ['101', '102', '201', '202', '301', '302', '401', '402'];
      const flatDocs = flatNumbers.map(num => ({
        id: randomUUID(),
        project_id: projectId,
        flat_number: `Flat ${num}`,
        category: 'flat',
        is_completed: false,
      }));
      const createdFlats = await this.flatsRepository.insertMany(flatDocs);

      // 3. Seed 9 Standard Construction Milestones
      const defaultPhases = [
        { title: 'Phase 1: Foundation & Substructure', description: 'Excavation, PCC, footing reinforcement, and plinth beam casting.' },
        { title: 'Phase 2: RCC Superstructure & Slabs', description: 'Columns, shear walls, beams, and floor slab shuttering and casting.' },
        { title: 'Phase 3: Brickwork & Civil Masonry', description: 'Internal and external AAC/brick masonry, lintels, and sill bands.' },
        { title: 'Phase 4: Concealed MEP & Waterproofing', description: 'Electrical conduits, plumbing stacks, wet area and sunken slab waterproofing.' },
        { title: 'Phase 5: Internal & External Plastering', description: 'Cement plastering, corner bead fixing, and external weather plaster.' },
        { title: 'Phase 6: Flooring, Tiling & Marble Work', description: 'Vitrified tiles, granite counter tops, bathroom dado, and skirting.' },
        { title: 'Phase 7: Doors, Windows & Carpentry', description: 'Door frames, flush doors, UPVC/aluminum windows, and hardware fixing.' },
        { title: 'Phase 8: Painting & Surface Finishing', description: 'Wall putty, primer coats, 2-coat emulsion painting, and exterior texture.' },
        { title: 'Phase 9: Snagging, Testing & Handover', description: 'Electrical fittings, sanitaryware installation, final snagging, and client handover.' },
      ];
      const milestoneDocs = defaultPhases.map((phase, idx) => ({
        id: randomUUID(),
        project_id: projectId,
        title: phase.title,
        description: phase.description,
        order: idx + 1,
        status: idx === 0 ? MilestoneStatus.IN_PROGRESS : MilestoneStatus.PENDING,
        created_by: userId,
      }));
      const createdMilestones = await this.milestonesRepository.insertMany(milestoneDocs);
      const milestoneMap = new Map<number, string>();
      createdMilestones.forEach(m => milestoneMap.set(m.order, m.id));

      // 4. Seed Building-Level Structural Tasks
      const buildingTasks = [
        { title: 'Soil Excavation & Earthwork', milestone_order: 1, milestone_name: 'Phase 1: Foundation & Substructure' },
        { title: 'PCC Bed & Footing Reinforcement Binding', milestone_order: 1, milestone_name: 'Phase 1: Foundation & Substructure' },
        { title: 'Plinth Beam Casting & Backfilling', milestone_order: 1, milestone_name: 'Phase 1: Foundation & Substructure' },
        { title: 'Ground Floor Columns & 1st Floor Slab Casting', milestone_order: 2, milestone_name: 'Phase 2: RCC Superstructure & Slabs' },
        { title: '2nd & 3rd Floor Columns & Slab Casting', milestone_order: 2, milestone_name: 'Phase 2: RCC Superstructure & Slabs' },
        { title: '4th Floor & Terrace Slab Casting', milestone_order: 2, milestone_name: 'Phase 2: RCC Superstructure & Slabs' },
        { title: 'Terrace Waterproofing & Parapet Coping', milestone_order: 4, milestone_name: 'Phase 4: Concealed MEP & Waterproofing' },
        { title: 'Main Plumbing Drainage Vertical Stacks', milestone_order: 4, milestone_name: 'Phase 4: Concealed MEP & Waterproofing' },
      ];
      const buildingTaskDocs = buildingTasks.map(t => ({
        id: randomUUID(),
        project_id: projectId,
        title: t.title,
        milestone_id: milestoneMap.get(t.milestone_order) || null,
        milestone_name: t.milestone_name,
        area_type: 'common_area',
        area_name: 'Superstructure & Core',
        status: TaskStatus.TODO,
        priority: 'high',
        created_by: userId,
      }));
      await this.tasksRepository.insertMany(buildingTaskDocs);

      // 5. Seed 10-Task Unit Fit-out Checklist (including full Electrical Work) for each individual flat
      const flatChecklistTemplates = [
        { title: 'Internal Brickwork & Partition Walls', milestone_order: 3, milestone_name: 'Phase 3: Brickwork & Civil Masonry' },
        { title: 'Concealed Electrical Conduiting & Metal Box Fixing', milestone_order: 4, milestone_name: 'Phase 4: Concealed MEP & Waterproofing' },
        { title: 'Plumbing Lines & Sunken Slab Drainage', milestone_order: 4, milestone_name: 'Phase 4: Concealed MEP & Waterproofing' },
        { title: 'Bathroom & Balcony Waterproofing', milestone_order: 4, milestone_name: 'Phase 4: Concealed MEP & Waterproofing' },
        { title: 'Internal Cement Plaster & Corner Beads', milestone_order: 5, milestone_name: 'Phase 5: Internal & External Plastering' },
        { title: 'Living/Bedroom Vitrified Flooring & Bathroom Dado', milestone_order: 6, milestone_name: 'Phase 6: Flooring, Tiling & Marble Work' },
        { title: 'Door Frames, Flush Doors & Window Frames', milestone_order: 7, milestone_name: 'Phase 7: Doors, Windows & Carpentry' },
        { title: 'Electrical Wire Pulling, DB Dressing & Earthing', milestone_order: 8, milestone_name: 'Phase 8: Painting & Surface Finishing' },
        { title: 'Wall Putty, Primer & 2-Coat Emulsion', milestone_order: 8, milestone_name: 'Phase 8: Painting & Surface Finishing' },
        { title: 'Modular Switches, Sockets & Lighting Fixtures Installation', milestone_order: 9, milestone_name: 'Phase 9: Snagging, Testing & Handover' },
      ];

      const flatTaskDocs: any[] = [];
      for (const flat of createdFlats) {
        for (const item of flatChecklistTemplates) {
          flatTaskDocs.push({
            id: randomUUID(),
            project_id: projectId,
            flat_id: flat.id,
            area_name: flat.flat_number,
            area_type: 'flat',
            title: `${flat.flat_number}: ${item.title}`,
            milestone_id: milestoneMap.get(item.milestone_order) || null,
            milestone_name: item.milestone_name,
            status: TaskStatus.TODO,
            priority: 'medium',
            created_by: userId,
          });
        }
      }
      await this.tasksRepository.insertMany(flatTaskDocs);
    } else if (blueprintType === 'commercial') {
      // Commercial Fit-Out
      const zones = ['Ground Retail', 'Mezzanine Hall', '1st Floor Office', '2nd Floor Office', 'Service Core & Parking', 'Terrace Utilities'];
      const zoneDocs = zones.map(z => ({
        id: randomUUID(),
        project_id: projectId,
        flat_number: z,
        category: 'commercial',
        is_completed: false,
      }));
      await this.flatsRepository.insertMany(zoneDocs);

      const commercialPhases = [
        { title: 'Phase 1: Structural Core & Partitions', description: 'Core walls, steel framing, drywalls and partition framing.' },
        { title: 'Phase 2: HVAC & Chilled Water Lines', description: 'Ductwork, VRV/AHU piping, dampers, and insulation.' },
        { title: 'Phase 3: Glazing, Facade & Partitions', description: 'Toughened glass partitions, curtain walls and acoustic doors.' },
        { title: 'Phase 4: Fire Suppression & Life Safety', description: 'Sprinkler lines, smoke detectors, alarm panels, and hydrants.' },
        { title: 'Phase 5: High-Voltage Electrical & Data Server', description: 'HT/LT panels, cable trays, server rack cabling, and UPS.' },
        { title: 'Phase 6: Snagging, Balancing & Handover', description: 'TAB balancing, illumination tests, and occupancy handover.' },
      ];
      const mDocs = commercialPhases.map((phase, idx) => ({
        id: randomUUID(),
        project_id: projectId,
        title: phase.title,
        description: phase.description,
        order: idx + 1,
        status: idx === 0 ? MilestoneStatus.IN_PROGRESS : MilestoneStatus.PENDING,
        created_by: userId,
      }));
      await this.milestonesRepository.insertMany(mDocs);
    } else if (blueprintType === 'clone_existing' && dto.source_project_id) {
      // Clone all flats, milestones, and task templates from source project
      const [sourceFlats, sourceMilestones, sourceTasks] = await Promise.all([
        this.flatsRepository.find({ project_id: dto.source_project_id }).lean().exec(),
        this.milestonesRepository.find({ project_id: dto.source_project_id }).lean().exec(),
        this.tasksRepository.find({ project_id: dto.source_project_id }).lean().exec(),
      ]);

      const flatIdMap = new Map<string, string>();
      const flatDocs = sourceFlats.map(f => {
        const newId = randomUUID();
        flatIdMap.set(f.id, newId);
        return {
          id: newId,
          project_id: projectId,
          flat_number: f.flat_number,
          category: f.category || 'flat',
          is_completed: false,
        };
      });
      if (flatDocs.length > 0) await this.flatsRepository.insertMany(flatDocs);

      const milestoneIdMap = new Map<string, string>();
      const milestoneDocs = sourceMilestones.map(m => {
        const newId = randomUUID();
        milestoneIdMap.set(m.id, newId);
        return {
          id: newId,
          project_id: projectId,
          title: m.title,
          description: m.description,
          order: m.order,
          status: MilestoneStatus.PENDING,
          created_by: userId,
        };
      });
      if (milestoneDocs.length > 0) await this.milestonesRepository.insertMany(milestoneDocs);

      const taskDocs = sourceTasks.map(t => ({
        id: randomUUID(),
        project_id: projectId,
        flat_id: t.flat_id ? flatIdMap.get(t.flat_id) || null : null,
        area_name: t.area_name,
        area_type: t.area_type || 'flat',
        milestone_id: t.milestone_id ? milestoneIdMap.get(t.milestone_id) || null : null,
        milestone_name: t.milestone_name,
        title: t.title,
        description: t.description,
        priority: t.priority || 'medium',
        status: TaskStatus.TODO,
        subtasks: Array.isArray(t.subtasks)
          ? t.subtasks.map((st: any, idx: number) => ({
              id: randomUUID(),
              title: st.title,
              order: idx + 1,
              status: TaskStatus.TODO,
            }))
          : [],
        created_by: userId,
      }));
      if (taskDocs.length > 0) await this.tasksRepository.insertMany(taskDocs);
    }

    const actorName = await this.resolveActorNameSafe(userId);
    const templateLabel =
      blueprintType === 'g_plus_4'
        ? 'Residential (G+4)'
        : blueprintType === 'commercial'
          ? 'Commercial Fit-Out'
          : blueprintType === 'clone_existing'
            ? 'Cloned Project'
            : 'Custom';
    const locationPart = result.location ? ` at ${result.location}` : '';

    this.notificationsService.sendNotification(
      `New Project Added: ${name}`,
      `${actorName} set up "${name}"${locationPart} using the ${templateLabel} template.`,
      ['super_admin', 'admin'],
      userId,
      {
        route: `/projects/${result.id}`,
        type: 'project_created',
        projectId: result.id,
        actorName,
      },
      result.id,
    );

    return result;
  }

  // ── Project Member Management ───────────────────────────────────

  async addMember(projectId: string, userId: string, roleInProject: string = 'member') {
    // Check for existing assignment to avoid duplicate errors
    const existing = await this.membersRepository
      .findOne({ project_id: projectId, user_id: userId })
      .lean()
      .exec();
    if (existing) {
      return toCleanObject(existing);
    }

    const member = new this.membersRepository({
      id: randomUUID(),
      project_id: projectId,
      user_id: userId,
      role_in_project: roleInProject,
      assigned_at: new Date(),
    });
    const saved = await member.save();
    return toCleanObject(saved);
  }

  async removeMember(projectId: string, userId: string): Promise<void> {
    await this.membersRepository
      .findOneAndDelete({ project_id: projectId, user_id: userId })
      .exec();
  }

  async getMembers(projectId: string): Promise<ProjectMember[]> {
    const members = await this.membersRepository
      .find({ project_id: projectId })
      .sort({ assigned_at: -1 })
      .lean()
      .exec();

    if (!members.length) return [];

    const userIds = members.map(m => m.user_id).filter(Boolean);
    const users = await this.usersRepository
      .find(buildIdsFilter(userIds))
      .select('id name phone email role')
      .lean()
      .exec();

    const userMap = new Map<string, any>();
    for (const u of users) {
      const cleanU = toCleanObject(u);
      userMap.set(cleanU.id, cleanU);
      if (u._id) userMap.set(u._id.toString(), cleanU);
    }

    return members.map(m => {
      const cleanM = toCleanObject<any>(m);
      cleanM.user = userMap.get(m.user_id) || { id: m.user_id, name: 'Unknown User' };
      return cleanM;
    });
  }

  /** Get all project IDs a specific user is assigned to. */
  async getProjectIdsForUser(userId: string): Promise<string[]> {
    const userFilter = buildIdFilter(userId);
    const userIdConditions: any[] = [{ user_id: userId }];
    if (userFilter.$or && userFilter.$or[1]?._id) {
      userIdConditions.push({ user_id: userFilter.$or[1]._id.toString() });
    }

    const memberships = await this.membersRepository
      .find({ $or: userIdConditions })
      .lean()
      .exec();

    return memberships.map(m => m.project_id).filter(Boolean);
  }

  /** Assign a user to multiple projects at once (idempotent). */
  async setProjectsForUser(userId: string, projectIds: string[]): Promise<void> {
    const current = await this.membersRepository.find({ user_id: userId }).lean().exec();
    const currentIds = new Set(current.map(m => m.project_id));
    const targetIds = new Set(projectIds);

    // Add new assignments
    for (const pid of targetIds) {
      if (!currentIds.has(pid)) {
        await this.addMember(pid, userId);
      }
    }

    // Remove revoked assignments
    for (const m of current) {
      if (!targetIds.has(m.project_id)) {
        await this.membersRepository.findOneAndDelete(buildIdFilter(m.id || m._id?.toString())).exec();
      }
    }
  }

  /** Assign ALL existing projects to a user (for migration). */
  async assignAllProjectsToUser(userId: string): Promise<number> {
    const allProjects = await this.projectsRepository.find().select('id').lean().exec();
    let count = 0;
    for (const p of allProjects) {
      const pId = p.id || p._id?.toString();
      const existing = await this.membersRepository.findOne({ project_id: pId, user_id: userId }).exec();
      if (!existing) {
        await this.addMember(pId, userId);
        count++;
      }
    }
    return count;
  }

  // ── Images ──────────────────────────────────────────────────────

  async addImage(
    projectId: string,
    userId: string,
    url: string,
    caption?: string,
    userRole?: string,
    meta?: any,
  ) {
    await this.assertProjectAccess(projectId, userId, userRole);
    const clientSyncId = meta?.client_sync_id || meta?.clientSyncId;
    if (clientSyncId) {
      const existing = await this.imagesRepository.findOne({ client_sync_id: clientSyncId }).exec();
      if (existing) {
        return toCleanObject<ProjectImage>(existing);
      }
    }

    // Enforce daily_media_limit for site_manager role (default 5; 0 = unlimited)
    if (userRole === 'site_manager') {
      const project = await this.projectsRepository.findOne(buildIdFilter(projectId)).exec();
      const limit = project?.daily_media_limit ?? 5;
      if (limit > 0) {
        const startOfDay = new Date();
        startOfDay.setHours(0, 0, 0, 0);
        const todayCount = await this.imagesRepository.countDocuments({
          project_id: projectId,
          date: { $gte: startOfDay },
        }).exec();

        if (todayCount >= limit) {
          throw new ForbiddenException({
            code: 'DAILY_MEDIA_LIMIT_EXCEEDED',
            message: `Daily media upload limit of ${limit} photos reached for today on this site.`,
          });
        }
      }
    }

    const image = new this.imagesRepository({
      id: randomUUID(),
      url,
      caption: caption || null,
      project_id: projectId,
      uploaded_by: userId,
      date: meta?.date ? new Date(meta.date) : new Date(),
      stage: meta?.stage || 'general',
      voice_note_url: meta?.voice_note_url || meta?.voiceNoteUrl || null,
      ai_tags: meta?.ai_tags || meta?.aiTags || [],
      gps_lat: meta?.gps_lat || meta?.gpsLat || null,
      gps_lng: meta?.gps_lng || meta?.gpsLng || null,
      off_site_logged: !!(meta?.off_site_logged || meta?.offSiteLogged),
      client_sync_id: clientSyncId || null,
    });
    const savedImage = await image.save();
    const result = toCleanObject<ProjectImage>(savedImage);

    // ── Agent 3: Visual Progress & Quality Tagger ──
    if (!meta?.ai_tags || meta.ai_tags.length === 0) {
      this.tagProjectImageVisualProgress(savedImage.id, url)
        .catch(err => this.logger.warn(`Project image AI tagger background error: ${err.message}`));
    }

    const [projectName, actorName] = await Promise.all([
      this.resolveProjectNameSafe(projectId),
      this.resolveActorNameSafe(userId),
    ]);
    const stageRaw = String(meta?.stage || 'general').toLowerCase();
    const stageLabel = this.formatImageStageLabel(stageRaw);
    const cleanCaption = caption ? caption.trim() : '';
    const captionPart = cleanCaption ? `: "${cleanCaption}"` : '';
    const offSiteNote = result.off_site_logged ? ' (Logged off-site)' : '';
    const titlePrefix = stageRaw === 'blocker' ? 'Blocker Photo Uploaded' : 'Site Progress Photo';

    this.notificationsService.sendNotification(
      `${titlePrefix}: ${projectName}`,
      `${actorName} uploaded a ${stageLabel} photo for ${projectName}${captionPart}${offSiteNote}.`,
      ['super_admin', 'admin', 'site_manager'],
      userId,
      {
        route: `/projects/${projectId}`,
        type: 'progress_image',
        projectId,
        stage: stageRaw,
        actorName,
        priority: stageRaw === 'blocker' ? 'high' : 'normal',
      },
      projectId,
    );
    return result;
  }

  // ── Agent 3: Async Visual Progress & Quality Tagger ──

  private isAllowedExternalImageUrl(rawUrl: string): boolean {
    try {
      const parsed = new URL(rawUrl);
      if (parsed.protocol !== 'https:') return false;
      const host = parsed.hostname.toLowerCase();
      return (
        host === 'res.cloudinary.com' ||
        host.endsWith('.cloudinary.com') ||
        host === 'storage.googleapis.com' ||
        host === 'firebasestorage.googleapis.com'
      );
    } catch {
      return false;
    }
  }

  async tagProjectImageVisualProgress(imageId: string, imageUrl: string): Promise<void> {
    const apiKey = process.env.GEMINI_API_KEY;
    if (!apiKey || !imageUrl) return;

    try {
      let base64Data: string | null = null;
      let mimeType = 'image/jpeg';

      if (imageUrl.startsWith('data:')) {
        const parts = imageUrl.split(',');
        base64Data = parts[1];
        const match = parts[0].match(/data:(.*?);base64/);
        if (match) mimeType = match[1];
      } else if (this.isAllowedExternalImageUrl(imageUrl)) {
        const resp = await fetch(imageUrl);
        if (resp.ok) {
          const cType = resp.headers.get('content-type') || '';
          const contentLen = Number(resp.headers.get('content-length') || 0);
          if (cType.startsWith('image/') && contentLen <= 10 * 1024 * 1024) {
            const arrayBuf = await resp.arrayBuffer();
            if (arrayBuf.byteLength <= 10 * 1024 * 1024) {
              base64Data = Buffer.from(arrayBuf).toString('base64');
              mimeType = cType;
            }
          }
        }
      }

      if (!base64Data) return;

      const systemPrompt = `You are an expert civil construction site inspection engineer. Inspect this construction site photo.
Classify all visible construction trades and activities from:
['shuttering', 'rebar', 'dhalai', 'gathuni', 'plaster', 'putty', 'tiles', 'electrical', 'plumbing', 'excavation', 'finishing']
Generate:
- tags: string array of matching trade tags
- quality_notes: 1-sentence engineering observation regarding workmanship, safety, and defect inspection.

Return STRICTLY valid JSON:
{
  "tags": string[],
  "quality_notes": string
}`;

      const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt },
                {
                  inlineData: {
                    mimeType,
                    data: base64Data,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (!response.ok) return;
      const resData = await response.json();
      const content = resData?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!content) return;

      const parsed = JSON.parse(content);
      if (parsed.tags || parsed.quality_notes) {
        await this.imagesRepository.findOneAndUpdate(
          buildIdFilter(imageId),
          {
            $set: {
              ai_tags: parsed.tags || [],
              ai_quality_notes: parsed.quality_notes || null,
            },
          },
        );
      }
    } catch (err: any) {
      this.logger.warn(`Project image tagger error for ${imageId}: ${err.message}`);
    }
  }

  async getImages(projectId: string, userId?: string, role?: string): Promise<ProjectImage[]> {
    await this.assertProjectAccess(projectId, userId, role);
    const images = await this.imagesRepository
      .find({ project_id: projectId })
      .sort({ date: -1 })
      .lean()
      .exec();

    if (!images.length) return [];

    const userIds = images.map(img => img.uploaded_by).filter(Boolean);
    const users = await this.usersRepository
      .find(buildIdsFilter(userIds))
      .select('id name phone email')
      .lean()
      .exec();

    const userMap = new Map<string, any>();
    for (const u of users) {
      const cleanU = toCleanObject(u);
      userMap.set(cleanU.id, cleanU);
      if (u._id) userMap.set(u._id.toString(), cleanU);
    }

    return images.map(img => {
      const cleanImg = toCleanObject<any>(img);
      cleanImg.uploadedBy = userMap.get(img.uploaded_by) || null;
      return cleanImg;
    });
  }
}
