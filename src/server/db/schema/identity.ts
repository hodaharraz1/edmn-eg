import { sql } from 'drizzle-orm';
import { bigint, bigserial, boolean, check, index, integer, jsonb, pgTable, primaryKey, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { createdAt, enumCheck, ts, updatedAt } from './_helpers';

/** CLOSED = account closed on request after all obligations were settled (history kept, PII pseudonymised). */
export const USER_STATUSES = ['ACTIVE', 'LOCKED', 'DISABLED', 'CLOSED'] as const;

export const users = pgTable(
  'users',
  {
    id: uuid().primaryKey().defaultRandom(),
    email: text(), // stored lower-cased
    phone: text(), // E.164 (+20…)
    fullName: text().notNull(),
    passwordHash: text().notNull(),
    status: text({ enum: USER_STATUSES }).notNull().default('ACTIVE'),
    isStaff: boolean().notNull().default(false),
    locale: text().notNull().default('ar'),
    emailVerifiedAt: ts(),
    phoneVerifiedAt: ts(),
    totpSecretEnc: text(),
    totpEnabledAt: ts(),
    /** Last accepted TOTP time-step; a code is accepted at most once (replay protection). */
    totpLastStep: bigint({ mode: 'number' }),
    passwordChangedAt: ts(),
    lastLoginAt: ts(),
    failedLoginCount: integer().notNull().default(0),
    /** End of the current escalating login delay (SEC-194); not a hard lock. */
    lockedUntil: ts(),
    /** Time of the last wrong password in the current streak; a streak older than 24h restarts. */
    lastFailedLoginAt: ts(),
    closedAt: ts(),
    anonymizedAt: ts(),
    /** Marketing messages consent. OFF by default; the customer can withdraw it anytime. Every change is in marketing_consent_events. */
    marketingOptIn: boolean().notNull().default(false),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    uniqueIndex('users_email_uq').on(t.email).where(sql`${t.email} is not null`),
    uniqueIndex('users_phone_uq').on(t.phone).where(sql`${t.phone} is not null`),
    enumCheck('users_status_chk', t.status, USER_STATUSES),
    index('users_staff_idx').on(t.isStaff),
  ],
);

export const MARKETING_CONSENT_ACTIONS = ['GRANT', 'WITHDRAW'] as const;

/** Dated marketing-consent log: every grant and withdrawal, never edited or deleted. */
export const marketingConsentEvents = pgTable(
  'marketing_consent_events',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    action: text({ enum: MARKETING_CONSENT_ACTIONS }).notNull(),
    channel: text(),
    createdAt: createdAt(),
  },
  (t) => [index('marketing_consent_events_user_idx').on(t.userId, t.createdAt)],
);

export const MARKETING_EXPORT_STATUSES = ['REQUESTED', 'EXECUTED', 'REJECTED'] as const;

/**
 * Marketing audience exports — three controls together: the dedicated permission, the requester's explicit
 * confirmation, and a DIFFERENT staff member's approval (DB-enforced). The file stays encrypted at rest
 * (AES-256-GCM, one-time passphrase shown once at execution); every request, execution, rejection and
 * download is audit-logged.
 */
export const marketingExports = pgTable(
  'marketing_exports',
  {
    id: uuid().primaryKey().defaultRandom(),
    requestedBy: uuid()
      .notNull()
      .references(() => users.id),
    requestReason: text().notNull(),
    status: text({ enum: MARKETING_EXPORT_STATUSES }).notNull().default('REQUESTED'),
    approvedBy: uuid().references(() => users.id),
    rowCount: integer(),
    /** Encrypted export file (base64 of the documented JSON envelope). Only the one-time passphrase opens it. */
    fileEnc: text(),
    fileName: text(),
    requestedAt: ts().notNull().defaultNow(),
    executedAt: ts(),
    rejectedAt: ts(),
    rejectReason: text(),
  },
  (t) => [
    enumCheck('marketing_exports_status_chk', t.status, MARKETING_EXPORT_STATUSES),
    check('marketing_exports_two_person_chk', sql`${t.approvedBy} is null or ${t.approvedBy} <> ${t.requestedBy}`),
    index('marketing_exports_status_idx').on(t.status, t.requestedAt),
  ],
);

/**
 * WEB / ADMIN = browser cookie sessions. MOBILE / ADMIN_MOBILE = device-bound sessions of the EDMN Customer App and the
 * EDMN Admin App (bearer access token + rotating refresh token, see src/server/auth/mobile.ts). Same table, same
 * revocation and password-change rules: there is one session model, with two transports.
 */
export const SESSION_SCOPES = ['WEB', 'ADMIN', 'MOBILE', 'ADMIN_MOBILE'] as const;

export const sessions = pgTable(
  'sessions',
  {
    id: text().primaryKey(), // sha256(token) — the raw token only exists in the cookie
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    scope: text({ enum: SESSION_SCOPES }).notNull(),
    mfaVerifiedAt: ts(),
    stepUpAt: ts(),
    ip: text(),
    userAgent: text(),
    createdAt: createdAt(),
    lastSeenAt: ts().notNull().defaultNow(),
    expiresAt: ts().notNull(),
    revokedAt: ts(),
  },
  (t) => [index('sessions_user_idx').on(t.userId), enumCheck('sessions_scope_chk', t.scope, SESSION_SCOPES)],
);

export const AUTH_TOKEN_PURPOSES = ['PASSWORD_RESET', 'EMAIL_VERIFY', 'PHONE_VERIFY'] as const;

export const authTokens = pgTable(
  'auth_tokens',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    purpose: text({ enum: AUTH_TOKEN_PURPOSES }).notNull(),
    tokenHash: text().notNull(),
    attempts: integer().notNull().default(0),
    expiresAt: ts().notNull(),
    usedAt: ts(),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('auth_tokens_hash_uq').on(t.tokenHash),
    index('auth_tokens_user_idx').on(t.userId, t.purpose),
    enumCheck('auth_tokens_purpose_chk', t.purpose, AUTH_TOKEN_PURPOSES),
  ],
);

/** Fixed-window rate limiting shared across app instances. */
export const rateLimits = pgTable(
  'rate_limits',
  {
    key: text().notNull(),
    windowStart: ts().notNull(),
    count: integer().notNull().default(0),
  },
  (t) => [primaryKey({ columns: [t.key, t.windowStart] })],
);

/* ───────── RBAC (staff) ───────── */
export const roles = pgTable('roles', {
  code: text().primaryKey(),
  nameAr: text().notNull(),
  nameEn: text().notNull(),
  description: text(),
  isSystem: boolean().notNull().default(false),
  createdAt: createdAt(),
});

export const rolePermissions = pgTable(
  'role_permissions',
  {
    roleCode: text()
      .notNull()
      .references(() => roles.code, { onDelete: 'cascade' }),
    permission: text().notNull(),
  },
  (t) => [primaryKey({ columns: [t.roleCode, t.permission] })],
);

export const userRoles = pgTable(
  'user_roles',
  {
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    roleCode: text()
      .notNull()
      .references(() => roles.code, { onDelete: 'restrict' }),
    grantedBy: uuid().references(() => users.id),
    createdAt: createdAt(),
  },
  (t) => [primaryKey({ columns: [t.userId, t.roleCode] })],
);

/**
 * SEC-04 M1: a PRIVILEGED role (SUPER_ADMIN, or any role carrying `roles.manage` or a money permission) is granted by
 * two different super admins. One requests (Maker), a DIFFERENT one approves (Checker) and executes the grant; the
 * row is then CONSUMED so a single approval can never be replayed. `decided_by <> requested_by` is a CHECK, and a
 * guard trigger makes the decision final and its identity columns immutable — a code path that forgets the service
 * rule still cannot approve itself or re-point an approval at another account.
 */
export const privilegedRoleRequests = pgTable(
  'privileged_role_requests',
  {
    id: uuid().primaryKey().defaultRandom(),
    targetUserId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    roleCode: text()
      .notNull()
      .references(() => roles.code, { onDelete: 'restrict' }),
    requestedBy: uuid()
      .notNull()
      .references(() => users.id),
    reason: text().notNull(),
    status: text().notNull().default('PENDING'),
    decidedBy: uuid().references(() => users.id),
    decidedAt: ts(),
    consumedAt: ts(),
    createdAt: createdAt(),
  },
  (t) => [
    index('privileged_role_requests_target_idx').on(t.targetUserId),
    check('privileged_role_requests_status_chk', sql`${t.status} in ('PENDING','APPROVED','REJECTED','CONSUMED','EXPIRED')`),
    check('privileged_role_requests_two_people_chk', sql`${t.decidedBy} is null or ${t.decidedBy} <> ${t.requestedBy}`),
    check('privileged_role_requests_reason_len_chk', sql`char_length(${t.reason}) >= 10`),
  ],
);

/* ───────── Reference data ───────── */
export const governorates = pgTable('governorates', {
  id: integer().primaryKey(),
  code: text().notNull().unique(),
  nameAr: text().notNull(),
  nameEn: text().notNull(),
  sortOrder: integer().notNull().default(0),
  isActive: boolean().notNull().default(true),
});

export const addresses = pgTable(
  'addresses',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    label: text(),
    recipientName: text().notNull(),
    phone: text().notNull(),
    governorateId: integer()
      .notNull()
      .references(() => governorates.id),
    city: text().notNull(),
    district: text(),
    street: text().notNull(),
    building: text(),
    floor: text(),
    apartment: text(),
    landmark: text(),
    /** Optional GPS pin {lat,lng,accuracy}, captured only after explicit browser permission; AES-GCM encrypted. */
    locationEnc: text(),
    isDefault: boolean().notNull().default(false),
    archivedAt: ts(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [index('addresses_user_idx').on(t.userId)],
);

/* ───────── Audit (append-only; UPDATE/DELETE blocked by trigger) ───────── */
export const auditLogs = pgTable(
  'audit_logs',
  {
    id: bigserial({ mode: 'number' }).primaryKey(),
    actorUserId: uuid(),
    actorType: text().notNull(), // CUSTOMER | SELLER | ADMIN | SYSTEM | ANONYMOUS
    action: text().notNull(),
    entityType: text().notNull(),
    entityId: text(),
    oldValues: jsonb(),
    newValues: jsonb(),
    reason: text(),
    ip: text(),
    userAgent: text(),
    requestId: text(),
    /** Transport the action came through: WEB | MOBILE | ADMIN_MOBILE | SYSTEM (null on rows written before Phase 1). */
    channel: text(),
    /** Mobile device id (mobile_devices.id) for actions taken from the mobile apps. */
    deviceId: uuid(),
    createdAt: createdAt(),
  },
  (t) => [
    index('audit_entity_idx').on(t.entityType, t.entityId),
    index('audit_actor_idx').on(t.actorUserId),
    index('audit_action_idx').on(t.action),
    index('audit_created_idx').on(t.createdAt),
  ],
);

/** Every status change of every state machine is recorded here (append-only). */
export const statusHistory = pgTable(
  'status_history',
  {
    id: bigserial({ mode: 'number' }).primaryKey(),
    entityType: text().notNull(),
    entityId: text().notNull(),
    fromStatus: text(),
    toStatus: text().notNull(),
    actorUserId: uuid(),
    actorType: text().notNull(),
    reason: text(),
    meta: jsonb(),
    createdAt: createdAt(),
  },
  (t) => [index('status_history_entity_idx').on(t.entityType, t.entityId, t.createdAt)],
);

/* ───────── System settings (typed in code; values editable by authorized admins) ───────── */
export const systemSettings = pgTable('system_settings', {
  key: text().primaryKey(),
  value: jsonb().notNull(),
  updatedBy: uuid().references(() => users.id),
  updatedAt: updatedAt(),
});

/**
 * One-row environment marker, written by the migration runner from EDMN_ENVIRONMENT. Once a database is
 * marked PRODUCTION it can never be re-marked, and DB triggers refuse demo/test fixtures in it
 * (accounts on `.local` domains, TEST payment destinations) whatever the application believes.
 */
export const DEPLOYMENT_ENVIRONMENTS = ['DEVELOPMENT', 'TEST', 'STAGING', 'PRODUCTION', 'PREVIEW'] as const;
export const deploymentEnvironment = pgTable(
  'deployment_environment',
  {
    id: boolean().primaryKey().default(true),
    environment: text({ enum: DEPLOYMENT_ENVIRONMENTS }).notNull(),
    markedAt: updatedAt(),
  },
  (t) => [check('deployment_environment_singleton_chk', sql`${t.id}`), enumCheck('deployment_environment_chk', t.environment, DEPLOYMENT_ENVIRONMENTS)],
);

/* ───────── Client idempotency keys (forms embed a key; retries return the original result) ───────── */
export const IDEMPOTENCY_STATUSES = ['IN_PROGRESS', 'COMPLETED'] as const;

/**
 * Request-level idempotency for mobile API mutations (Phase 1). scope = "<actor or device>:<METHOD path>", key = the
 * client's Idempotency-Key header. A replay with the same key and the same request returns the stored response; the
 * same key with a different request is refused. Domain-level keys (checkoutKey, clientKey, journal idempotency keys)
 * remain the authoritative money-safety mechanism; this table never replaces them.
 */
export const idempotencyKeys = pgTable(
  'idempotency_keys',
  {
    scope: text().notNull(),
    key: text().notNull(),
    resultRef: text(),
    requestHash: text(),
    status: text({ enum: IDEMPOTENCY_STATUSES }),
    responseStatus: integer(),
    responseBody: jsonb(),
    expiresAt: ts(),
    createdAt: createdAt(),
  },
  (t) => [primaryKey({ columns: [t.scope, t.key] })],
);

export const MOBILE_APPS = ['CUSTOMER', 'ADMIN'] as const;
export const MOBILE_PLATFORMS = ['IOS', 'ANDROID'] as const;

/**
 * A mobile app installation bound to one session at a time. The client-generated installation id is never trusted as
 * an identity: it only groups sessions, rate limits and audit rows per device. Revoking a device revokes its session.
 */
export const mobileDevices = pgTable(
  'mobile_devices',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    app: text({ enum: MOBILE_APPS }).notNull(),
    installationId: text().notNull(),
    platform: text({ enum: MOBILE_PLATFORMS }).notNull(),
    deviceName: text(),
    appVersion: text(),
    sessionId: text().references(() => sessions.id, { onDelete: 'set null' }),
    createdAt: createdAt(),
    lastSeenAt: ts().notNull().defaultNow(),
    revokedAt: ts(),
  },
  (t) => [
    index('mobile_devices_user_idx').on(t.userId),
    uniqueIndex('mobile_devices_installation_uq').on(t.userId, t.app, t.installationId),
    enumCheck('mobile_devices_app_chk', t.app, MOBILE_APPS),
    enumCheck('mobile_devices_platform_chk', t.platform, MOBILE_PLATFORMS),
  ],
);

/**
 * A push-notification token for a registered mobile device (PKG-PUSH-01). One row per device; the token is write-only
 * from the app and never shown to staff (console shows counts only). Sending stays off while
 * notifications.devicePushEnabled is false, and the only sender driver is the log driver — no FCM/APNs keys exist.
 */
export const devicePushTokens = pgTable(
  'device_push_tokens',
  {
    id: uuid().primaryKey().defaultRandom(),
    deviceId: uuid()
      .notNull()
      .references(() => mobileDevices.id, { onDelete: 'cascade' }),
    userId: uuid()
      .notNull()
      .references(() => users.id, { onDelete: 'cascade' }),
    /** The device push token, AES-GCM encrypted at rest (core/crypto `encrypt`) like web-push secrets; only the sender decrypts it. */
    tokenEnc: text().notNull(),
    /**
     * Which provider issued this token: FCM (firebase_messaging default on both platforms) or APNS (raw Apple token).
     * NULL = the app did not say; the sender routes NULL as FCM (PKG-PUSH-02).
     */
    provider: text(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [uniqueIndex('device_push_tokens_device_uq').on(t.deviceId), index('device_push_tokens_user_idx').on(t.userId)],
);

/**
 * Rotating refresh tokens (only the SHA-256 is stored). The family is the session: presenting a refresh token that was
 * already rotated revokes the whole session (token theft detection).
 */
export const mobileRefreshTokens = pgTable(
  'mobile_refresh_tokens',
  {
    id: uuid().primaryKey().defaultRandom(),
    sessionId: text()
      .notNull()
      .references(() => sessions.id, { onDelete: 'cascade' }),
    tokenHash: text().notNull(),
    createdAt: createdAt(),
    expiresAt: ts().notNull(),
    usedAt: ts(),
  },
  (t) => [uniqueIndex('mobile_refresh_tokens_hash_uq').on(t.tokenHash), index('mobile_refresh_tokens_session_idx').on(t.sessionId)],
);

/* ═══════════════ PKG-ENGAGE-01: Apple / Google sign-in links ═══════════════
 * One row per (provider, provider subject). A link is only ever created (a) for a brand-new account made from a
 * verified token, or (b) after the existing account proved ownership with its password. Never automatic by email.
 * Account closure deletes the rows (Apple requires the link to be removed on account deletion). */
export const SOCIAL_PROVIDERS = ['GOOGLE', 'APPLE'] as const;
export type SocialProvider = (typeof SOCIAL_PROVIDERS)[number];
export const userIdentities = pgTable(
  'user_identities',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: uuid().notNull().references(() => users.id, { onDelete: 'cascade' }),
    provider: text().notNull(),
    /** The provider's stable `sub` claim. */
    subject: text().notNull(),
    /** Email the provider reported at link time (informational; never used to match accounts). */
    email: text(),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('user_identities_provider_subject_uq').on(t.provider, t.subject),
    uniqueIndex('user_identities_user_provider_uq').on(t.userId, t.provider),
    enumCheck('user_identities_provider_chk', t.provider, SOCIAL_PROVIDERS),
  ],
);
