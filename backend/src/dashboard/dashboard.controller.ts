import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { DashboardService } from './dashboard.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';

@Controller('dashboard')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class DashboardController {
  constructor(private readonly dashboardService: DashboardService) {}

  @Get('control-tower')
  @Roles('admin', 'super_admin')
  getControlTower() {
    return this.dashboardService.getControlTowerData();
  }

  @Get('contractor-rollup')
  @Roles('admin', 'super_admin')
  getContractorRollup(
    @Query('range') range?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.dashboardService.getContractorRollup({ range, startDate, endDate });
  }
}
