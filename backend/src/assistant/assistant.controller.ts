import {
  Controller,
  Post,
  Get,
  Body,
  Param,
  Query,
  Request,
  UseGuards,
  UseInterceptors,
  UploadedFile,
  BadRequestException,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { FileInterceptor } from '@nestjs/platform-express';
import { AssistantService } from './assistant.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';

@Controller('assistant')
@UseGuards(AuthGuard('jwt'), RolesGuard)
export class AssistantController {
  constructor(private readonly assistantService: AssistantService) {}

  /**
   * Send a text message to the AI Assistant
   */
  @Post('message')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async sendMessage(@Body() body: { text: string }, @Request() req: any) {
    const user = {
      id: req.user?.id || req.user?.userId || req.user?.sub,
      name: req.user?.name,
      role: req.user?.role,
    };
    return this.assistantService.processUserMessage(body.text, user);
  }

  /**
   * Send a voice recording (.m4a/.aac/.wav) to the AI Assistant
   */
  @Post('voice')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  @UseInterceptors(FileInterceptor('audio', { limits: { fileSize: 25 * 1024 * 1024 } }))
  async sendVoice(@UploadedFile() file: any, @Request() req: any) {
    if (!file || !file.buffer) {
      throw new BadRequestException('Audio file is required');
    }
    const user = {
      id: req.user?.id || req.user?.userId || req.user?.sub,
      name: req.user?.name,
      role: req.user?.role,
    };
    return this.assistantService.processUserAudio(file.buffer, file.mimetype || 'audio/m4a', user);
  }

  /**
   * One-tap confirmation to commit the parsed task/attendance to DB
   */
  @Post('execute/:id')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async executeAction(@Param('id') id: string, @Request() req: any) {
    const user = {
      id: req.user?.id || req.user?.userId || req.user?.sub,
      name: req.user?.name,
      role: req.user?.role,
    };
    return this.assistantService.executeMessage(id, user);
  }

  /**
   * Cancel an action
   */
  @Post('cancel/:id')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async cancelAction(@Param('id') id: string, @Request() req: any) {
    const user = {
      id: req.user?.id || req.user?.userId || req.user?.sub,
      role: req.user?.role,
    };
    return this.assistantService.cancelMessage(id, user);
  }

  /**
   * AI Construction Workflow & Milestone Generator Agent
   */
  @Post('workflow/generate')
  @Roles('admin', 'super_admin', 'site_manager')
  async generateWorkflow(
    @Body() body: {
      projectId: string;
      targetScope?: 'full_project' | 'flat' | 'common_area';
      flatId?: string;
      areaName?: string;
      prompt?: string;
    },
  ) {
    return this.assistantService.generateWorkflowMilestones(body);
  }

  /**
   * Apply generated milestones and subtasks into the project pipeline
   */
  @Post('workflow/apply')
  @Roles('admin', 'super_admin', 'site_manager')
  async applyWorkflow(
    @Request() req: any,
    @Body() body: {
      projectId: string;
      flatId?: string;
      areaName?: string;
      milestones: any[];
    },
  ) {
    const userId = req.user?.id || req.user?.userId || req.user?.sub;
    return this.assistantService.applyWorkflowMilestones(body, userId);
  }

  /**
   * AI Task Subtask Decomposition Agent
   */
  @Post('tasks/generate-subtasks')
  @Roles('admin', 'super_admin', 'site_manager')
  async generateTaskSubtasks(
    @Body()
    body: {
      taskTitle: string;
      taskDescription?: string;
      milestoneName?: string;
      areaName?: string;
    },
  ) {
    return this.assistantService.generateTaskSubtasks(body);
  }

  /**
   * Get conversational chat history for currently logged-in user
   */
  @Get('messages/my')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async getMyMessages(@Request() req: any) {
    const userId = req.user?.id || req.user?.userId || req.user?.sub;
    return this.assistantService.getUserMessages(userId);
  }

  /**
   * Supervision Feed: Full company-wide audit log for Admin and Super Admin
   */
  @Get('supervision/all')
  @Roles('admin', 'super_admin')
  async getSupervisionFeed(
    @Query('userId') userId?: string,
    @Query('projectId') projectId?: string,
    @Query('intent') intent?: string,
    @Query('status') status?: string,
    @Query('range') range?: string,
  ) {
    return this.assistantService.getSupervisionFeed({
      userId,
      projectId,
      intent,
      status,
      range,
    });
  }
}
