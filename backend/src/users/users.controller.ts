import {
  Controller,
  Get,
  Post,
  Body,
  Patch,
  Param,
  Delete,
  UseGuards,
  Request,
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { UsersService } from './users.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';

const VALID_ROLES = new Set(['super_admin', 'admin', 'site_manager', 'viewer']);

function pickAllowedUserFields(dto: any): Record<string, any> {
  if (!dto || typeof dto !== 'object') return {};
  const allowed: Record<string, any> = {};
  if (dto.name !== undefined) allowed.name = dto.name;
  if (dto.phone !== undefined) allowed.phone = dto.phone;
  if (dto.email !== undefined) allowed.email = dto.email;
  if (dto.role !== undefined) allowed.role = dto.role;
  if (dto.preferred_lang !== undefined) allowed.preferred_lang = dto.preferred_lang;
  return allowed;
}

@Controller('users')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class UsersController {
  constructor(private readonly usersService: UsersService) {}

  @Patch('me/fcm-token')
  updateFcmToken(@Request() req: any, @Body('fcm_token') fcm_token: string) {
    return this.usersService.updateFcmToken(req.user.userId || req.user.id, fcm_token);
  }

  @Delete('me/fcm-token')
  removeFcmToken(@Request() req: any, @Body('fcm_token') fcm_token?: string) {
    return this.usersService.removeFcmToken(req.user.userId || req.user.id, fcm_token);
  }

  @Patch('me/notification-preferences')
  updateNotificationPreferences(
    @Request() req: any,
    @Body() prefs: { instant_critical?: boolean; daily_digest?: boolean },
  ) {
    return this.usersService.updateNotificationPreferences(req.user.userId || req.user.id, prefs);
  }

  @Post('me/admin-pin')
  @Roles('admin', 'super_admin')
  setAdminPin(@Request() req: any, @Body('pin') pin: string) {
    return this.usersService.setAdminPin(req.user.userId || req.user.id, pin);
  }

  @Get('me/has-admin-pin')
  @Roles('admin', 'super_admin')
  async hasAdminPin(@Request() req: any) {
    const hasPin = await this.usersService.hasAdminPin(req.user.userId || req.user.id);
    return { hasPin };
  }


  @Post()
  @Roles('admin', 'super_admin')
  create(@Request() req: any, @Body() createUserDto: any) {
    // Admin can pre-register users with phone + role (no password needed)
    const sanitized = pickAllowedUserFields(createUserDto);
    if (sanitized.role !== undefined) {
      if (!VALID_ROLES.has(sanitized.role)) {
        throw new BadRequestException('Invalid role specified');
      }
      if (sanitized.role === 'super_admin' && req.user?.role !== 'super_admin') {
        throw new ForbiddenException('Only a super_admin can create a super_admin user');
      }
    }
    return this.usersService.create(sanitized);
  }

  @Get()
  @Roles('admin', 'super_admin', 'site_manager')
  findAll() {
    return this.usersService.findAll();
  }

  @Get('assignable')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAssignable() {
    return this.usersService.findAssignable();
  }

  @Get(':id')
  @Roles('admin', 'super_admin')
  findOne(@Param('id') id: string) {
    return this.usersService.findOne(id);
  }

  @Patch(':id')
  @Roles('admin', 'super_admin')
  async update(@Request() req: any, @Param('id') id: string, @Body() updateUserDto: any) {
    // This is how super_admin/admin assigns roles to users
    const sanitized = pickAllowedUserFields(updateUserDto);
    if (sanitized.role !== undefined) {
      if (!VALID_ROLES.has(sanitized.role)) {
        throw new BadRequestException('Invalid role specified');
      }
      if (sanitized.role === 'super_admin' && req.user?.role !== 'super_admin') {
        throw new ForbiddenException('Only a super_admin can promote a user to super_admin');
      }
    }
    if (req.user?.role !== 'super_admin') {
      const target = await this.usersService.findOne(id);
      if (target?.role === 'super_admin') {
        throw new ForbiddenException('Only a super_admin can modify a super_admin user');
      }
    }
    return this.usersService.update(id, sanitized);
  }

  @Delete(':id')
  @Roles('super_admin')
  remove(@Param('id') id: string) {
    return this.usersService.remove(id);
  }
}
