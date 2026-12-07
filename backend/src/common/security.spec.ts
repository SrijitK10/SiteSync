jest.mock('firebase-admin', () => ({
  apps: [{ name: '[DEFAULT]' }],
  initializeApp: jest.fn(),
  credential: { cert: jest.fn() },
  auth: jest.fn(() => ({
    verifyIdToken: jest.fn(),
  })),
}));

import { ConflictException, ForbiddenException, HttpException, HttpStatus } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { getJwtSecret } from '../auth/jwt.config';
import { SanitizeMongoPipe } from './sanitize-mongo.pipe';
import { AuthRateLimitGuard } from '../auth/auth-rate-limit.guard';
import { AuthService } from '../auth/auth.service';
import { UsersController } from '../users/users.controller';

describe('Security Hardening Suite', () => {
  describe('getJwtSecret', () => {
    const origNodeEnv = process.env.NODE_ENV;
    const origVercel = process.env.VERCEL;
    const origSecret = process.env.JWT_SECRET;

    afterEach(() => {
      process.env.NODE_ENV = origNodeEnv;
      if (origVercel === undefined) delete process.env.VERCEL;
      else process.env.VERCEL = origVercel;
      if (origSecret === undefined) delete process.env.JWT_SECRET;
      else process.env.JWT_SECRET = origSecret;
    });

    it('rejects weak or missing secrets in production', () => {
      process.env.NODE_ENV = 'production';
      delete process.env.JWT_SECRET;
      const weakConfig = { get: () => 'super-secret-jwt-key' } as unknown as ConfigService;
      expect(() => getJwtSecret(weakConfig)).toThrow();

      const shortConfig = { get: () => 'short' } as unknown as ConfigService;
      expect(() => getJwtSecret(shortConfig)).toThrow();
    });

    it('accepts strong secrets in production', () => {
      process.env.NODE_ENV = 'production';
      const strong = 'a'.repeat(64);
      const strongConfig = { get: () => strong } as unknown as ConfigService;
      expect(getJwtSecret(strongConfig)).toBe(strong);
    });
  });

  describe('SanitizeMongoPipe', () => {
    it('strips MongoDB operator keys, dotted keys, and prototype keys recursively', () => {
      const pipe = new SanitizeMongoPipe();
      const input = JSON.parse(
        '{"email":"user@example.com","password":{"$ne":null},"nested":{"a.b":1,"ok":"yes"},"__proto__":{"polluted":true}}',
      );
      const sanitized = pipe.transform(input, { type: 'body' }) as Record<string, any>;
      expect(sanitized.email).toBe('user@example.com');
      expect(sanitized.password).toEqual({});
      expect(sanitized.nested).toEqual({ ok: 'yes' });
      expect(Object.prototype.hasOwnProperty.call(sanitized, '__proto__')).toBe(false);
    });
  });

  describe('AuthRateLimitGuard', () => {
    it('allows up to 25 requests per minute and blocks the 26th with 429', () => {
      const guard = new AuthRateLimitGuard();
      const ctx: any = {
        switchToHttp: () => ({
          getRequest: () => ({
            method: 'POST',
            path: '/auth/login',
            headers: { 'x-forwarded-for': '203.0.113.9' },
          }),
        }),
      };
      for (let i = 0; i < 25; i++) {
        expect(guard.canActivate(ctx)).toBe(true);
      }
      try {
        guard.canActivate(ctx);
        fail('Expected 429 Too Many Requests');
      } catch (err) {
        expect(err).toBeInstanceOf(HttpException);
        expect((err as HttpException).getStatus()).toBe(HttpStatus.TOO_MANY_REQUESTS);
      }
    });
  });

  describe('AuthService.register takeover prevention', () => {
    it('rejects registration if email already exists even without password_hash', async () => {
      const mockUsersService: any = {
        findByEmail: jest.fn().mockResolvedValue({ id: 'u1', email: 'admin@site.com', role: 'admin' }),
        findByEmailWithPassword: jest.fn(),
        update: jest.fn(),
      };
      const mockJwtService: any = { sign: jest.fn() };
      const authService = new AuthService(mockUsersService, mockJwtService);

      await expect(
        authService.register('admin@site.com', 'attacker123', 'Attacker'),
      ).rejects.toThrow(ConflictException);
      expect(mockUsersService.update).not.toHaveBeenCalled();
    });
  });

  describe('UsersController privilege escalation & mass assignment prevention', () => {
    it('forbids admin from creating or promoting super_admin and strips sensitive fields', async () => {
      const mockUsersService: any = {
        create: jest.fn().mockResolvedValue({ id: 'u2', role: 'viewer' }),
        findOne: jest.fn().mockResolvedValue({ id: 'u-sa', role: 'super_admin' }),
        update: jest.fn().mockResolvedValue({ id: 'u2', role: 'site_manager' }),
      };
      const controller = new UsersController(mockUsersService);

      await expect(
        Promise.resolve().then(() =>
          controller.create({ user: { role: 'admin' } }, { name: 'X', role: 'super_admin' }),
        ),
      ).rejects.toThrow(ForbiddenException);

      await expect(
        controller.update({ user: { role: 'admin' } }, 'u-sa', { name: 'Hacked' }),
      ).rejects.toThrow(ForbiddenException);

      await controller.create(
        { user: { role: 'admin' } },
        {
          name: 'Valid User',
          role: 'viewer',
          password_hash: 'injected',
          admin_pin_hash: 'injected',
          firebase_uid: 'injected',
        },
      );
      expect(mockUsersService.create).toHaveBeenCalledWith({
        name: 'Valid User',
        role: 'viewer',
      });
    });
  });
});
