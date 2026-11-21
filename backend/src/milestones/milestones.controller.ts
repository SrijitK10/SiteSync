import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Request,
  UseGuards,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { MilestonesService } from './milestones.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';

@Controller('milestones')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class MilestonesController {
  constructor(private readonly milestonesService: MilestonesService) {}

  @Get()
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAll(@Query('projectId') projectId: string) {
    return this.milestonesService.findAllByProject(projectId);
  }

  @Post()
  @Roles('admin', 'super_admin', 'site_manager')
  create(@Request() req: any, @Body() body: any) {
    const projectId = body.projectId || body.project_id;
    return this.milestonesService.create(projectId, body, req.user?.id);
  }

  @Post('seed-defaults')
  @Roles('admin', 'super_admin', 'site_manager')
  seedDefaults(@Request() req: any, @Body() body: { projectId: string }) {
    return this.milestonesService.seedDefaults(body.projectId, req.user?.id);
  }

  @Get(':id')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findOne(@Param('id') id: string) {
    return this.milestonesService.findOne(id);
  }

  @Patch(':id')
  @Roles('admin', 'super_admin', 'site_manager')
  update(@Param('id') id: string, @Body() updateDto: any) {
    return this.milestonesService.update(id, updateDto);
  }

  @Delete(':id')
  @Roles('admin', 'super_admin', 'site_manager')
  remove(@Param('id') id: string) {
    return this.milestonesService.remove(id);
  }
}
