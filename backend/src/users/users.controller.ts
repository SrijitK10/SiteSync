import { Controller, Get, Post, Body, Patch, Param, Delete, UseGuards, Request } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { UsersService } from './users.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';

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
  create(@Body() createUserDto: any) {
    // Admin can pre-register users with phone + role (no password needed)
    return this.usersService.create(createUserDto);
  }

  @Get()
  @Roles('admin', 'super_admin', 'site_manager')
  findAll() {
    return this.usersService.findAll();
  }

  @Get('assignable')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAssignable() {
    return this.usersService.findAll();
  }

  @Get(':id')
  @Roles('admin', 'super_admin')
  findOne(@Param('id') id: string) {
    return this.usersService.findOne(id);
  }

  @Patch(':id')
  @Roles('admin', 'super_admin')
  update(@Param('id') id: string, @Body() updateUserDto: any) {
    // This is how super_admin/admin assigns roles to users
    return this.usersService.update(id, updateUserDto);
  }

  @Delete(':id')
  @Roles('super_admin')
  remove(@Param('id') id: string) {
    return this.usersService.remove(id);
  }
}
