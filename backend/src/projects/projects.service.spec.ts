import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { BadRequestException, NotFoundException, UnauthorizedException } from '@nestjs/common';
import { ProjectsService } from './projects.service';
import { Project } from './entities/project.entity';
import { ProjectMember } from './entities/project-member.entity';
import { ProjectImage } from './entities/project-image.entity';
import { User } from '../users/entities/user.entity';
import { Flat } from '../flats/entities/flat.entity';
import { Milestone } from '../milestones/entities/milestone.entity';
import { Task } from '../tasks/entities/task.entity';
import { Attendance } from '../attendance/entities/attendance.entity';
import { MaterialRequest } from '../materials/entities/material-request.entity';
import { NotificationsService } from '../notifications/notifications.service';
import { UsersService } from '../users/users.service';

describe('ProjectsService', () => {
  let service: ProjectsService;
  let mockProjectsRepo: any;
  let mockMembersRepo: any;
  let mockImagesRepo: any;
  let mockUsersRepo: any;
  let mockFlatsRepo: any;
  let mockMilestonesRepo: any;
  let mockTasksRepo: any;
  let mockAttendanceRepo: any;
  let mockMaterialRequestsRepo: any;
  let mockNotificationsService: any;
  let mockUsersService: any;

  beforeEach(async () => {
    mockProjectsRepo = function (data: any) {
      return {
        ...data,
        save: jest.fn().mockResolvedValue(data),
      };
    };
    mockProjectsRepo.find = jest.fn().mockReturnValue({
      sort: jest.fn().mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue([
            { id: 'proj-1', name: 'Rupayan Aster', status: 'active', accent_color: '#1E3A8A' },
          ]),
        }),
      }),
    });
    mockProjectsRepo.findOne = jest.fn();
    mockProjectsRepo.findOneAndUpdate = jest.fn();
    mockProjectsRepo.findOneAndDelete = jest.fn().mockReturnValue({
      exec: jest.fn().mockResolvedValue({ id: 'proj-1' }),
    });

    mockMembersRepo = function (data: any) {
      return {
        ...data,
        save: jest.fn().mockResolvedValue(data),
      };
    };
    mockMembersRepo.findOne = jest.fn().mockReturnValue({
      lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue(null) }),
    });
    mockMembersRepo.find = jest.fn().mockReturnValue({
      lean: jest.fn().mockReturnValue({ exec: jest.fn().mockResolvedValue([]) }),
    });
    mockMembersRepo.deleteMany = jest.fn().mockReturnValue({
      exec: jest.fn().mockResolvedValue({ deletedCount: 1 }),
    });

    mockImagesRepo = function (data: any) {
      return {
        ...data,
        save: jest.fn().mockResolvedValue(data),
      };
    };
    mockImagesRepo.find = jest.fn();
    mockImagesRepo.findOne = jest.fn();
    mockImagesRepo.countDocuments = jest.fn().mockReturnValue({
      exec: jest.fn().mockResolvedValue(0),
    });
    mockUsersRepo = { find: jest.fn() };
    mockFlatsRepo = { insertMany: jest.fn().mockResolvedValue([]) };
    mockMilestonesRepo = { insertMany: jest.fn().mockResolvedValue([]) };
    mockTasksRepo = { insertMany: jest.fn().mockResolvedValue([]) };
    mockAttendanceRepo = { find: jest.fn() };
    mockMaterialRequestsRepo = { countDocuments: jest.fn() };
    mockNotificationsService = { sendNotification: jest.fn().mockResolvedValue(undefined) };
    mockUsersService = {
      hasAdminPin: jest.fn().mockResolvedValue(true),
      verifyAdminPin: jest.fn().mockResolvedValue(true),
      setAdminPin: jest.fn().mockResolvedValue({ success: true }),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        ProjectsService,
        { provide: getModelToken(Project.name), useValue: mockProjectsRepo },
        { provide: getModelToken(ProjectMember.name), useValue: mockMembersRepo },
        { provide: getModelToken(ProjectImage.name), useValue: mockImagesRepo },
        { provide: getModelToken(User.name), useValue: mockUsersRepo },
        { provide: getModelToken(Flat.name), useValue: mockFlatsRepo },
        { provide: getModelToken(Milestone.name), useValue: mockMilestonesRepo },
        { provide: getModelToken(Task.name), useValue: mockTasksRepo },
        { provide: getModelToken(Attendance.name), useValue: mockAttendanceRepo },
        { provide: getModelToken(MaterialRequest.name), useValue: mockMaterialRequestsRepo },
        { provide: NotificationsService, useValue: mockNotificationsService },
        { provide: UsersService, useValue: mockUsersService },
      ],
    }).compile();

    service = module.get<ProjectsService>(ProjectsService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('cloneTemplate', () => {
    it('should create project from g_plus_4 blueprint and seed flats, common areas and milestones', async () => {
      mockFlatsRepo.insertMany
        .mockResolvedValueOnce([/* common areas */])
        .mockResolvedValueOnce([
          { id: 'flat-1', flat_number: 'Flat 101' },
          { id: 'flat-2', flat_number: 'Flat 102' },
        ]);
      mockMilestonesRepo.insertMany.mockResolvedValueOnce([
        { id: 'm-1', order: 1 },
        { id: 'm-2', order: 2 },
      ]);
      mockTasksRepo.insertMany.mockResolvedValueOnce([]).mockResolvedValueOnce([]);

      const result = await service.cloneTemplate(
        {
          name: 'Aster Heights',
          location: 'New Town, Kolkata',
          accent_color: '#0F766E',
          blueprint_type: 'g_plus_4',
        },
        'user-admin',
      );

      expect(result).toBeDefined();
      expect(result.name).toBe('Aster Heights');
      expect(result.accent_color).toBe('#0F766E');
      expect(mockFlatsRepo.insertMany).toHaveBeenCalledTimes(2);
      expect(mockMilestonesRepo.insertMany).toHaveBeenCalledTimes(1);
      expect(mockTasksRepo.insertMany).toHaveBeenCalledTimes(2);
    });
  });

  describe('findAll', () => {
    it('excludes archived projects by default', async () => {
      await service.findAll('user-1', 'admin');
      expect(mockProjectsRepo.find).toHaveBeenCalledWith({
        status: { $ne: 'archived' },
      });
    });

    it('filters only archived projects when status=archived', async () => {
      await service.findAll('user-1', 'admin', 'archived');
      expect(mockProjectsRepo.find).toHaveBeenCalledWith({
        status: 'archived',
      });
    });

    it('returns both active and archived projects when status=all', async () => {
      await service.findAll('user-1', 'admin', 'all');
      expect(mockProjectsRepo.find).toHaveBeenCalledWith({});
    });
  });

  describe('setArchived', () => {
    it('should toggle project status to archived', async () => {
      mockProjectsRepo.findOneAndUpdate.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'proj-1',
            name: 'Rupayan Aster',
            status: 'archived',
          }),
        }),
      });

      const updated = await service.setArchived('proj-1', true);
      expect(updated.status).toBe('archived');
    });

    it('should restore project status to active when archive=false', async () => {
      mockProjectsRepo.findOneAndUpdate.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'proj-1',
            name: 'Rupayan Aster',
            status: 'active',
          }),
        }),
      });

      const updated = await service.setArchived('proj-1', false);
      expect(updated.status).toBe('active');
    });
  });

  describe('removeWithPin', () => {
    it('should delete project when project name matches and PIN is verified', async () => {
      mockProjectsRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'proj-1',
            name: 'Rupayan Aster',
          }),
        }),
      });

      const result = await service.removeWithPin('proj-1', 'admin-1', 'Rupayan Aster', '1234');
      expect(result.success).toBe(true);
      expect(mockProjectsRepo.findOneAndDelete).toHaveBeenCalled();
    });

    it('should throw BadRequestException if project name does not match', async () => {
      mockProjectsRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'proj-1',
            name: 'Rupayan Aster',
          }),
        }),
      });

      await expect(
        service.removeWithPin('proj-1', 'admin-1', 'Wrong Name', '1234'),
      ).rejects.toThrow(BadRequestException);
    });

    it('should throw UnauthorizedException if PIN is incorrect', async () => {
      mockProjectsRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'proj-1',
            name: 'Rupayan Aster',
          }),
        }),
      });
      mockUsersService.verifyAdminPin.mockResolvedValue(false);

      await expect(
        service.removeWithPin('proj-1', 'admin-1', 'Rupayan Aster', '9999'),
      ).rejects.toThrow(UnauthorizedException);
    });
  });

  describe('addImage & daily_media_limit', () => {
    beforeEach(() => {
      mockMembersRepo.findOne.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({ project_id: 'proj-1', user_id: 'user-1' }),
        }),
      });
    });

    it('should return existing image when client_sync_id already exists', async () => {
      mockImagesRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue({
          id: 'img-1',
          url: 'https://cloudinary.com/test.jpg',
          client_sync_id: 'sync-img-1',
        }),
      });

      const res = await service.addImage(
        'proj-1',
        'user-1',
        'https://cloudinary.com/test.jpg',
        'Caption',
        'site_manager',
        { client_sync_id: 'sync-img-1' },
      );

      expect(res.id).toBe('img-1');
      expect(mockNotificationsService.sendNotification).not.toHaveBeenCalled();
    });

    it('should throw ForbiddenException for site_manager when daily uploads reach limit', async () => {
      mockImagesRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      mockProjectsRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue({
          id: 'proj-1',
          daily_media_limit: 5,
        }),
      });

      mockImagesRepo.countDocuments.mockReturnValue({
        exec: jest.fn().mockResolvedValue(5),
      });

      await expect(
        service.addImage(
          'proj-1',
          'user-1',
          'https://cloudinary.com/new.jpg',
          'Slab casting',
          'site_manager',
        ),
      ).rejects.toThrow();
    });

    it('should allow upload when user role is admin regardless of daily limit', async () => {
      mockImagesRepo.findOne.mockReturnValue({
        exec: jest.fn().mockResolvedValue(null),
      });

      const res = await service.addImage(
        'proj-1',
        'admin-1',
        'https://cloudinary.com/admin.jpg',
        'Admin inspection',
        'admin',
      );

      expect(res.url).toBe('https://cloudinary.com/admin.jpg');
      expect(mockNotificationsService.sendNotification).toHaveBeenCalled();
    });
  });
});
