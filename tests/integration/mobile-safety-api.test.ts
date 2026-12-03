import { randomBytes } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { POST as loginRoute } from '@/app/api/v1/auth/login/route';
import { GET as reasonsRoute } from '@/app/api/v1/content/report-reasons/route';
import { POST as reportRoute } from '@/app/api/v1/reports/route';
import { GET as blocksRoute, POST as addBlockRoute } from '@/app/api/v1/me/blocks/route';
import { DELETE as removeBlockRoute } from '@/app/api/v1/me/blocks/[targetType]/[targetId]/route';
import { GET as adminQueueRoute } from '@/app/api/v1/admin/safety/reports/route';
import type { Actor } from '@/server/core/actor';
import { ensurePaymentSetup, makeAdmin, makeCustomer, makeProduct, makeSeller } from '../helpers/factory';

/** Block and report through the REAL mobile route handlers: auth, idempotency, validation, and the staff-only queue. */
type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const BASE = 'http://localhost/api/v1';
const key = () => randomBytes(18).toString('base64url');

async function call(h: unknown, path: string, opts: { method?: string; body?: unknown; token?: string; params?: Record<string, string> } = {}) {
  const headers: Record<string, string> = { 'x-edmn-installation': key() };
  if (opts.body !== undefined) headers['content-type'] = 'application/json';
  if (opts.body !== undefined || opts.method === 'DELETE') headers['idempotency-key'] = key();
  if (opts.token) headers.authorization = `Bearer ${opts.token}`;
  const method = opts.method ?? (opts.body !== undefined ? 'POST' : 'GET');
  const res = await (h as Handler)(new Request(`${BASE}${path}`, { method, headers, body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined }), { params: Promise.resolve(opts.params ?? {}) });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}
async function login(email: string) {
  const r = await call(loginRoute, '/auth/login', { body: { identifier: email, password: 'Test@12345', device: { installationId: key(), platform: 'ANDROID' } } });
  expect(r.status, JSON.stringify(r.body)).toBe(200);
  return r.body.tokens.accessToken as string;
}

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

describe('mobile safety API', () => {
  it('reasons are public Egyptian-Arabic labels; report and block need a signed-in customer', async () => {
    const r = await call(reasonsRoute, '/content/report-reasons');
    expect(r.status).toBe(200);
    expect(r.body.items.length).toBeGreaterThanOrEqual(7);
    expect(r.body.items.every((x: { label: string }) => /[\u0600-\u06FF]/.test(x.label))).toBe(true);
    const anon = await call(reportRoute, '/reports', { body: { targetType: 'PRODUCT', targetId: '00000000-0000-4000-8000-000000000000', reason: 'SCAM' } });
    expect(anon.status).toBe(401);
    expect((await call(blocksRoute, '/me/blocks')).status).toBe(401);
  });

  it('report a listing: validates, de-duplicates, unknown target is 404', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 120_00 });
    const c = await makeCustomer();
    const t = await login(c.user.email!);
    expect((await call(reportRoute, '/reports', { token: t, body: { targetType: 'PRODUCT', targetId: p.productId, reason: 'NOT_A_REASON' } })).status).toBe(422);
    expect((await call(reportRoute, '/reports', { token: t, body: { targetType: 'PRODUCT', targetId: '00000000-0000-4000-8000-000000000000', reason: 'SCAM' } })).status).toBe(404);
    const ok = await call(reportRoute, '/reports', { token: t, body: { targetType: 'PRODUCT', targetId: p.productId, reason: 'COUNTERFEIT', note: 'منتج مقلد' } });
    expect(ok.status, JSON.stringify(ok.body)).toBe(200);
    expect(ok.body.status).toBe('NEW');
    const dup = await call(reportRoute, '/reports', { token: t, body: { targetType: 'PRODUCT', targetId: p.productId, reason: 'COUNTERFEIT' } });
    expect(dup.status).toBe(409);
  });

  it('block and unblock a store through the API; self-block is refused; the list is private to the blocker', async () => {
    const s = await makeSeller(admin);
    const c = await makeCustomer();
    const other = await makeCustomer();
    const t = await login(c.user.email!);
    const ot = await login(other.user.email!);
    const added = await call(addBlockRoute, '/me/blocks', { token: t, body: { targetType: 'SELLER', targetId: s.actor.sellerId } });
    expect(added.status, JSON.stringify(added.body)).toBe(200);
    expect(added.body.sellerIds).toContain(s.actor.sellerId);
    expect((await call(blocksRoute, '/me/blocks', { token: ot })).body.sellerIds).not.toContain(s.actor.sellerId);
    expect((await call(addBlockRoute, '/me/blocks', { token: t, body: { targetType: 'USER', targetId: c.user.id } })).status).toBeGreaterThanOrEqual(400);
    // The apps only know the public store slug.
    const slugBlocked = await call(addBlockRoute, '/me/blocks', { token: ot, body: { targetType: 'SELLER', storeSlug: 'no-such-store-slug' } });
    expect(slugBlocked.status).toBe(404);
    expect((await call(addBlockRoute, '/me/blocks', { token: ot, body: { targetType: 'SELLER' } })).status).toBe(422);
    const removed = await call(removeBlockRoute, `/me/blocks/SELLER/${s.actor.sellerId}`, { token: t, method: 'DELETE', params: { targetType: 'SELLER', targetId: s.actor.sellerId! } });
    expect(removed.status, JSON.stringify(removed.body)).toBe(200);
    expect((await call(blocksRoute, '/me/blocks', { token: t })).body.sellerIds).not.toContain(s.actor.sellerId);
  });

  it('the staff reports queue is not reachable with a customer token', async () => {
    const c = await makeCustomer();
    const t = await login(c.user.email!);
    const r = await call(adminQueueRoute, '/admin/safety/reports', { token: t });
    expect([401, 403]).toContain(r.status);
  });
});
