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
  Res,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { FileInterceptor } from '@nestjs/platform-express';
import type { Response } from 'express';
import { TasksService } from './tasks.service';
import { RolesGuard } from '../auth/roles.guard';
import { Roles } from '../auth/roles.decorator';
import { TranslationInterceptor } from '../translation/translation.interceptor';

@Controller('tasks')
@UseGuards(AuthGuard('jwt'), RolesGuard)
@UseInterceptors(TranslationInterceptor)
export class TasksController {
  constructor(private readonly tasksService: TasksService) {}

  @Post()
  @Roles('admin', 'super_admin', 'site_manager')
  create(@Request() req: any, @Body() createTaskDto: any) {
    return this.tasksService.create(createTaskDto, req.user?.id, req.user?.role);
  }

  @Post('batch')
  @Roles('admin', 'super_admin', 'site_manager')
  batchCreate(@Request() req: any, @Body() body: { tasks: any[] }) {
    return this.tasksService.batchCreateTasks(body.tasks, req.user?.id, req.user?.role);
  }

  @Post('copy')
  @Roles('admin', 'super_admin', 'site_manager')
  copyTasks(@Request() req: any, @Body() body: { taskIds: string[]; targetFlatId: string; projectId: string }) {
    return this.tasksService.copyTasks(
      body.taskIds,
      body.targetFlatId,
      body.projectId,
      req.user?.id,
    );
  }

  @Post('batch-delete')
  @Roles('admin', 'super_admin')
  batchRemove(@Body() body: { taskIds: string[] }) {
    return this.tasksService.batchRemove(body?.taskIds);
  }

  @Get()
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findAll(
    @Query('projectId') projectId: string,
    @Query('range') range?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('flatId') flatId?: string,
    @Query('milestoneId') milestoneId?: string,
    @Query('needsFollowUp') needsFollowUp?: string,
    @Query('assignedTo') assignedTo?: string,
  ) {
    if (!projectId) return [];
    return this.tasksService.findAllByProject(
      projectId,
      range,
      startDate,
      endDate,
      flatId,
      milestoneId,
      needsFollowUp,
      assignedTo,
    );
  }

  @Get('my-assigned')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findMyAssigned(
    @Request() req: any,
    @Query('status') status?: string,
    @Query('projectId') projectId?: string,
  ) {
    return this.tasksService.findMyAssigned(req.user?.id, status, projectId);
  }

  @Get('global/all')
  @Roles('admin', 'super_admin', 'site_manager')
  findAllGlobal(
    @Query('range') range?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.tasksService.findAllGlobal(range, startDate, endDate);
  }

  @Get(':id')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  findOne(@Param('id') id: string) {
    return this.tasksService.findOne(id);
  }

  @Patch(':id')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  update(@Request() req: any, @Param('id') id: string, @Body() updateTaskDto: any) {
    return this.tasksService.update(id, updateTaskDto, req.user?.id, req.user?.role);
  }

  @Delete(':id')
  @Roles('admin', 'super_admin')
  remove(@Param('id') id: string) {
    return this.tasksService.remove(id);
  }

  // ── Subtasks Endpoints ──

  @Post(':id/subtasks')
  @Roles('admin', 'super_admin', 'site_manager')
  addSubtask(
    @Request() req: any,
    @Param('id') id: string,
    @Body() body: { title: string },
  ) {
    return this.tasksService.addSubtask(id, body.title, req.user?.id);
  }

  @Patch(':id/subtasks/:subtaskId')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  updateSubtask(
    @Request() req: any,
    @Param('id') id: string,
    @Param('subtaskId') subtaskId: string,
    @Body() body: any,
  ) {
    return this.tasksService.updateSubtask(id, subtaskId, body, req.user?.id, req.user?.role);
  }

  @Delete(':id/subtasks/:subtaskId')
  @Roles('admin', 'super_admin')
  removeSubtask(
    @Param('id') id: string,
    @Param('subtaskId') subtaskId: string,
  ) {
    return this.tasksService.removeSubtask(id, subtaskId);
  }

  // ── Notes & Follow-up Endpoints ──

  @Post(':id/notes')
  @Roles('admin', 'super_admin', 'site_manager')
  addNote(
    @Request() req: any,
    @Param('id') id: string,
    @Body() body: { content: string; needs_follow_up?: boolean },
  ) {
    return this.tasksService.addNote(id, body, {
      id: req.user?.id,
      name: req.user?.name,
      role: req.user?.role,
    });
  }

  @Patch(':id/notes/:noteId/resolve')
  @Roles('admin', 'super_admin', 'site_manager')
  resolveNote(
    @Request() req: any,
    @Param('id') id: string,
    @Param('noteId') noteId: string,
    @Body() body: { follow_up_note?: string },
  ) {
    return this.tasksService.resolveNote(id, noteId, body, {
      id: req.user?.id,
      name: req.user?.name,
    });
  }

  // ── Task Attachments ──

  @Post(':taskId/attachments')
  @Roles('admin', 'super_admin', 'site_manager')
  addAttachment(
    @Request() req: any,
    @Param('taskId') taskId: string,
    @Body() body: any,
  ) {
    return this.tasksService.addAttachment(taskId, body, req.user?.id, req.user?.role);
  }

  @Post(':taskId/attachments/upload')
  @Roles('admin', 'super_admin', 'site_manager')
  @UseInterceptors(FileInterceptor('file'))
  uploadAttachment(
    @Request() req: any,
    @Param('taskId') taskId: string,
    @UploadedFile() file: any,
    @Body('displayName') displayName?: string,
    @Body('stage') stage?: string,
    @Body('client_sync_id') clientSyncId?: string,
  ) {
    return this.tasksService.addUploadedAttachment(
      taskId,
      file,
      displayName,
      req.user?.id,
      req.user?.role,
      stage,
      clientSyncId,
    );
  }

  @Get(':taskId/attachments')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  getAttachments(@Param('taskId') taskId: string) {
    return this.tasksService.getAttachments(taskId);
  }

  @Get('attachments/:attachmentId/file')
  @Roles('admin', 'super_admin', 'site_manager', 'viewer')
  async getAttachmentFile(
    @Param('attachmentId') attachmentId: string,
    @Res() res: Response,
  ) {
    const attachment = await this.tasksService.getAttachmentFile(attachmentId);
    const fileName = attachment.original_name || attachment.display_name || 'file';

    const mime = (attachment.mime_type || 'application/octet-stream').toLowerCase();
    const safeInlineMime =
      mime === 'application/pdf' ||
      mime === 'image/jpeg' ||
      mime === 'image/png' ||
      mime === 'image/webp' ||
      mime === 'image/gif' ||
      mime.startsWith('audio/') ||
      mime.startsWith('video/');
    const disposition = safeInlineMime ? 'inline' : 'attachment';

    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Content-Security-Policy', "default-src 'none'");
    res.setHeader(
      'Content-Disposition',
      `${disposition}; filename*=UTF-8''${encodeURIComponent(fileName)}`,
    );
    res.setHeader('Content-Type', mime);
    if (attachment.file_size) {
      res.setHeader('Content-Length', String(attachment.file_size));
    }

    return res.send(attachment.file_data);
  }

  @Patch('attachments/:attachmentId/rename')
  @Roles('admin', 'super_admin', 'site_manager')
  renameAttachment(
    @Param('attachmentId') attachmentId: string,
    @Body() body: { displayName: string },
  ) {
    return this.tasksService.renameAttachment(attachmentId, body.displayName);
  }

  @Delete('attachments/:attachmentId')
  @Roles('admin', 'super_admin')
  removeAttachment(@Param('attachmentId') attachmentId: string) {
    return this.tasksService.removeAttachment(attachmentId);
  }
}
