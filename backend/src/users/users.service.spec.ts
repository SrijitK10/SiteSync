import { Test, TestingModule } from '@nestjs/testing';
import { getModelToken } from '@nestjs/mongoose';
import { BadRequestException } from '@nestjs/common';
import * as bcrypt from 'bcrypt';
import { UsersService } from './users.service';
import { User } from './entities/user.entity';

describe('UsersService', () => {
  let service: UsersService;
  let mockUserModel: any;

  beforeEach(async () => {
    mockUserModel = {
      find: jest.fn(),
      findOne: jest.fn(),
      findOneAndUpdate: jest.fn(),
      findOneAndDelete: jest.fn(),
      updateMany: jest.fn().mockReturnValue({
        exec: jest.fn().mockResolvedValue({ modifiedCount: 0 }),
      }),
    };

    const module: TestingModule = await Test.createTestingModule({
      providers: [
        UsersService,
        { provide: getModelToken(User.name), useValue: mockUserModel },
      ],
    }).compile();

    service = module.get<UsersService>(UsersService);
  });

  it('should be defined', () => {
    expect(service).toBeDefined();
  });

  describe('setAdminPin & verifyAdminPin', () => {
    it('should throw BadRequestException if PIN is not 4 digits', async () => {
      await expect(service.setAdminPin('u-1', '123')).rejects.toThrow(BadRequestException);
      await expect(service.setAdminPin('u-1', 'abc4')).rejects.toThrow(BadRequestException);
    });

    it('should set hashed PIN on user document', async () => {
      mockUserModel.findOneAndUpdate.mockReturnValue({
        exec: jest.fn().mockResolvedValue({ id: 'u-1', admin_pin_hash: 'hashed' }),
      });

      const res = await service.setAdminPin('u-1', '1234');
      expect(res.success).toBe(true);
      expect(mockUserModel.findOneAndUpdate).toHaveBeenCalled();
    });

    it('should verify admin PIN correctly', async () => {
      const pinHash = await bcrypt.hash('1234', 10);
      mockUserModel.findOne.mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue({ id: 'u-1', admin_pin_hash: pinHash }),
          }),
        }),
      });

      const isValid = await service.verifyAdminPin('u-1', '1234');
      expect(isValid).toBe(true);

      const isInvalid = await service.verifyAdminPin('u-1', '0000');
      expect(isInvalid).toBe(false);
    });
  });

  describe('FCM token management', () => {
    it('detaches shared FCM token from other users and attaches to current user', async () => {
      mockUserModel.findOneAndUpdate.mockReturnValue({
        lean: jest.fn().mockReturnValue({
          exec: jest.fn().mockResolvedValue({
            id: 'u-2',
            fcm_token: 'device-tok-1',
            fcm_tokens: ['device-tok-1'],
          }),
        }),
      });

      const res = await service.updateFcmToken('u-2', 'device-tok-1');
      expect(mockUserModel.updateMany).toHaveBeenCalledTimes(2);
      expect(res.fcm_token).toBe('device-tok-1');
    });

    it('extracts deduplicated tokens across fcm_token and fcm_tokens for user IDs', async () => {
      mockUserModel.find.mockReturnValue({
        select: jest.fn().mockReturnValue({
          lean: jest.fn().mockReturnValue({
            exec: jest.fn().mockResolvedValue([
              { id: 'u-1', fcm_token: 'tok-a', fcm_tokens: ['tok-a', 'tok-b'] },
              { id: 'u-2', fcm_token: 'tok-c', fcm_tokens: [] },
            ]),
          }),
        }),
      });

      const tokens = await service.findTokensByUserIds(['u-1', 'u-2'], 'u-2');
      expect(tokens).toEqual(['tok-a', 'tok-b']);
    });
  });
});
