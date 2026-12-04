import { randomBytes } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { POST as loginRoute } from '@/app/api/v1/auth/login/route';
import { PUT as recordRoute } from '@/app/api/v1/me/recently-viewed/[productId]/route';
import { DELETE as clearRoute, GET as listRoute } from '@/app/api/v1/me/recently-viewed/route';
import type { Actor } from '@/server/core/actor';
import { db } from '@/server/db/client';
import { products } from '@/server/db/schema';
import { eq } from 'drizzle-orm';
import { makeAdmin, makeCustomer, makeProduct, makeSeller } from '../helpers/factory';

/**
 * PKG-APP-ESSENTIALS-01 — «شوفتها مؤخراً» for the app: the last 20 opened products per signed-in user,
 * newest first. Recording is an idempotent upsert (re-opening bumps the product to the top, never duplicates),
 * only publicly visible products are recorded or listed, and «مسح السجل» clears everything. Visitors stay
 * device-only — the server routes require a session (the app stores guest history locally).
 */
type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const BASE = 'http://localhost/api/v1';
const key = () => randomBytes(18).toString('base64url');

async function call(h: unknown, path: string, opts: { method?: string; token?: string; idem?: string | null; params?: Record<string, string> } = {}) {
  const headers: Record<string, string> = { 'x-edmn-installation': key() };
  if (opts.token) headers.authorization = `Bearer ${opts.token}`;
  if (opts.idem !== null && opts.method && opts.method !== 'GET') headers['idempotency-key'] = opts.idem ?? key();
  const res = await (h as Handler)(new Request(`${BASE}${path}`, { method: opts.method ?? 'GET', headers }), { params: Promise.resolve(opts.params ?? {}) });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}
const record = (productId: string, token?: string, idem?: string | null) => call(recordRoute, `/me/recently-viewed/${productId}`, { method: 'PUT', token, idem, params: { productId } });
const list = (token?: string) => call(listRoute, '/me/recently-viewed', { token });
const clear = (token?: string) => call(clearRoute, '/me/recently-viewed', { method: 'DELETE', token });

async function login(email: string) {
  const res = await (loginRoute as unknown as Handler)(
    new Request(`${BASE}/auth/login`, { method: 'POST', headers: { 'content-type': 'application/json', 'x-edmn-installation': key() }, body: JSON.stringify({ identifier: email, password: 'Test@12345', device: { installationId: key(), platform: 'ANDROID' } }) }),
    { params: Promise.resolve({}) },
  );
  return ((await res.json()) as { tokens: { accessToken: string } }).tokens.accessToken;
}

let admin: Actor;
let p1: string;
let p2: string;
beforeAll(async () => {
  admin = await makeAdmin();
  const s = await makeSeller(admin);
  p1 = (await makeProduct(s.actor, admin, { title: 'سماعة شوفتها مؤخراً' })).productId;
  p2 = (await makeProduct(s.actor, admin, { title: 'شاحن شوفتها مؤخراً' })).productId;
});

describe('recently viewed (PKG-APP-ESSENTIALS-01)', () => {
  it('requires a session and an idempotency key on writes; records, de-dupes and orders newest first', async () => {
    const c = await makeCustomer();
    const t = await login(c.user.email!);

    expect((await list()).status).toBe(401);
    expect((await record(p1)).status).toBe(401);
    expect((await record(p1, t, null)).status).toBe(400);

    expect((await record(p1, t)).status).toBe(200);
    expect((await record(p2, t)).status).toBe(200);
    // Re-opening p1 bumps it above p2 — one row per product, no duplicates.
    expect((await record(p1, t)).status).toBe(200);
    const r = await list(t);
    expect(r.status).toBe(200);
    expect(r.body.productIds).toEqual([p1, p2]);
    expect(r.body.items).toHaveLength(2);
    expect(r.body.items[0].titleAr).toContain('سماعة');
  });

  it('per-user isolation: my history never leaks into another account', async () => {
    const a = await makeCustomer();
    const b = await makeCustomer();
    const at = await login(a.user.email!);
    const bt = await login(b.user.email!);
    await record(p1, at);
    expect((await list(bt)).body.productIds ?? []).not.toContain(p1);
  });

  it('keeps only the last 20', async () => {
    const c = await makeCustomer();
    const t = await login(c.user.email!);
    const s = await makeSeller(admin);
    const ids: string[] = [];
    for (let i = 0; i < 25; i++) {
      const id = (await makeProduct(s.actor, admin, { title: `منتج حديث رقم ${i}` })).productId;
      ids.push(id);
      expect((await record(id, t)).status).toBe(200);
    }
    const r = await list(t);
    expect(r.body.productIds).toHaveLength(20);
    expect(r.body.productIds[0]).toBe(ids[24]); // newest first
    expect(r.body.productIds).not.toContain(ids[0]); // oldest pruned
  });

  it('a product that stops being publicly visible disappears from the list but stays recorded', async () => {
    const c = await makeCustomer();
    const t = await login(c.user.email!);
    await record(p2, t);
    expect((await list(t)).body.productIds).toContain(p2);
    await db.update(products).set({ status: 'SUSPENDED' }).where(eq(products.id, p2));
    expect((await list(t)).body.productIds ?? []).not.toContain(p2);
    await db.update(products).set({ status: 'LIVE' }).where(eq(products.id, p2));
    expect((await list(t)).body.productIds).toContain(p2); // reappears when visible again
  });

  it('«مسح السجل» clears everything; clearing an empty history is a no-op', async () => {
    const c = await makeCustomer();
    const t = await login(c.user.email!);
    await record(p1, t);
    expect((await clear(t)).status).toBe(200);
    expect((await list(t)).body.productIds).toEqual([]);
    expect((await clear(t)).status).toBe(200);
  });
});
