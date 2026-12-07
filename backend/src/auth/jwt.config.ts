import { ConfigService } from '@nestjs/config';

const DEVELOPMENT_JWT_SECRET = 'fallback_secret';
const KNOWN_INSECURE_SECRETS = new Set([
  'fallback_secret',
  'super-secret-jwt-key',
  'secret',
  'changeme',
  'jwt_secret',
]);

export function getJwtSecret(configService: ConfigService): string {
  const secret = (configService.get<string>('JWT_SECRET') || process.env.JWT_SECRET || '').trim();
  const isProd = process.env.NODE_ENV === 'production' || Boolean(process.env.VERCEL);

  if (isProd) {
    if (!secret || secret.length < 32 || KNOWN_INSECURE_SECRETS.has(secret)) {
      throw new Error(
        'JWT_SECRET must be set to a strong secret (>= 32 characters) in production.',
      );
    }
    return secret;
  }

  if (secret.length > 0) {
    return secret;
  }

  console.warn(
    'JWT_SECRET is not set. Falling back to a development-only secret.',
  );
  return DEVELOPMENT_JWT_SECRET;
}
