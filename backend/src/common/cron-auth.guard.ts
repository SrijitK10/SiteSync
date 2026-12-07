import {
  CanActivate,
  ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { timingSafeEqual } from 'crypto';

/**
 * Protects internal scheduled endpoints invoked by Vercel Schedules using CRON_SECRET.
 */
@Injectable()
export class CronAuthGuard implements CanActivate {
  canActivate(context: ExecutionContext): boolean {
    const cronSecret = process.env.CRON_SECRET;
    if (!cronSecret) {
      throw new UnauthorizedException('CRON_SECRET is not configured');
    }

    const request = context.switchToHttp().getRequest();
    const authHeader: string = request.headers?.authorization || '';
    const expected = `Bearer ${cronSecret}`;

    const authBuffer = Buffer.from(authHeader);
    const expectedBuffer = Buffer.from(expected);
    if (
      authBuffer.length !== expectedBuffer.length ||
      !timingSafeEqual(authBuffer, expectedBuffer)
    ) {
      throw new UnauthorizedException('Invalid cron authorization');
    }

    return true;
  }
}
