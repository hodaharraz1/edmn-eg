import { randomUUID } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { afterAll, afterEach, describe, expect, it } from 'vitest';
import { resetSettings } from '../helpers/settings';
import { db } from '@/server/db/client';
import { jobs, notificationPreferences, systemSettings } from '@/server/db/schema';
import { notify } from '@/server/modules/notifications/notify';
import { deliverDevicePush, pushCategoryForEvent, setDevicePushSender, type DevicePushMessage } from '@/server/modules/notifications/device-push';
import { POST as loginRoute } from '@/app/api/v1/auth/login/route';
import { POST as postPush } from '@/app/api/v1/me/devices/push-token/route';
import { randomBytes } from 'node:crypto';
import { prefsFor, savePrefs } from '@/server/modules/notifications/message-alerts';
import { updateSetting } from '@/server/modules/settings';
import { makeAdmin, makeCustomer, makeUser } from '../helpers/factory';

type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const inst = () => randomBytes(18).toString('base64url');
const PUSH_TOKEN = 'fcm-test-token-' + 'b'.repeat(140);

async function call(h: Handler, path: string, opts: { method?: string; body?: unknown; token?: string; idem?: string } = {}) {
  const headers: Record<string, string> = { 'x-edmn-installation': inst() };
  if (opts.body !== undefined) headers['content-type'] = 'application/json';
  if (opts.token) headers.authorization = `Bearer ${opts.token}`;
  if (opts.idem) headers['idempotency-key'] = opts.idem;
  const res = await h(new Request(`http://localhost/api/v1${path}`, { method: opts.method ?? (opts.body !== undefined ? 'POST' : 'GET'), headers, body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined }), {
    params: Promise.resolve({}),
  });
  return { status: res.status, body: JSON.parse(await res.text()) };
}

/** Real route chain: login registers the device, then the push-token route binds a token to it. */
async function registerDeviceAndToken(userId: string, email: string) {
  const installationId = inst();
  const login = await call(loginRoute as Handler, '/auth/login', {
    body: { identifier: email, password: 'Test@12345', device: { installationId, platform: 'ANDROID', deviceName: 'Pixel', appVersion: '1.0.0' } },
  });
  expect(login.status, JSON.stringify(login.body)).toBe(200);
  const reg = await call(postPush as Handler, '/me/devices/push-token', { token: login.body.tokens.accessToken, body: { token: PUSH_TOKEN }, idem: randomUUID() });
  expect(reg.status).toBe(200);
  return userId;
}

/**
 * PKG-APP-ESSENTIALS-01 (server increment): notify() fans out device push through a worker job that
 * re-checks the per-category preference and the master switch, carrying the notification `link` in
 * the push data for tap routing. New notification_preferences columns: orders/deals/wallet/staff push.
 */
describe('device-push fan-out (PKG-APP-ESSENTIALS-01)', () => {
  const sent: { userId: string; message: DevicePushMessage }[] = [];
  afterEach(async () => {
    sent.length = 0;
    setDevicePushSender();
    await db.delete(notificationPreferences);
    await db.delete(jobs).where(eq(jobs.type, 'notify.device-push'));
    await db.delete(systemSettings).where(eq(systemSettings.key, 'notifications.devicePushEnabled'));
  });
  afterAll(() => resetSettings('notifications.devicePushEnabled', 'notifications.devicePushDriver'));

  async function enableWithCapture() {
    const admin = await makeAdmin();
    await updateSetting(admin, 'notifications.devicePushEnabled', true, 'اختبار تشغيل الإشعارات');
    setDevicePushSender({
      driver: 'test-capture',
      async send(target, message) {
        sent.push({ userId: target.token, message });
      },
    });
  }

  it('notify() enqueues one notify.device-push job with the event, fresh users and link', async () => {
    const c = await makeCustomer();
    await db.delete(jobs).where(eq(jobs.type, 'notify.device-push')); // fixture-creation notifications are not under test
    await db.transaction((tx) => notify(tx, { event: 'ORDER_CREATED', userIds: [c.user.id], vars: { order: 'EDMN-1' }, link: '/account/orders/EDMN-1', dedupeKey: `t:${randomUUID()}` }));
    const [job] = await db.select().from(jobs).where(eq(jobs.type, 'notify.device-push'));
    const p = job.payload as { event: string; userIds: string[]; link: string | null };
    expect(p.event).toBe('ORDER_CREATED');
    expect(p.userIds).toEqual([c.user.id]);
    expect(p.link).toBe('/account/orders/EDMN-1');
  });

  it('a deduped retry never enqueues a second push job', async () => {
    const c = await makeCustomer();
    const key = `t:${randomUUID()}`;
    await db.delete(jobs).where(eq(jobs.type, 'notify.device-push'));
    for (let i = 0; i < 3; i++) await db.transaction((tx) => notify(tx, { event: 'ORDER_CREATED', userIds: [c.user.id], vars: { order: 'EDMN-1' }, dedupeKey: key }));
    expect((await db.select().from(jobs).where(eq(jobs.type, 'notify.device-push')))).toHaveLength(1);
  });

  it('deliverDevicePush sends with event+link in data when the category toggle is on', async () => {
    const c = await makeCustomer();
    await enableWithCapture();
    await registerDeviceAndToken(c.user.id, c.user.email!);
    const r = await deliverDevicePush(db, { event: 'ORDER_CREATED', userIds: [c.user.id], title: 't', body: 'b', link: '/account/orders/EDMN-1' });
    expect(r).toEqual({ sent: 1, skipped: 0 });
    expect(sent[0].message.data).toEqual({ event: 'ORDER_CREATED', link: '/account/orders/EDMN-1' });
  });

  it.each([
    ['ordersPush', 'ORDER_CREATED'],
    ['dealsPush', 'DISPUTE_OPENED'],
    ['walletPush', 'WITHDRAWAL_UPDATED'],
    ['staffPush', 'OPS_ALERT'],
    ['messagesPush', 'MESSAGE_RECEIVED'],
  ] as const)('turning %s off suppresses the push for %s', async (pref, event) => {
    const u = await makeCustomer();
    await enableWithCapture();
    await savePrefs(u.user.id, { [pref]: false });
    await registerDeviceAndToken(u.user.id, u.user.email!);
    const r = await deliverDevicePush(db, { event, userIds: [u.user.id], title: 't', body: 'b', link: null });
    expect(r).toEqual({ sent: 0, skipped: 1 });
    expect(sent).toHaveLength(0);
  });

  it('an unmapped event (account/security) always pushes — no toggle governs it', async () => {
    const u = await makeCustomer();
    await enableWithCapture();
    await registerDeviceAndToken(u.user.id, u.user.email!);
    const r = await deliverDevicePush(db, { event: 'ACCOUNT_SECURITY', userIds: [u.user.id], title: 't', body: 'b', link: '/account/security' });
    expect(r.sent).toBe(1);
  });

  it('the master switch OFF suppresses the fan-out even with toggles on (fails closed)', async () => {
    const c = await makeCustomer();
    await registerDeviceAndToken(c.user.id, c.user.email!);
    const r = await deliverDevicePush(db, { event: 'ORDER_CREATED', userIds: [c.user.id], title: 't', body: 'b', link: null });
    expect(r.sent).toBe(0);
    expect(sent).toHaveLength(0);
  });

  it('preferences round-trip the new category toggles through prefsFor/savePrefs', async () => {
    const u = await makeUser({});
    await savePrefs(u.id, { ordersPush: false, walletPush: false });
    const p = await prefsFor(db, u.id);
    expect(p.ordersPush).toBe(false);
    expect(p.walletPush).toBe(false);
    expect(p.dealsPush).toBe(true); // untouched stays default
    expect(p.messagesPush).toBe(true);
  });

  it('pushCategoryForEvent maps the event families and leaves security unmapped', () => {
    expect(pushCategoryForEvent('ORDER_SHIPPED')).toBe('orders');
    expect(pushCategoryForEvent('EXTERNAL_DEAL_INVITED')).toBe('deals');
    expect(pushCategoryForEvent('WALLET_TOPUP_CREDITED')).toBe('wallet');
    expect(pushCategoryForEvent('FINANCE_MOVEMENT_DECIDED')).toBe('staff');
    expect(pushCategoryForEvent('MESSAGE_RECEIVED')).toBe('messages');
    expect(pushCategoryForEvent('ACCOUNT_SECURITY')).toBeNull();
  });
});
