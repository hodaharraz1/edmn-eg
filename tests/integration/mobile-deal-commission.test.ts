import { randomBytes } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { POST as loginRoute } from '@/app/api/v1/auth/login/route';
import { GET as commissionRoute } from '@/app/api/v1/deals/commission/route';
import type { Actor } from '@/server/core/actor';
import { getSetting, updateSetting } from '@/server/modules/settings';
import { makeAdmin, makeUser } from '../helpers/factory';

/**
 * SAFE-DEALS: the read-only commission terms the apps show before a provider sets a price. They must be exactly the
 * settings the deal service freezes on a new deal, follow an admin change at once, and need a signed-in customer.
 */
type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const key = () => randomBytes(18).toString('base64url');

async function get(token?: string) {
  const headers: Record<string, string> = { 'x-edmn-installation': key() };
  if (token) headers.authorization = `Bearer ${token}`;
  const res = await (commissionRoute as Handler)(new Request('http://localhost/api/v1/deals/commission', { headers }), { params: Promise.resolve({}) });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

async function login(email: string) {
  const res = await (loginRoute as Handler)(
    new Request('http://localhost/api/v1/auth/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-edmn-installation': key() },
      body: JSON.stringify({ identifier: email, password: 'Test@12345', device: { installationId: key(), platform: 'ANDROID' } }),
    }),
    { params: Promise.resolve({}) },
  );
  const body = await res.json();
  expect(res.status, JSON.stringify(body)).toBe(200);
  return body.tokens.accessToken as string;
}

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
});

describe('GET /api/v1/deals/commission', () => {
  it('returns the settings a new deal is created with, and follows an admin change', async () => {
    const user = await makeUser();
    const token = await login(user.email!);

    const first = await get(token);
    expect(first.status).toBe(200);
    expect(first.body).toEqual({
      serviceCommissionBps: await getSetting('safeDeals.serviceCommissionBps'),
      advanceCommissionBps: await getSetting('safeDeals.advanceCommissionBps'),
      commissionPayer: await getSetting('safeDeals.commissionPayer'),
    });
    expect(Number.isInteger(first.body.serviceCommissionBps)).toBe(true);

    await updateSetting(admin, 'safeDeals.serviceCommissionBps', 300, 'commission terms test');
    await updateSetting(admin, 'safeDeals.commissionPayer', 'SPLIT', 'commission terms test');
    const after = await get(token);
    expect(after.status).toBe(200);
    expect(after.body.serviceCommissionBps).toBe(300);
    expect(after.body.commissionPayer).toBe('SPLIT');
    expect(after.body.advanceCommissionBps).toBe(first.body.advanceCommissionBps);
  });

  it('refuses a caller without a session', async () => {
    const anon = await get();
    expect(anon.status).toBe(401);
  });
});
