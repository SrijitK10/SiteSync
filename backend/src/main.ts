import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import compression from 'compression';
import { SanitizeMongoPipe } from './common/sanitize-mongo.pipe';

const ALLOWED_LOCAL_ORIGIN = /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;
const ALLOWED_PAGES_PREVIEW = /^https:\/\/[a-z0-9-]+\.sitesync-1vv\.pages\.dev$/;

function isAllowedOrigin(origin: string | undefined): boolean {
  if (!origin) return true; // Mobile/desktop apps and server-to-server requests

  const configured = (process.env.CORS_ORIGINS || '')
    .split(',')
    .map(s => s.trim())
    .filter(Boolean);
  const defaults = ['https://sitesync-1vv.pages.dev'];
  const allowlist = new Set([...defaults, ...configured]);

  if (allowlist.has(origin) || ALLOWED_PAGES_PREVIEW.test(origin)) {
    return true;
  }

  const isProd = process.env.NODE_ENV === 'production' || Boolean(process.env.VERCEL);
  if (!isProd && ALLOWED_LOCAL_ORIGIN.test(origin)) {
    return true;
  }
  return ALLOWED_LOCAL_ORIGIN.test(origin);
}

async function bootstrap() {
  const app = await NestFactory.create(AppModule);

  const expressApp = app.getHttpAdapter().getInstance();
  if (typeof expressApp?.disable === 'function') {
    expressApp.disable('x-powered-by');
  }

  app.use((_req: any, res: any, next: () => void) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('Strict-Transport-Security', 'max-age=63072000; includeSubDomains; preload');
    next();
  });

  app.enableCors({
    origin: (origin: string | undefined, callback: (err: Error | null, allow?: boolean) => void) => {
      if (isAllowedOrigin(origin)) {
        callback(null, true);
      } else {
        callback(new Error('Origin not allowed by CORS'));
      }
    },
    methods: ['GET', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'Accept-Language'],
  });

  app.useGlobalPipes(new SanitizeMongoPipe());
  app.use(compression());
  await app.listen(process.env.PORT ?? 3000, '0.0.0.0');
}
bootstrap();
