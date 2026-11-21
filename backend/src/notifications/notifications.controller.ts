import { Controller, Get, Post, Query, UseGuards } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { DailyDigestService } from './daily-digest.service';

@Controller('notifications')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class NotificationsController {
  constructor(private readonly dailyDigestService: DailyDigestService) {}

  @Get('daily-digest/latest')
  async getLatestDailyDigest() {
    return this.dailyDigestService.getLatestDigest();
  }

  @Post('daily-digest/trigger')
  @Roles('admin', 'super_admin')
  async triggerDailyDigest(@Query('date') date?: string) {
    return this.dailyDigestService.generateAndDispatchDigest(date);
  }
}
