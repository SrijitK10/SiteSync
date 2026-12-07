import { Controller, Post, UseGuards } from '@nestjs/common';
import { CronAuthGuard } from '../common/cron-auth.guard';
import { ReportsService } from './reports.service';

@Controller('reports/weekly-company-report')
@UseGuards(CronAuthGuard)
export class ReportsCronController {
  constructor(private readonly reportsService: ReportsService) {}

  @Post('cron')
  async runWeeklyReportCron() {
    await this.reportsService.runSundayNightWeeklyReport();
    return { status: 'ok' };
  }
}
