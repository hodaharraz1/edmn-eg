import { generateKeyPairSync, sign as rsaSign } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { userIdentities, users } from '@/server/db/schema';
import {
  readLinkToken,
  setMyPhone,
  socialLink,
  socialProviders,
  socialSignIn,
  signLinkToken,
  verifyIdToken,
  type Jwk,
  type SocialDeps,
} from '@/server/auth/social';
import { completeAccountClosure, requestAccountClosure, requestClosureExecution } from '@/server/modules/customers/closure';
import { makeAdmin, makeCustomer } from '../helpers/factory';
import { customerActor } from '@/server/auth/actors';

/**
 * PKG-ENGAGE-01 — Google/Apple sign-in. Nothing is signed with a real provider key: the tests mint their own RSA key,
 * publish it as the JWKS the verifier fetches, and then attack the token (bad signature, wrong audience, expired,
 * wrong issuer). A provider is only ON when its client id is configured.
 */

const CLIENT_ID = 'edmn-test.apps.googleusercontent.com';
const APPLE_CLIENT_ID = 'eg.edmn.test';
const env = { GOOGLE_OAUTH_WEB_CLIENT_ID: CLIENT_ID, APPLE_SIGNIN_CLIENT_IDS: APPLE_CLIENT_ID };
const NOW = Date.UTC(2026, 11, 1, 9, 0, 0);

const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const jwk: Jwk = { ...(publicKey.export({ format: 'jwk' }) as unknown as Jwk), kid: 'test-kid', alg: 'RS256', use: 'sig' };

const b64 = (o: unknown) => Buffer.from(JSON.stringify(o)).toString('base64url');
function mint(claims: Record<string, unknown>, header: Record<string, unknown> = { alg: 'RS256', kid: 'test-kid', typ: 'JWT' }, key = privateKey) {
  const body = `${b64(header)}.${b64(claims)}`;
  return `${body}.${rsaSign('RSA-SHA256', Buffer.from(body), key).toString('base64url')}`;
}
const googleClaims = (sub: string, over: Record<string, unknown> = {}) => ({
  iss: 'https://accounts.google.com',
  aud: CLIENT_ID,
  sub,
  email: `g-${sub}@gmail.example`,
  email_verified: true,
  name: 'محمود',
  iat: Math.floor(NOW / 1000) - 30,
  exp: Math.floor(NOW / 1000) + 600,
  ...over,
});
const deps = (over: Partial<SocialDeps> = {}): SocialDeps => ({ fetchJwks: async () => [jwk], now: () => NOW, env, ...over });

const device = { installationId: 'testinstall000000001', platform: 'IOS' as const };
const meta = { ip: '127.0.0.1', userAgent: 'test' };
let seq = 0;
const sub = () => `sub-${Date.now()}-${++seq}`;

beforeAll(async () => {
  // One live account for the link flow (factory password Test@12345).
  const c = await makeCustomer();
  shared = c;
});
let shared: Awaited<ReturnType<typeof makeCustomer>>;

describe('PKG-ENGAGE-01 — Google / Apple sign-in', () => {
  it('verifies a well-formed token and refuses every forged one with the same generic error', async () => {
    const good = await verifyIdToken('GOOGLE', mint(googleClaims('ok-1')), {}, deps());
    expect(good).toMatchObject({ provider: 'GOOGLE', subject: 'ok-1', emailVerified: true });
    const other = generateKeyPairSync('rsa', { modulusLength: 2048 }).privateKey;
    const bad = [
      mint(googleClaims('x'), undefined, other), // signed by a key we do not publish
      mint(googleClaims('x', { aud: 'someone-else.apps.googleusercontent.com' })), // wrong audience
      mint(googleClaims('x', { exp: Math.floor(NOW / 1000) - 5 })), // expired
      mint(googleClaims('x', { iss: 'https://evil.example' })), // wrong issuer
      mint(googleClaims('x', { iat: Math.floor(NOW / 1000) + 3600 })), // issued in the future
      'not-a-jwt',
    ];
    for (const t of bad) await expect(verifyIdToken('GOOGLE', t, {}, deps())).rejects.toThrow();
    // A nonce that was asked for must come back (raw or hashed).
    await expect(verifyIdToken('GOOGLE', mint(googleClaims('x')), { nonce: 'n-1' }, deps())).rejects.toThrow();
  });

  it('a provider with no client id configured is OFF: its token is refused and its button stays hidden', async () => {
    expect(socialProviders({})).toEqual({ google: false, apple: false });
    expect(socialProviders(env)).toEqual({ google: true, apple: true });
    expect(socialProviders({ APPLE_SIGNIN_CLIENT_IDS: APPLE_CLIENT_ID })).toEqual({ google: false, apple: true });
    await expect(verifyIdToken('APPLE', mint(googleClaims('x', { iss: 'https://appleid.apple.com' })), {}, deps({ env: { GOOGLE_OAUTH_WEB_CLIENT_ID: CLIENT_ID } }))).rejects.toThrow();
  });

  it('a new subject creates a customer account (email verified, no phone) and signs in; the second call just signs in', async () => {
    const s = sub();
    const first = await socialSignIn({ provider: 'GOOGLE', idToken: mint(googleClaims(s)) }, device, meta, deps());
    expect(first.status).toBe('SIGNED_IN');
    if (first.status !== 'SIGNED_IN') return;
    expect(first.created).toBe(true);
    expect(first.phoneRequired).toBe(true);
    expect(first.session.tokens.accessToken).toBeTruthy();
    const [u] = await db.select().from(users).where(eq(users.id, first.session.user.id));
    expect(u.email).toBe(`g-${s}@gmail.example`);
    expect(u.emailVerifiedAt).not.toBeNull();
    expect(u.phone).toBeNull();
    expect(u.passwordHash).toBeTruthy(); // unusable, but never empty
    const links = await db.select().from(userIdentities).where(eq(userIdentities.userId, u.id));
    expect(links).toHaveLength(1);

    const again = await socialSignIn({ provider: 'GOOGLE', idToken: mint(googleClaims(s)) }, device, meta, deps());
    expect(again.status).toBe('SIGNED_IN');
    if (again.status !== 'SIGNED_IN') return;
    expect(again.created).toBe(false);
    expect(again.session.user.id).toBe(u.id);
  });

  it('an existing email is NEVER linked automatically: LINK_REQUIRED, then the account password links it', async () => {
    const email = shared.user.email!;
    const s = sub();
    const token = mint(googleClaims(s, { email }));
    const r = await socialSignIn({ provider: 'GOOGLE', idToken: token }, device, meta, deps());
    expect(r.status).toBe('LINK_REQUIRED');
    if (r.status !== 'LINK_REQUIRED') return;
    expect(await db.select().from(userIdentities).where(eq(userIdentities.userId, shared.user.id))).toHaveLength(0);
    const proof = readLinkToken(r.linkToken);
    expect(proof?.userId).toBe(shared.user.id);

    await expect(socialLink({ linkToken: r.linkToken, password: 'wrong-password' }, device, meta)).rejects.toThrow();
    expect(await db.select().from(userIdentities).where(eq(userIdentities.userId, shared.user.id))).toHaveLength(0);

    const ok = await socialLink({ linkToken: r.linkToken, password: 'Test@12345' }, device, meta);
    expect(ok.status).toBe('SIGNED_IN');
    if (ok.status !== 'SIGNED_IN') return;
    expect(ok.session.user.id).toBe(shared.user.id);
    expect(await db.select().from(userIdentities).where(eq(userIdentities.userId, shared.user.id))).toHaveLength(1);

    // From now on the provider signs that account in directly.
    const direct = await socialSignIn({ provider: 'GOOGLE', idToken: token }, device, meta, deps());
    expect(direct.status).toBe('SIGNED_IN');
  });

  it('a tampered or expired link proof is refused', async () => {
    const t = signLinkToken({ provider: 'GOOGLE', subject: 's', email: 'a@b.c', userId: shared.user.id }, NOW);
    expect(readLinkToken(t, NOW)).not.toBeNull();
    expect(readLinkToken(t, NOW + 11 * 60_000)).toBeNull(); // expired
    expect(readLinkToken(`${t.slice(0, -2)}xx`, NOW)).toBeNull(); // bad mac
    await expect(socialLink({ linkToken: 'sl1.abc.def', password: 'Test@12345' }, device, meta)).rejects.toThrow();
  });

  it('staff accounts never sign in with a provider, even with a matching email', async () => {
    const admin = await makeAdmin();
    const [staff] = await db.select().from(users).where(eq(users.id, admin.userId!));
    await expect(socialSignIn({ provider: 'GOOGLE', idToken: mint(googleClaims(sub(), { email: staff.email })) }, device, meta, deps())).rejects.toThrow();
  });

  it('adding a phone stores it unverified, normalises it, and refuses a number another account owns', async () => {
    const c = await makeCustomer();
    const other = await makeCustomer();
    await expect(setMyPhone(c.user.id, '01012345678')).resolves.toEqual({ phone: '+201012345678' });
    const [u] = await db.select().from(users).where(eq(users.id, c.user.id));
    expect(u.phone).toBe('+201012345678');
    expect(u.phoneVerifiedAt).toBeNull();
    await expect(setMyPhone(other.user.id, '01012345678')).rejects.toThrow();
    await expect(setMyPhone(other.user.id, '123')).rejects.toThrow();
  });

  it('closing the account removes its Google/Apple links (Apple requires this on deletion)', async () => {
    const s = sub();
    const first = await socialSignIn({ provider: 'GOOGLE', idToken: mint(googleClaims(s)) }, device, meta, deps());
    if (first.status !== 'SIGNED_IN') throw new Error('expected a session');
    const userId = first.session.user.id;
    await db.delete(userIdentities).where(eq(userIdentities.userId, userId));
    await db.insert(userIdentities).values({ userId, provider: 'GOOGLE', subject: s });

    const r = await requestAccountClosure(customerActor(userId), 'مش محتاج الحساب');
    await requestClosureExecution(await makeAdmin(), r.requestId!);
    const done = await completeAccountClosure(await makeAdmin(), r.requestId!);
    expect(done.closed).toBe(true);
    expect(await db.select().from(userIdentities).where(eq(userIdentities.userId, userId))).toHaveLength(0);
  });
});
