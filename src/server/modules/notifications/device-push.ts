import { and, eq, isNull, sql } from 'drizzle-orm';
import { audit } from '@/server/audit/audit';
import { requirePermission, requireStepUp, requireUser, type Actor } from '@/server/core/actor';
import { decrypt, decryptJson, encrypt, encryptJson } from '@/server/core/crypto';
import { validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import { devicePushCredentials, devicePushTokens, mobileDevices, notificationPreferences, users } from '@/server/db/schema';
import { getSetting } from '@/server/modules/settings';
import { logger } from '@/server/core/logger';
import { env } from '@/server/core/env';
import type { SenderDeps } from './device-push-senders';

/**
 * MOBILE device push tokens (PKG-PUSH-01) — parallel to the existing encrypted WEB-push subscriptions (./push.ts):
 * this module is for the Flutter apps' FCM/APNs-style tokens. Registration only: the app binds a token to ITS OWN
 * installation (the session's mobile device — never to a client-supplied device id). Sending is behind
 * notifications.devicePushEnabled (default OFF) and the ONLY sender driver is the log driver: no FCM/APNs keys exist
 * anywhere in this codebase, and nothing is sent while the flag is off. Staff see counts per platform only — tokens
 * are never read back to any UI.
 */

export interface DevicePushMessage {
  title: string;
  body: string;
  data?: Record<string, string>;
}

/** Sender interface. A real FCM/APNs driver implements this later; the contract is already enforced by tests. */
export interface DevicePushSender {
  readonly driver: string;
  send(target: { token: string; platform: string }, message: DevicePushMessage): Promise<void>;
}

/**
 * The only driver today: writes the send intent to the server log. The token is never logged (length and platform
 * only) so a log drain can never leak a device token.
 */
export class LogDevicePushSender implements DevicePushSender {
  readonly driver = 'log';
  readonly sent: { platform: string; tokenLength: number; title: string; body: string }[] = [];
  async send(target: { token: string; platform: string }, message: DevicePushMessage): Promise<void> {
    const entry = { platform: target.platform, tokenLength: target.token.length, title: message.title, body: message.body };
    this.sent.push(entry);
    console.log(`[push:log] platform=${entry.platform} tokenLength=${entry.tokenLength} title=${JSON.stringify(entry.title)}`);
  }
}

let sender: DevicePushSender = new LogDevicePushSender();
/** Test/driver hook. The production default is (and stays) the log driver until the owner provisions FCM/APNs keys. */
export function setDevicePushSender(next?: DevicePushSender) {
  sender = next ?? new LogDevicePushSender();
}

function ownDevice(actor: Actor) {
  const userId = requireUser(actor);
  if (!actor.deviceId) throw validation('تسجيل إشعارات الجهاز متاح من تطبيق الموبايل فقط');
  return { userId, deviceId: actor.deviceId };
}

export const PUSH_TOKEN_PROVIDERS = ['FCM', 'APNS'] as const;
export type PushTokenProvider = (typeof PUSH_TOKEN_PROVIDERS)[number];

/** Register or refresh the push token of THIS installation (upsert per device). Audited; the token itself is never audited. */
export async function registerPushToken(actor: Actor, token: string, provider?: PushTokenProvider) {
  const { userId, deviceId } = ownDevice(actor);
  const trimmed = token.trim();
  if (trimmed.length < 16 || trimmed.length > 512) throw validation('رمز الإشعارات غير صالح');
  if (provider && !PUSH_TOKEN_PROVIDERS.includes(provider)) throw validation('نوع رمز الإشعارات غير صالح');
  return db.transaction(async (tx) => {
    const [device] = await tx.select().from(mobileDevices).where(and(eq(mobileDevices.id, deviceId), eq(mobileDevices.userId, userId), isNull(mobileDevices.revokedAt)));
    if (!device) throw validation('الجهاز غير مسجل أو تم إلغاؤه — سجّل الدخول من التطبيق مرة أخرى');
    await tx
      .insert(devicePushTokens)
      .values({ deviceId, userId, tokenEnc: encrypt(trimmed), provider: provider ?? null })
      .onConflictDoUpdate({ target: devicePushTokens.deviceId, set: { tokenEnc: encrypt(trimmed), provider: provider ?? null, updatedAt: new Date() } });
    await audit(tx, actor, { action: 'device.push_token_registered', entityType: 'user', entityId: userId, newValues: { deviceId, platform: device.platform } });
    return { registered: true as const, platform: device.platform as string };
  });
}

/** Remove THIS installation's push token (sign-out, opt-out). Idempotent: removing nothing is still ok. */
export async function unregisterPushToken(actor: Actor) {
  const { userId, deviceId } = ownDevice(actor);
  await db.transaction(async (tx) => {
    await tx.delete(devicePushTokens).where(and(eq(devicePushTokens.deviceId, deviceId), eq(devicePushTokens.userId, userId)));
    await audit(tx, actor, { action: 'device.push_token_removed', entityType: 'user', entityId: userId, newValues: { deviceId } });
  });
  return { registered: false as const };
}

/** Whether THIS installation currently has a registered token (for the app's notification settings). */
export async function pushTokenStatus(actor: Actor) {
  const { userId, deviceId } = ownDevice(actor);
  const [row] = await db.select({ id: devicePushTokens.id }).from(devicePushTokens).where(and(eq(devicePushTokens.deviceId, deviceId), eq(devicePushTokens.userId, userId)));
  return { registered: !!row, enabled: await getSetting('notifications.devicePushEnabled') };
}

// ── Live sending (PKG-PUSH-02) ──────────────────────────────────────────────────────────────────────────────

/**
 * Provider credentials live ONLY in device_push_credentials, encrypted with the same AES-GCM envelope as
 * web-push secrets (core/crypto). They are set from the admin notifications screen (settings.manage + step-up),
 * are never returned by any read API, and are never logged. Nothing about them exists in code or env.
 */
export async function saveDevicePushCredentials(actor: Actor, provider: PushTokenProvider, credentials: unknown) {
  requirePermission(actor, 'settings.manage');
  requireStepUp(actor);
  if (!PUSH_TOKEN_PROVIDERS.includes(provider)) throw validation('مزوّد إشعارات غير معروف');
  const { parseFcmCredentials, parseApnsCredentials } = await import('./device-push-senders');
  let parsed: unknown;
  try {
    parsed = provider === 'FCM' ? parseFcmCredentials(credentials) : parseApnsCredentials(credentials);
  } catch (e) {
    throw validation(e instanceof Error ? e.message : 'بيانات المزوّد غير مكتملة');
  }
  await db.transaction(async (tx) => {
    await tx
      .insert(devicePushCredentials)
      .values({ provider, secretEnc: encryptJson(parsed), updatedBy: actor.userId! })
      .onConflictDoUpdate({ target: devicePushCredentials.provider, set: { secretEnc: encryptJson(parsed), updatedBy: actor.userId!, updatedAt: new Date() } });
    await audit(tx, actor, { action: 'device.push_credentials_saved', entityType: 'device_push_credentials', entityId: provider });
  });
  return { saved: true as const, provider };
}

/** Staff view: which providers are configured and their NON-SECRET metadata only. Never the keys themselves. */
export async function devicePushCredentialsView(actor: Actor) {
  requirePermission(actor, 'settings.manage');
  const rows = await db.select().from(devicePushCredentials);
  return Promise.all(
    rows.map(async (r) => {
      const c = decryptJson<Record<string, unknown>>(r.secretEnc);
      const [by] = await db.select({ fullName: users.fullName }).from(users).where(eq(users.id, r.updatedBy));
      return {
        provider: r.provider,
        configured: true,
        meta:
          r.provider === 'FCM'
            ? { projectId: String(c.projectId ?? ''), clientEmail: String(c.clientEmail ?? '') }
            : { teamId: String(c.teamId ?? ''), keyId: String(c.keyId ?? ''), bundleId: String(c.bundleId ?? ''), sandbox: c.sandbox === true },
        updatedAt: r.updatedAt,
        updatedBy: by?.fullName ?? null,
      };
    }),
  );
}

type LiveSenders = Partial<Record<PushTokenProvider, { sendOutcome(t: { token: string; platform: string }, m: DevicePushMessage): Promise<import('./device-push-senders').SendOutcome> }>>;

let liveDeps: SenderDeps | undefined;
/** Tests only: inject fetch/http2 doubles into the live senders so no test touches the network. */
export function setLiveSenderDeps(deps?: SenderDeps) {
  liveDeps = deps;
}

/** Build the live senders from the encrypted credentials. Missing/invalid credentials FAIL CLOSED (no sender, no send). */
/**
 * NOTIFY-01: push credentials from env, so staging goes live the moment the keys are set (no admin round-trip).
 * The admin-managed encrypted rows below take precedence when both exist. Values are base64 in env so newlines
 * in PEM/JSON survive hosting dashboards. Never logged; a malformed value fails closed like a bad DB row.
 */
function envPushCredentials(): Array<{ provider: PushTokenProvider; credentials: unknown }> {
  const e = env();
  const out: Array<{ provider: PushTokenProvider; credentials: unknown }> = [];
  if (e.FCM_SERVICE_ACCOUNT_JSON_B64) {
    try {
      out.push({ provider: 'FCM', credentials: JSON.parse(Buffer.from(e.FCM_SERVICE_ACCOUNT_JSON_B64, 'base64').toString('utf8')) });
    } catch {
      logger.warn('push.env_credentials_invalid', { provider: 'FCM' });
    }
  }
  if (e.APNS_KEY_P8_B64 && e.APNS_KEY_ID && e.APNS_TEAM_ID && e.APNS_BUNDLE_ID) {
    try {
      out.push({
        provider: 'APNS',
        credentials: {
          teamId: e.APNS_TEAM_ID,
          keyId: e.APNS_KEY_ID,
          bundleId: e.APNS_BUNDLE_ID,
          privateKeyP8: Buffer.from(e.APNS_KEY_P8_B64, 'base64').toString('utf8'),
          sandbox: e.APNS_SANDBOX === 'true',
        },
      });
    } catch {
      logger.warn('push.env_credentials_invalid', { provider: 'APNS' });
    }
  }
  return out;
}

async function liveSenders(conn: DbOrTx): Promise<LiveSenders> {
  const rows = await conn.select().from(devicePushCredentials);
  const out: LiveSenders = {};
  const mod = await import('./device-push-senders');
  for (const ec of envPushCredentials()) {
    try {
      out[ec.provider] = ec.provider === 'FCM' ? new mod.FcmDevicePushSender(mod.parseFcmCredentials(ec.credentials), liveDeps) : new mod.ApnsDevicePushSender(mod.parseApnsCredentials(ec.credentials), liveDeps);
    } catch {
      logger.warn('push.env_credentials_invalid', { provider: ec.provider });
    }
  }
  for (const r of rows) {
    try {
      const c = decryptJson<unknown>(r.secretEnc);
      out[r.provider as PushTokenProvider] = r.provider === 'FCM' ? new mod.FcmDevicePushSender(mod.parseFcmCredentials(c), liveDeps) : new mod.ApnsDevicePushSender(mod.parseApnsCredentials(c), liveDeps);
    } catch {
      logger.warn('push.credentials_invalid', { provider: r.provider });
    }
  }
  return out;
}

/** Token without an explicit provider: firebase_messaging issues FCM tokens on BOTH platforms, so FCM is the safe default. */
function providerOf(row: { provider: string | null }): PushTokenProvider {
  return row.provider === 'APNS' ? 'APNS' : 'FCM';
}

/**
 * Send a push to every registered device of a user. The master switch is read on EVERY call: while
 * notifications.devicePushEnabled is false (the default) this is a no-op that sends nothing. The DRIVER is read
 * on every call too: 'log' (default) keeps the log driver; 'live' uses the real FCM/APNs senders built from the
 * encrypted server-side credentials, and a provider without valid credentials fails closed (no send, counted).
 */
export async function sendPushToUser(conn: DbOrTx, userId: string, message: DevicePushMessage) {
  if (!(await getSetting('notifications.devicePushEnabled', conn))) return { sent: 0, failed: 0, disabled: true as const };
  const driver = await getSetting('notifications.devicePushDriver', conn);
  const live = driver === 'live' ? await liveSenders(conn) : null;
  const rows = await conn
    .select({ id: devicePushTokens.id, tokenEnc: devicePushTokens.tokenEnc, provider: devicePushTokens.provider, platform: mobileDevices.platform })
    .from(devicePushTokens)
    .innerJoin(mobileDevices, and(eq(mobileDevices.id, devicePushTokens.deviceId), isNull(mobileDevices.revokedAt)))
    .where(eq(devicePushTokens.userId, userId));
  let sent = 0;
  let failed = 0;
  for (const r of rows) {
    const target = { token: decrypt(r.tokenEnc), platform: r.platform as string };
    try {
      if (!live) {
        await sender.send(target, message);
      } else {
        const s = live[providerOf(r)];
        if (!s) {
          // Fail closed: live mode without this provider's credentials sends nothing.
          failed += 1;
          logger.warn('push.no_credentials', { provider: providerOf(r) });
          continue;
        }
        const out = await s.sendOutcome(target, message);
        if (!out.ok) {
          if (out.invalidToken) {
            // The provider says the token is dead: remove it so it is never tried again.
            await conn.delete(devicePushTokens).where(eq(devicePushTokens.id, r.id));
            logger.info('push.token_pruned', { platform: target.platform });
          }
          failed += 1;
          continue;
        }
      }
      sent += 1;
    } catch (e) {
      failed += 1;
      logger.warn('push.send_failed', { driver: live ? 'live' : 'log', error: e instanceof Error ? e.message.slice(0, 40) : 'unknown' });
    }
  }
  return { sent, failed, disabled: false as const };
}

/** Staff view: registered-device counts per platform+app (notifications.manage, like the notifications page). NEVER returns tokens. */
export async function pushDeviceCounts(actor: Actor) {
  requirePermission(actor, 'notifications.manage');
  const rows = await db
    .select({ platform: mobileDevices.platform, app: mobileDevices.app, n: sql<number>`count(*)::int` })
    .from(devicePushTokens)
    .innerJoin(mobileDevices, and(eq(mobileDevices.id, devicePushTokens.deviceId), isNull(mobileDevices.revokedAt)))
    .groupBy(mobileDevices.platform, mobileDevices.app);
  return {
    enabled: await getSetting('notifications.devicePushEnabled'),
    total: rows.reduce((a, r) => a + r.n, 0),
    byPlatform: rows.map((r) => ({ platform: r.platform as string, app: r.app as string, count: r.n })),
  };
}

/* ---------- PKG-APP-ESSENTIALS-01: per-category fan-out from notify() ---------- */

export type PushCategory = 'orders' | 'deals' | 'wallet' | 'staff' | 'messages';

const CATEGORY_EVENTS: Record<Exclude<PushCategory, 'messages'>, readonly string[]> = {
  orders: [
    'ORDER_CREATED', 'PAYMENT_SUBMITTED', 'PAYMENT_CONFIRMED', 'PAYMENT_REJECTED',
    'SELLER_NEW_ORDER', 'SELLER_ORDER_CONFIRMED', 'SELLER_ORDER_CANCELLED', 'ORDER_SHIPPED',
    'BUYER_RECEIPT_CONFIRMED', 'SELLER_DELIVERY_REPORT_DUE', 'BUYER_RESPONSE_WINDOW_OPENED',
    'SHIPMENT_EXCEPTION', 'SELLER_RESPONSE_OVERDUE', 'SHIPMENT_OVERDUE', 'ORDER_SHIPMENT_UPDATE',
    'REFUND_UPDATED', 'REFUND_PAID', 'RETURN_REQUESTED', 'RETURN_UPDATED',
    'CANCELLATION_REQUESTED', 'DELIVERY_FOLLOW_UP',
  ],
  deals: ['DEAL_ENTITLED', 'EXTERNAL_DEAL_INVITED', 'EXTERNAL_DEAL_COMPLETED', 'DISPUTE_OPENED', 'DISPUTE_UPDATED', 'DISPUTE_RESOLVED', 'FLASH_DEAL_REVIEWED', 'PRICE_DROP_ALERT', 'BACK_IN_STOCK_ALERT'],
  wallet: [
    'WITHDRAWAL_REQUESTED', 'WITHDRAWAL_UPDATED', 'PAYOUT_METHOD_CHANGED', 'SELLER_FUNDS_RELEASED',
    'WALLET_TOPUP_SUBMITTED', 'WALLET_TOPUP_CREDITED', 'WALLET_TOPUP_REJECTED',
    'RECEIVING_DESTINATION_UPDATED', 'TIMEOUT_ENTITLEMENT',
  ],
  staff: ['FINANCE_MOVEMENT_DECIDED', 'FINANCE_MOVEMENT_REQUESTED', 'SAFETY_REPORT_FILED', 'OPS_ALERT'],
};

const EVENT_CATEGORY = new Map<string, Exclude<PushCategory, 'messages'>>(
  (Object.entries(CATEGORY_EVENTS) as [Exclude<PushCategory, 'messages'>, readonly string[]][]).flatMap(([cat, evs]) => evs.map((e) => [e, cat] as const)),
);

/**
 * The preference toggle an event falls under, or null when no toggle governs it
 * (account/security/seller-approval events always push; MESSAGE_* events are governed by
 * messagesPush but arrive through the message-alerts path, not notify()).
 */
export function pushCategoryForEvent(event: string): PushCategory | null {
  if (event.startsWith('MESSAGE_')) return 'messages';
  return EVENT_CATEGORY.get(event) ?? null;
}

const CATEGORY_PREF_KEY = { orders: 'ordersPush', deals: 'dealsPush', wallet: 'walletPush', staff: 'staffPush', messages: 'messagesPush' } as const;

/**
 * Worker handler for the 'notify.device-push' job: re-reads each recipient's preferences and the
 * master switch (inside sendPushToUser) and pushes only what the user still allows. Runs outside
 * the business transaction, so a pref flipped between commit and delivery is honoured.
 */
export async function deliverDevicePush(conn: DbOrTx, payload: { event: string; userIds: string[]; title: string; body: string; link: string | null }) {
  const category = pushCategoryForEvent(payload.event);
  const data: Record<string, string> = { event: payload.event };
  if (payload.link) data.link = payload.link;
  let sent = 0;
  let skipped = 0;
  for (const userId of payload.userIds) {
    if (category) {
      const [p] = await conn.select().from(notificationPreferences).where(eq(notificationPreferences.userId, userId));
      const allowed = p ? (p[CATEGORY_PREF_KEY[category]] as boolean) : true;
      if (!allowed) {
        skipped++;
        continue;
      }
    }
    const r = await sendPushToUser(conn, userId, { title: payload.title, body: payload.body, data });
    sent += r.sent;
  }
  return { sent, skipped };
}
