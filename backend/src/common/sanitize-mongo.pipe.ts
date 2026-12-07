import { ArgumentMetadata, Injectable, PipeTransform } from '@nestjs/common';

const DANGEROUS_KEYS = new Set(['__proto__', 'constructor', 'prototype']);

function sanitizeValue(value: unknown, depth = 0): unknown {
  if (depth > 20 || value === null || value === undefined) {
    return value;
  }
  if (Array.isArray(value)) {
    return value.map(item => sanitizeValue(item, depth + 1));
  }
  if (typeof value === 'object' && !(value instanceof Date) && !Buffer.isBuffer(value)) {
    const clean: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value as Record<string, unknown>)) {
      if (DANGEROUS_KEYS.has(k) || k.startsWith('$') || k.includes('.')) {
        continue;
      }
      clean[k] = sanitizeValue(v, depth + 1);
    }
    return clean;
  }
  return value;
}

/**
 * Strips MongoDB operator keys (`$...`), dotted paths, and prototype-pollution keys
 * from incoming request bodies, queries, and params.
 */
@Injectable()
export class SanitizeMongoPipe implements PipeTransform {
  transform(value: unknown, _metadata: ArgumentMetadata): unknown {
    return sanitizeValue(value);
  }
}
