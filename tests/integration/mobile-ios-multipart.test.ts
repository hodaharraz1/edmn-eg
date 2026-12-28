import { randomBytes } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { POST as loginRoute } from '@/app/api/v1/auth/login/route';
import { POST as identityPost } from '@/app/api/v1/me/identity/route';
import { makeUser, png } from '../helpers/factory';

/**
 * Found by the iOS purchase tour: every upload from the iOS app came back 422 `invalid_multipart`, because its generated
 * client writes `filename` before `name` in each file part. This sends the National ID the way the app does, through
 * the real route, and expects it to be stored for review.
 */
type Handler = (req: Request, ctx: { params: Promise<Record<string, string>> }) => Promise<Response>;
const key = () => randomBytes(18).toString('base64url');
const BOUNDARY = '__X_SWIFT_OPENAPI_09876543210987654321';

function swiftBody(front: Buffer, back: Buffer): Buffer {
  const part = (headers: string[], body: Buffer | string) =>
    Buffer.concat([Buffer.from(`\r\n${headers.map((h) => `${h}\r\n`).join('')}\r\n`), Buffer.isBuffer(body) ? body : Buffer.from(body), Buffer.from(`\r\n--${BOUNDARY}`)]);
  return Buffer.concat([
    Buffer.from(`--${BOUNDARY}`),
    part(['content-disposition: form-data; name="legalName"', 'content-type: text/plain'], 'اختبار الشاشات تجربة'),
    part(['content-disposition: form-data; name="nationalId"', 'content-type: text/plain'], '29001011234567'),
    part(['content-disposition: form-data; filename="test.png"; name="front"', 'content-type: application/octet-stream'], front),
    part(['content-disposition: form-data; filename="test.png"; name="back"', 'content-type: application/octet-stream'], back),
    Buffer.from('--\r\n\r\n'),
  ]);
}

async function send(h: unknown, path: string, init: { headers: Record<string, string>; body: BodyInit }) {
  const res = await (h as Handler)(new Request(`http://localhost/api/v1${path}`, { method: 'POST', ...init }), { params: Promise.resolve({}) });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
}

describe('uploads from the iOS client', () => {
  it('the National ID with both photos, framed as swift-openapi-runtime frames it, goes to review', async () => {
    const u = await makeUser({ identity: false });
    const login = await send(loginRoute, '/auth/login', {
      headers: { 'content-type': 'application/json', 'x-edmn-installation': key() },
      body: JSON.stringify({ identifier: u.email, password: 'Test@12345', device: { installationId: key(), platform: 'IOS' } }),
    });
    expect(login.status, JSON.stringify(login.body)).toBe(200);
    const r = await send(identityPost, '/me/identity', {
      headers: {
        authorization: `Bearer ${login.body.tokens.accessToken}`,
        'content-type': `multipart/form-data; boundary=${BOUNDARY}`,
        'idempotency-key': key(),
        'x-edmn-installation': key(),
      },
      body: new Uint8Array(swiftBody(await png('idf'), await png('idb'))),
    });
    expect(r.status, JSON.stringify(r.body)).toBe(200);
    expect(r.body).toMatchObject({ status: 'PENDING_REVIEW', hasFront: true, hasBack: true, last4: '4567' });
  });
});
