import { createHash, createHmac, createPublicKey, randomBytes, timingSafeEqual, verify } from 'node:crypto';
import { and, eq } from 'drizzle-orm';
import { z } from 'zod';
import { audit } from '@/server/audit/audit';
import { DomainError, validation } from '@/server/core/errors';
import { keyFor } from '@/server/core/keys';
import { db } from '@/server/db/client';
import { userIdentities, users, type SocialProvider } from '@/server/db/schema';
import { hashPassword } from './password';
import { mobileLogin, mobileSessionForUser, deviceSchema, type DeviceInput, type MobileSessionResult } from './mobile';
import { normalizeEgyptMobile } from '@/server/core/text';
import { createSession, type RequestMeta } from './service';

/**
 * PKG-ENGAGE-01 — «الدخول بـ Google / Apple». The server verifies the provider's ID token itself (signature against the
 * provider's published keys, issuer, audience = OUR client ids, expiry, optional nonce). Nothing the app says about the
 * user is trusted without the signed token.
 *
 * Rules:
 *  - Provider keys come from env (client ids). A provider with no client id configured is OFF: its button is hidden and
 *    its token is refused (fail closed).
 *  - A known (provider, subject) signs in its linked account.
 *  - A new subject whose email already belongs to an account is NEVER linked automatically: the caller gets
 *    LINK_REQUIRED plus a short-lived proof and must confirm with that account's PASSWORD (same throttled login path).
 *  - A new subject with no matching account creates a customer account (random unusable password; phone is asked for
 *    right after the first sign-in).
 *  - Staff accounts never sign in this way.
 */
export const GOOGLE_ISS = ['https://accounts.google.com', 'accounts.google.com'];
export const APPLE_ISS = 'https://appleid.apple.com';
export const GOOGLE_JWKS_URL = 'https://www.googleapis.com/oauth2/v3/certs';
export const APPLE_JWKS_URL = 'https://appleid.apple.com/auth/keys';

type Env = Record<string, string | undefined>;
const list = (v?: string) => (v ?? '').split(',').map((s) => s.trim()).filter(Boolean);

export function socialConfig(env: Env = process.env) {
  return {
    GOOGLE: list([env.GOOGLE_OAUTH_WEB_CLIENT_ID, env.GOOGLE_OAUTH_ANDROID_CLIENT_ID, env.GOOGLE_OAUTH_IOS_CLIENT_ID].filter(Boolean).join(',')),
    APPLE: list(env.APPLE_SIGNIN_CLIENT_IDS),
  } satisfies Record<SocialProvider, string[]>;
}

/** Which buttons the apps/web may show. Never reveals the ids themselves. */
export function socialProviders(env: Env = process.env) {
  const c = socialConfig(env);
  return { google: c.GOOGLE.length > 0, apple: c.APPLE.length > 0 };
}

export interface Jwk { kid: string; kty: string; n?: string; e?: string; alg?: string; use?: string }
export interface SocialDeps {
  fetchJwks: (provider: SocialProvider) => Promise<Jwk[]>;
  now: () => number;
  env: Env;
}

const jwksCache = new Map<SocialProvider, { at: number; keys: Jwk[] }>();
async function defaultFetchJwks(provider: SocialProvider): Promise<Jwk[]> {
  const hit = jwksCache.get(provider);
  if (hit && Date.now() - hit.at < 3600_000) return hit.keys;
  const res = await fetch(provider === 'GOOGLE' ? GOOGLE_JWKS_URL : APPLE_JWKS_URL, { signal: AbortSignal.timeout(5000) });
  if (!res.ok) throw new Error(`jwks ${res.status}`);
  const body = (await res.json()) as { keys?: Jwk[] };
  const keys = Array.isArray(body.keys) ? body.keys : [];
  jwksCache.set(provider, { at: Date.now(), keys });
  return keys;
}
const defaultDeps = (): SocialDeps => ({ fetchJwks: defaultFetchJwks, now: () => Date.now(), env: process.env });

export interface VerifiedIdentity { provider: SocialProvider; subject: string; email: string | null; emailVerified: boolean; name: string | null }
const refused = () => new DomainError('UNAUTHENTICATED', 'تعذّر الدخول بالحساب ده. جرّب تاني أو ادخل بالإيميل');

const b64json = (s: string) => JSON.parse(Buffer.from(s, 'base64url').toString('utf8')) as Record<string, unknown>;

/** Verifies an RS256 ID token. Throws the same generic error for every failure (no oracle). */
export async function verifyIdToken(provider: SocialProvider, idToken: string, opts: { nonce?: string }, deps: SocialDeps = defaultDeps()): Promise<VerifiedIdentity> {
  const audiences = socialConfig(deps.env)[provider];
  if (!audiences.length) throw refused(); // provider OFF
  if (typeof idToken !== 'string' || idToken.length > 8192) throw refused();
  const parts = idToken.split('.');
  if (parts.length !== 3) throw refused();
  let header: Record<string, unknown>;
  let claims: Record<string, unknown>;
  try {
    header = b64json(parts[0]);
    claims = b64json(parts[1]);
  } catch {
    throw refused();
  }
  if (header.alg !== 'RS256' || typeof header.kid !== 'string') throw refused();
  let keys: Jwk[];
  try {
    keys = await deps.fetchJwks(provider);
  } catch {
    throw refused();
  }
  const jwk = keys.find((k) => k.kid === header.kid && k.kty === 'RSA');
  if (!jwk) throw refused();
  let ok = false;
  try {
    ok = verify('RSA-SHA256', Buffer.from(`${parts[0]}.${parts[1]}`), createPublicKey({ key: jwk as never, format: 'jwk' }), Buffer.from(parts[2], 'base64url'));
  } catch {
    ok = false;
  }
  if (!ok) throw refused();

  const nowSec = Math.floor(deps.now() / 1000);
  const issOk = provider === 'GOOGLE' ? GOOGLE_ISS.includes(String(claims.iss)) : claims.iss === APPLE_ISS;
  const aud = claims.aud;
  const audOk = typeof aud === 'string' ? audiences.includes(aud) : Array.isArray(aud) && aud.some((a) => typeof a === 'string' && audiences.includes(a));
  if (!issOk || !audOk) throw refused();
  if (typeof claims.exp !== 'number' || claims.exp <= nowSec) throw refused();
  if (typeof claims.iat === 'number' && claims.iat > nowSec + 300) throw refused();
  if (typeof claims.sub !== 'string' || !claims.sub || claims.sub.length > 255) throw refused();
  if (opts.nonce) {
    const hashed = createHash('sha256').update(opts.nonce).digest('hex');
    if (claims.nonce !== opts.nonce && claims.nonce !== hashed) throw refused();
  }
  const email = typeof claims.email === 'string' ? claims.email.trim().toLowerCase().slice(0, 254) : null;
  const emailVerified = claims.email_verified === true || claims.email_verified === 'true';
  return { provider, subject: claims.sub, email: email || null, emailVerified, name: typeof claims.name === 'string' ? claims.name.trim().slice(0, 120) || null : null };
}

/* ── link proof ─────────────────────────────────────────────────────────────────────────────────────────────── */
const LINK_TTL_MS = 10 * 60_000;
const linkMac = (body: string) => createHmac('sha256', keyFor('social-link-token')).update(`sl1.${body}`).digest('base64url');
export function signLinkToken(p: { provider: SocialProvider; subject: string; email: string | null; userId: string }, now = Date.now()): string {
  const body = Buffer.from(JSON.stringify({ ...p, exp: now + LINK_TTL_MS })).toString('base64url');
  return `sl1.${body}.${linkMac(body)}`;
}
export function readLinkToken(token: string, now = Date.now()): { provider: SocialProvider; subject: string; email: string | null; userId: string } | null {
  const parts = typeof token === 'string' && token.length < 2048 ? token.split('.') : [];
  if (parts.length !== 3 || parts[0] !== 'sl1') return null;
  const a = Buffer.from(linkMac(parts[1]));
  const b = Buffer.from(parts[2]);
  if (a.length !== b.length || !timingSafeEqual(a, b)) return null;
  try {
    const p = b64json(parts[1]) as { provider: SocialProvider; subject: string; email: string | null; userId: string; exp: number };
    if (typeof p.exp !== 'number' || p.exp <= now || (p.provider !== 'GOOGLE' && p.provider !== 'APPLE') || typeof p.subject !== 'string' || typeof p.userId !== 'string') return null;
    return p;
  } catch {
    return null;
  }
}

/* ── flows ──────────────────────────────────────────────────────────────────────────────────────────────────── */
export const socialSignInInput = z.object({ provider: z.enum(['GOOGLE', 'APPLE']), idToken: z.string().min(20).max(8192), nonce: z.string().max(200).optional(), fullName: z.string().trim().max(120).optional() });

export type SocialSignInResult =
  | { status: 'SIGNED_IN'; session: MobileSessionResult; phoneRequired: boolean; created: boolean }
  | { status: 'LINK_REQUIRED'; linkToken: string; email: string };

export async function socialSignIn(input: z.input<typeof socialSignInInput>, device: DeviceInput, meta: RequestMeta, deps: SocialDeps = defaultDeps()): Promise<SocialSignInResult> {
  const i = socialSignInInput.parse(input);
  const d = deviceSchema.parse(device);
  const id = await verifyIdToken(i.provider, i.idToken, { nonce: i.nonce }, deps);

  const [link] = await db.select().from(userIdentities).where(and(eq(userIdentities.provider, id.provider), eq(userIdentities.subject, id.subject)));
  if (link) {
    const [u] = await db.select().from(users).where(eq(users.id, link.userId));
    if (!u || u.status !== 'ACTIVE' || u.closedAt || u.isStaff) throw refused();
    await db.update(users).set({ lastLoginAt: new Date() }).where(eq(users.id, u.id));
    const session = await mobileSessionForUser(u.id, d, meta);
    return { status: 'SIGNED_IN', session, phoneRequired: !u.phone, created: false };
  }

  // A new subject. If its email already belongs to an account, prove ownership first. Never link by email alone.
  if (id.email) {
    const [existing] = await db.select().from(users).where(eq(users.email, id.email));
    if (existing) {
      if (existing.status !== 'ACTIVE' || existing.closedAt || existing.isStaff) throw refused();
      return { status: 'LINK_REQUIRED', linkToken: signLinkToken({ provider: id.provider, subject: id.subject, email: id.email, userId: existing.id }), email: id.email };
    }
  }

  const fullName = (i.fullName || id.name || (id.email ? id.email.split('@')[0] : '') || 'عميل أضمن').slice(0, 120);
  const unusable = await hashPassword(randomBytes(48).toString('base64url'));
  const userId = await db.transaction(async (tx) => {
    const [u] = await tx
      .insert(users)
      .values({ fullName, email: id.email && id.emailVerified ? id.email : null, emailVerifiedAt: id.email && id.emailVerified ? new Date() : null, passwordHash: unusable, lastLoginAt: new Date() })
      .returning({ id: users.id });
    await tx.insert(userIdentities).values({ userId: u.id, provider: id.provider, subject: id.subject, email: id.email });
    await audit(tx, { type: 'CUSTOMER', userId: u.id, permissions: new Set(), ip: meta.ip ?? null, userAgent: meta.userAgent ?? null, channel: 'MOBILE', deviceId: null }, { action: 'auth.social_register', entityType: 'user', entityId: u.id, newValues: { provider: id.provider } });
    return u.id;
  });
  const session = await mobileSessionForUser(userId, d, meta);
  return { status: 'SIGNED_IN', session, phoneRequired: true, created: true };
}

export const socialLinkInput = z.object({ linkToken: z.string().min(20).max(2048), password: z.string().min(1).max(200), captchaToken: z.string().max(4096).optional() });

/** Confirms ownership of the existing account with its PASSWORD (the normal throttled login), then links and signs in. */
export async function socialLink(input: z.input<typeof socialLinkInput>, device: DeviceInput, meta: RequestMeta, now = Date.now()): Promise<SocialSignInResult> {
  const i = socialLinkInput.parse(input);
  const proof = readLinkToken(i.linkToken, now);
  if (!proof || !proof.email) throw refused();
  const [target] = await db.select().from(users).where(eq(users.id, proof.userId));
  if (!target || target.email !== proof.email || target.isStaff || target.status !== 'ACTIVE' || target.closedAt) throw refused();
  // The same login path as the password form: lockout, enumeration safety and rate limits all apply.
  const session = await mobileLogin({ identifier: proof.email, password: i.password, app: 'CUSTOMER', device, captchaToken: i.captchaToken }, meta);
  if (session.user.id !== proof.userId) throw refused();
  await db.transaction(async (tx) => {
    const inserted = await tx
      .insert(userIdentities)
      .values({ userId: proof.userId, provider: proof.provider, subject: proof.subject, email: proof.email })
      .onConflictDoNothing()
      .returning({ id: userIdentities.id });
    if (inserted.length) await audit(tx, { type: 'CUSTOMER', userId: proof.userId, permissions: new Set(), ip: meta.ip ?? null, userAgent: meta.userAgent ?? null, channel: 'MOBILE', deviceId: session.deviceId }, { action: 'auth.social_linked', entityType: 'user', entityId: proof.userId, newValues: { provider: proof.provider } });
  });
  return { status: 'SIGNED_IN', session, phoneRequired: !target.phone, created: false };
}

/** Phone after the first social sign-in (delivery + OTP need it). Stored unverified; verification uses the normal OTP flow. */
export async function setMyPhone(userId: string, rawPhone: string): Promise<{ phone: string }> {
  const phone = normalizeEgyptMobile(rawPhone);
  if (!phone) throw validation('رقم الموبايل المصري غير صحيح', { phone: ['رقم الموبايل المصري غير صحيح'] });
  const [taken] = await db.select({ id: users.id }).from(users).where(eq(users.phone, phone));
  if (taken && taken.id !== userId) throw validation('رقم الموبايل ده متسجل على حساب تاني');
  await db.update(users).set({ phone, phoneVerifiedAt: null }).where(eq(users.id, userId));
  return { phone };
}

/* ── web ───────────────────────────────────────────────────────────────────────────────────────────────────── */
/**
 * Web sign-in. Only an identity that is ALREADY linked signs in this way; a browser cannot prove ownership of an
 * existing account's password here without the login form, so a matching email is refused with a message that says
 * to sign in with the email first and link from the account page. The mobile app uses `socialSignIn` above.
 */
export async function socialWebSignIn(provider: SocialProvider, idToken: string, meta: RequestMeta, deps: SocialDeps = defaultDeps()): Promise<{ token: string; userId: string }> {
  const id = await verifyIdToken(provider, idToken, {}, deps);
  const [link] = await db.select().from(userIdentities).where(and(eq(userIdentities.provider, id.provider), eq(userIdentities.subject, id.subject)));
  if (!link) {
    const [existing] = id.email ? await db.select().from(users).where(eq(users.email, id.email)) : [];
    if (existing) throw new DomainError('UNAUTHENTICATED', 'الإيميل ده متسجل عندنا. سجّل دخولك بالإيميل وكلمة المرور الأول، وبعدها اربط حساب جوجل من صفحة حسابك.');
    throw new DomainError('UNAUTHENTICATED', 'مفيش حساب مربوط بالحساب ده. سجّل الأول أو اعمل حساب جديد، وبعدها اربط جوجل.');
  }
  const [u] = await db.select().from(users).where(eq(users.id, link.userId));
  if (!u || u.status !== 'ACTIVE' || u.closedAt || u.isStaff) throw refused();
  const token = await createSession(db, u.id, 'WEB', { ...meta, channel: 'WEB' });
  await db.update(users).set({ lastLoginAt: new Date() }).where(eq(users.id, u.id));
  return { token, userId: u.id };
}
