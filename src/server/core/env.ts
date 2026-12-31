import { z } from 'zod';
import { deploymentContext } from './deploy-policy';
import { validateEnvironment } from './runtime-env';

/**
 * Typed, validated environment configuration.
 * Business configuration (commissions, payment destinations, settlement rules…) does NOT live here:
 * it lives in the database (system_settings, commission_rules, payment_destinations) so that
 * authorized admins can change it at runtime with an audit trail.
 */
const bool = z
  .enum(['true', 'false', '1', '0', ''])
  .optional()
  .transform((v) => v === 'true' || v === '1');

const schema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  /** Deployment kind. Required whenever NODE_ENV=production so staging/production behaviour is never implied by a missing variable. */
  EDMN_ENVIRONMENT: z.enum(['development', 'local', 'test', 'staging', 'production']).optional(),
  APP_URL: z.string().url().default('http://localhost:3000'),
  SELLER_APP_URL: z.string().url().default('http://localhost:3000/seller'),
  ADMIN_APP_URL: z.string().url().default('http://localhost:3000/admin'),
  ENFORCE_HOSTS: bool,
  SELLER_HOST: z.string().default('seller.edmneg.com'),
  ADMIN_HOST: z.string().default('admin.edmneg.com'),
  DATABASE_URL: z.string().min(1),
  DATABASE_POOL_MAX: z.coerce.number().int().positive().default(10),
  SESSION_SECRET: z.string().min(32),
  DATA_ENCRYPTION_KEY: z.string().min(32),
  SESSION_TTL_HOURS: z.coerce.number().int().positive().default(720),
  ADMIN_SESSION_TTL_HOURS: z.coerce.number().int().positive().default(12),
  COOKIE_SECURE: bool,
  STORAGE_DRIVER: z.enum(['local', 'database']).default('local'),
  STORAGE_LOCAL_ROOT: z.string().default('./storage'),
  UPLOAD_MAX_IMAGE_MB: z.coerce.number().positive().default(8),
  UPLOAD_MAX_DOCUMENT_MB: z.coerce.number().positive().default(10),
  MAIL_DRIVER: z.enum(['log', 'smtp']).default('log'),
  MAIL_FROM: z.string().default('EDMN <no-reply@example.com>'),
  SMTP_HOST: z.string().optional(),
  SMTP_PORT: z.coerce.number().int().optional(),
  SMTP_USER: z.string().optional(),
  SMTP_PASSWORD: z.string().optional(),
  /** Web Push (VAPID). Push is reported as NOT CONFIGURED (never faked) while these are absent. */
  VAPID_PUBLIC_KEY: z.string().optional(),
  VAPID_PRIVATE_KEY: z.string().optional(),
  VAPID_SUBJECT: z.string().optional(),
  /** PKG-ENGAGE-01: Google/Apple sign-in + installments mock. Absent = that provider is OFF (button hidden, token refused). */
  GOOGLE_OAUTH_WEB_CLIENT_ID: z.string().optional(),
  GOOGLE_OAUTH_ANDROID_CLIENT_ID: z.string().optional(),
  GOOGLE_OAUTH_IOS_CLIENT_ID: z.string().optional(),
  APPLE_SIGNIN_CLIENT_IDS: z.string().optional(),
  INSTALLMENTS_MOCK_WEBHOOK_SECRET: z.string().optional(),
  /**
   * PKG-LINKS-01: App Links / Universal Links verification files. Real values are injected at publish time
   * (never committed): empty fails safe — the platforms keep opening the website. docs/mobile/DEEP_LINKS.md.
   */
  APP_LINKS_ANDROID_PACKAGE: z.string().default('com.edmneg.edmn_customer'),
  APP_LINKS_ANDROID_SHA256: z.string().default(''),
  APP_LINKS_IOS_TEAM_ID: z.string().default(''),
  APP_LINKS_IOS_BUNDLE_ID: z.string().default('com.edmneg.edmnCustomer'),
  SMS_DRIVER: z.enum(['log', 'http', 'smsmisr']).default('log'),
  SMS_HTTP_URL: z.string().optional(),
  SMS_HTTP_TOKEN: z.string().optional(),
  SMS_SENDER_ID: z.string().default('EDMN'),
  // NOTIFY-01: Egyptian provider driver (SMS Misr) + fallback + per-process rate limit.
  SMS_MISR_USERNAME: z.string().optional(),
  SMS_MISR_PASSWORD: z.string().optional(),
  SMS_MISR_BASE_URL: z.string().default('https://smsmisr.com'),
  /** SMS Misr's own test environment (environment=2): the provider answers as for a real send but delivers and charges nothing. Refused in production. */
  SMS_MISR_TEST_MODE: bool,
  SMS_FALLBACK_DRIVER: z.enum(['none', 'log', 'http']).default('none'),
  SMS_RATE_LIMIT_PER_MINUTE: z.coerce.number().int().min(1).max(600).default(60),
  // NOTIFY-01: device-push keys from env so staging works the moment the keys are set. The admin-managed
  // encrypted rows in device_push_credentials take precedence when both exist.
  FCM_SERVICE_ACCOUNT_JSON_B64: z.string().optional(),
  APNS_KEY_P8_B64: z.string().optional(),
  APNS_KEY_ID: z.string().optional(),
  APNS_TEAM_ID: z.string().optional(),
  APNS_BUNDLE_ID: z.string().optional(),
  APNS_SANDBOX: z.enum(['true', 'false']).optional(),
  LOG_LEVEL: z.enum(['debug', 'info', 'warn', 'error']).default('info'),
  WORKER_POLL_MS: z.coerce.number().int().positive().default(5000),
});

export type Env = z.infer<typeof schema>;

let cached: Env | null = null;

/** Every reason a production build must refuse to boot (empty = safe). Pure: also used by tests. */
export function unsafeProductionConfig(e: Env, raw: Record<string, string | undefined> = process.env): string[] {
  const problems: string[] = [];
  if (e.NODE_ENV !== 'production') return problems;
  if (e.SESSION_SECRET.startsWith('replace-with')) problems.push('SESSION_SECRET is a placeholder');
  if (e.DATA_ENCRYPTION_KEY.startsWith('replace-with')) problems.push('DATA_ENCRYPTION_KEY is a placeholder');
  if (!e.APP_URL.startsWith('https://')) problems.push('APP_URL must be https in production');
  if (e.MAIL_DRIVER === 'smtp' && !e.SMTP_HOST) problems.push('SMTP_HOST required for smtp mail driver');
  if (e.SMS_DRIVER === 'http' && !e.SMS_HTTP_URL) problems.push('SMS_HTTP_URL required for http sms driver');
  if (e.SMS_DRIVER === 'smsmisr' && (!e.SMS_MISR_USERNAME || !e.SMS_MISR_PASSWORD)) problems.push('SMS_MISR_USERNAME and SMS_MISR_PASSWORD required for the smsmisr driver');
  if (!e.EDMN_ENVIRONMENT) problems.push('EDMN_ENVIRONMENT must be set to "staging" or "production" for a production build');
  if (e.EDMN_ENVIRONMENT && !['staging', 'production'].includes(e.EDMN_ENVIRONMENT)) problems.push(`EDMN_ENVIRONMENT=${e.EDMN_ENVIRONMENT} is not allowed for a production build (use "staging" or "production")`);
  if (e.EDMN_ENVIRONMENT === 'production' && !raw.VERCEL && raw.TRUSTED_PROXY !== 'true') {
    // SEC-04 M2: a self-hosted production build behind no declared proxy cannot know a client IP, so every
    // per-IP limit collapses into one shared bucket. Refuse to boot instead of degrading silently.
    problems.push('TRUSTED_PROXY must be "true" in a self-hosted production deployment (client IPs are otherwise unknown)');
  }
  if (e.EDMN_ENVIRONMENT === 'production') {
    // Demo/E2E fixtures and their credentials never belong to production (fail closed at boot).
    for (const k of ['STAGING_DEMO_PASSWORD', 'STAGING_ADMIN_PASSWORD', 'STAGING_TOTP_SECRET']) if (raw[k]) problems.push(`${k} must not be set in production`);
    if (/^(true|1)$/i.test(raw.SEED_DEMO ?? '')) problems.push('SEED_DEMO must not be enabled in production');
    // SMS is optional to boot (SMS-dependent flows are refused without it — see smsAvailable()).
    if (e.MAIL_DRIVER !== 'smtp') problems.push('MAIL_DRIVER=smtp is required in production');
  }
  return problems;
}

export function env(): Env {
  if (cached) return cached;
  // A preview validates (and only ever uses) its own isolated database URL — deploy-policy.ts.
  const source: Record<string, string | undefined> =
    deploymentContext(process.env) === 'PREVIEW' ? { ...process.env, DATABASE_URL: process.env.PREVIEW_DATABASE_URL, DATABASE_URL_UNPOOLED: undefined } : process.env;
  const parsed = schema.safeParse(source);
  if (!parsed.success) {
    const issues = parsed.error.issues.map((i) => `${i.path.join('.')}: ${i.message}`).join('\n');
    throw new Error(`Invalid environment configuration:\n${issues}`);
  }
  const e = parsed.data;
  // Batch 2: the variable policy (classification, forbidden/staging-only variables, public secrets). Never prints values.
  // (Inside the automated test process the policy is exercised by its own tests, not enforced at every env() call.)
  const problems = [...unsafeProductionConfig(e), ...(e.NODE_ENV === 'test' ? [] : validateEnvironment(source).errors)];
  if (problems.length) throw new Error(`Unsafe production configuration:\n${problems.join('\n')}`);
  cached = e;
  return e;
}

export const isProd = () => env().NODE_ENV === 'production';
export const cookieSecure = () => env().COOKIE_SECURE || isProd();
