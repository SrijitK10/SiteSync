import { Reflector } from '@nestjs/core';
import { NotificationsController } from './notifications.controller';
import { ROLES_KEY } from '../auth/roles.decorator';

describe('NotificationsController RBAC', () => {
  const reflector = new Reflector();

  it('restricts task reminder preview & send endpoints strictly to admin and super_admin', () => {
    const previewRoles = reflector.get<string[]>(
      ROLES_KEY,
      NotificationsController.prototype.previewTaskReminders,
    );
    const sendRoles = reflector.get<string[]>(
      ROLES_KEY,
      NotificationsController.prototype.sendTaskReminders,
    );

    expect(previewRoles).toEqual(['admin', 'super_admin']);
    expect(sendRoles).toEqual(['admin', 'super_admin']);
  });

  it('allows all authenticated user roles to read and manage their own notifications', () => {
    const myRoles = reflector.get<string[]>(
      ROLES_KEY,
      NotificationsController.prototype.getMyNotifications,
    );
    expect(myRoles).toEqual(['admin', 'super_admin', 'site_manager', 'viewer']);
  });
});
