import { Controller, Post, UseGuards } from '@nestjs/common';
import { CronAuthGuard } from '../common/cron-auth.guard';
import { DailyDigestService } from './daily-digest.service';

@Controller('notifications/daily-digest')
@UseGuards(CronAuthGuard)
export class NotificationsCronController {
  constructor(private readonly dailyDigestService: DailyDigestService) {}

  @Post('cron')
  runDailyDigestCron() {
    return this.dailyDigestService.generateAndDispatchDigest();
  }
}
