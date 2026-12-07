import {
  CanActivate,
  ExecutionContext,
  HttpException,
  HttpStatus,
  Injectable,
} from '@nestjs/common';

interface Bucket {
  count: number;
  resetAt: number;
}

/**
 * Lightweight per-IP sliding/fixed-window rate limiter for sensitive auth endpoints
 * (protects warm Fluid Compute / Node instances against credential stuffing & brute force).
 */
@Injectable()
export class AuthRateLimitGuard implements CanActivate {
  private readonly buckets = new Map<string, Bucket>();
  private readonly maxRequests = 25;
  private readonly windowMs = 60_000;
  private readonly maxBuckets = 5_000;

  canActivate(context: ExecutionContext): boolean {
    const req = context.switchToHttp().getRequest();
    const forwarded = req.headers?.['x-forwarded-for'];
    const clientIp =
      (Array.isArray(forwarded) ? forwarded[0] : String(forwarded || ''))
        .split(',')[0]
        .trim() ||
      req.ip ||
      req.socket?.remoteAddress ||
      'unknown';

    const routeKey = `${req.method}:${req.route?.path || req.path || 'auth'}:${clientIp}`;
    const now = Date.now();

    if (this.buckets.size > this.maxBuckets) {
      for (const [key, b] of this.buckets) {
        if (b.resetAt <= now) this.buckets.delete(key);
      }
      if (this.buckets.size > this.maxBuckets) {
        this.buckets.clear();
      }
    }

    const existing = this.buckets.get(routeKey);
    if (!existing || existing.resetAt <= now) {
      this.buckets.set(routeKey, { count: 1, resetAt: now + this.windowMs });
      return true;
    }

    if (existing.count >= this.maxRequests) {
      throw new HttpException(
        'Too many authentication attempts. Please wait a minute and try again.',
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    existing.count += 1;
    return true;
  }
}
