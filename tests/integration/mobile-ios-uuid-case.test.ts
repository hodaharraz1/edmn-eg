import { randomBytes } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { POST as loginRoute } from '@/app/api/v1/auth/login/route';
import { GET as checkoutGet } from '@/app/api/v1/checkout/route';
import { POST as addressPost } from '@/app/api/v1/me/addresses/route';
import { makeUser } from '../helpers/factory';

/**
 * Found by the iOS purchase tour: iOS sends ids as `UUID.uuidString`, which is upper case, and the checkout quote
 * looked its address up by comparing text, so the buyer's own address came back 404 «ملقيناش العنوان». This asks for
 * the quote with the address id in upper case, through the real route.
 */
type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const key = () => randomBytes(18).toString('base64url');

async function call(h: unknown, method: string, path: string, headers: Record<string, string>, body?: unknown) {
  const res = await (h as Handler)(
    new Request(`http://localhost/api/v1${path}`, { method, headers: { 'content-type': 'application/json', ...headers }, body: body === undefined ? undefined : JSON.stringify(body) }),
    { params: Promise.resolve({}) },
  );
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

describe('ids from the iOS client', () => {
  it('an upper-case address id selects the buyer’s own address in the checkout quote', async () => {
    const u = await makeUser();
    const install = key();
    const login = await call(loginRoute, 'POST', '/auth/login', { 'x-edmn-installation': install }, { identifier: u.email, password: 'Test@12345', device: { installationId: install, platform: 'IOS' } });
    expect(login.status, JSON.stringify(login.body)).toBe(200);
    const auth = { authorization: `Bearer ${login.body.tokens.accessToken}`, 'x-edmn-installation': install };
    const saved = await call(addressPost, 'POST', '/me/addresses', { ...auth, 'idempotency-key': key() }, { recipientName: 'اختبار الشاشات', phone: '01012345678', governorateId: 1, city: 'القاهرة', street: 'شارع التحرير ١٢', isDefault: true });
    expect(saved.status, JSON.stringify(saved.body)).toBe(201);
    const id = String(saved.body.id);
    const quote = await call(checkoutGet, 'GET', `/checkout?addressId=${id.toUpperCase()}`, auth);
    expect(quote.status, JSON.stringify(quote.body)).toBe(200);
    expect(quote.body.selectedAddressId).toBe(id);
  });
});
