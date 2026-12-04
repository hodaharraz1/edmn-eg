import { expect, type APIRequestContext, type Browser, type BrowserContext, type Page } from '@playwright/test';
import { randomBytes } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { Client } from 'pg';
import { totpCode } from '../../src/server/auth/totp';
// Mirrors the development-only demo seed (src/server/db/seed/demo.ts).
// When running against a deployed staging URL these come from the environment (never committed).
const DEMO_TOTP_SECRET = process.env.STAGING_TOTP_SECRET ?? 'JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP';
export const DEMO_PASSWORD = process.env.STAGING_DEMO_PASSWORD ?? 'Demo@12345';
const DEMO_ADMIN_PASSWORD = process.env.STAGING_ADMIN_PASSWORD ?? 'Admin@Edmn#2026';

export const DB_URL = process.env.E2E_DATABASE_URL ?? 'postgresql://edmn:edmn@localhost:5432/edmn_e2e';

/**
 * Read-only verification queries. E2E_DB_HTTP=neon uses Neon's HTTPS SQL endpoint (for runners that
 * cannot open port 5432 to a hosted staging database).
 */
export async function q<T = Record<string, unknown>>(text: string, params: unknown[] = []): Promise<T[]> {
  if (process.env.E2E_DB_HTTP === 'neon') {
    const host = new URL(DB_URL).host;
    const res = await fetch(`https://${host}/sql`, {
      method: 'POST',
      headers: { 'Neon-Connection-String': DB_URL, 'Content-Type': 'application/json' },
      body: JSON.stringify({ query: text, params }),
    });
    const body = (await res.json()) as { rows?: T[]; message?: string };
    if (!res.ok || !body.rows) throw new Error(`neon sql failed: ${body.message ?? res.status}`);
    return body.rows;
  }
  const c = new Client({ connectionString: DB_URL });
  await c.connect();
  try {
    return (await c.query(text, params)).rows as T[];
  } finally {
    await c.end();
  }
}

/** A real 480×480 PNG (uploads below the minimum dimensions are rejected by the server). */
export async function png(): Promise<Buffer> {
  const sharp = (await import('sharp')).default;
  return sharp({ create: { width: 480, height: 480, channels: 3, background: { r: 30, g: 90, b: 160 } } }).png().toBuffer();
}
export const PDF = Buffer.from('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF', 'ascii');

/**
 * Sessions are reused per account within a run: the suite would otherwise exceed the production
 * login rate limit (30 logins / 15 min per IP), which we deliberately do not relax for tests.
 */
const sessions = new Map<string, Awaited<ReturnType<import('@playwright/test').BrowserContext['storageState']>>>();

/**
 * PKG-QA-FIXES-03 / -06: per-account storageState reuse.
 *
 * The suite signs in through the real UI and the production login limits are deliberately not relaxed for tests
 * (10 attempts per account per 15 minutes, plus the per-IP limit), while a single account is shared by many spec
 * files — so a full run used to spend several logins on the same person and trip the limit. Each account's
 * storageState is therefore cached on disk and reused by every later spec file in the same run: the account signs
 * in once. globalSetup points E2E_AUTH_DIR at a fresh per-run directory, so nothing survives into the next run;
 * set E2E_AUTH_DIR yourself to keep the cache across runs (local only).
 *
 * Refused outright unless the target is a local test server: a saved session must never be able to
 * short-circuit a staging or production login.
 */
function authStatePath(email: string): string | null {
  const dir = process.env.E2E_AUTH_DIR;
  if (!dir) return null;
  const base = process.env.E2E_BASE_URL ?? `http://localhost:${process.env.E2E_PORT ?? 3100}`;
  const host = new URL(base).hostname;
  const environment = (process.env.EDMN_ENVIRONMENT ?? process.env.NODE_ENV ?? '').toLowerCase();
  const local = host === 'localhost' || host === '127.0.0.1' || host === '[::1]';
  if (!local || environment === 'staging' || environment === 'production') {
    throw new Error(
      `E2E_AUTH_DIR is refused here: saved browser sessions may only be reused against a local test server ` +
        `(base ${base}, environment ${environment || 'unset'}). Staging and production always log in through the UI.`,
    );
  }
  return join(dir, `${email.replace(/[^a-zA-Z0-9.@_-]/g, '_')}.json`);
}

type SavedAuth = { state: unknown; at: number };

function readAuthState(email: string): SavedAuth | null {
  const path = authStatePath(email);
  if (!path || !existsSync(path)) return null;
  try {
    const parsed = JSON.parse(readFileSync(path, 'utf8'));
    // { at, state } is what this helper writes; a bare storageState is a file from an older helper and is undated.
    if (parsed && typeof parsed === 'object' && 'state' in parsed) return { state: parsed.state, at: Number(parsed.at) || 0 };
    return { state: parsed, at: 0 };
  } catch {
    return null;
  }
}

/** A cached session the server no longer accepts (logged out, or revoked by a newer sign-in) is dropped. */
function dropAuthState(email: string) {
  const path = authStatePath(email);
  if (path && existsSync(path)) rmSync(path, { force: true });
}

function writeAuthState(email: string, state: unknown) {
  const path = authStatePath(email);
  if (!path) return;
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, JSON.stringify({ at: Date.now(), state }));
}

/**
 * PKG-QA-FIXES-09: an access token from the official mobile login. /api/v1 accepts Bearer tokens only
 * (src/server/api/authenticate.ts) and never reads the web session cookie, so an API-level test authenticates the
 * way the apps do. The mobile sign-in creates its own MOBILE-scope session and revokes nothing — login() inserts a
 * new session row and no code path revokes an existing one — so the web session the same account holds, and every
 * page this suite opens with it, stays signed in.
 */
export async function mobileAccessToken(request: APIRequestContext, identifier: string, password = DEMO_PASSWORD): Promise<string> {
  const installationId = randomBytes(18).toString('base64url');
  const res = await request.post('/api/v1/auth/login', {
    headers: { 'x-edmn-installation': installationId },
    data: { identifier, password, device: { installationId, platform: 'ANDROID', deviceName: 'E2E Pixel', appVersion: '1.0.0' } },
  });
  expect(res.status(), await res.text()).toBe(200);
  return (await res.json()).tokens.accessToken as string;
}

/**
 * PKG-QA-FIXES-07: a run-wide unique account, used by the specs that deliberately end a session (logout, a second
 * sign-in that revokes the first, a password change). Those specs must never touch an account other specs share,
 * because ending a session ends it for everyone holding the same cached one.
 */
let dedicatedSeq = 0;
export function dedicatedAccount(tag: string) {
  dedicatedSeq += 1;
  const tail = `${Date.now()}`.slice(-6) + String(dedicatedSeq).padStart(2, '0');
  return { name: `حساب اختبار ${tag}`, email: `${tag}-${Date.now().toString(36)}-${dedicatedSeq}@e2e.local`, phone: `011${tail}`, password: 'E2e@Dedicated2026' };
}

/** Register a brand-new customer through the real form and return the signed-in page. Never cached. */
export async function registerCustomer(
  browser: Browser,
  account: { name: string; email: string; phone: string; password: string },
  opts: { viewport?: { width: number; height: number } } = {},
): Promise<Page> {
  const ctx = await browser.newContext({ locale: 'ar-EG', viewport: opts.viewport });
  const page = await ctx.newPage();
  await page.goto('/register');
  await page.locator('input[name=fullName]').fill(account.name);
  await page.locator('input[name=email]').fill(account.email);
  await page.locator('input[name=phone]').fill(account.phone);
  await page.locator('input[name=password]').fill(account.password);
  await page.locator('input[name=terms]').check();
  await page.getByRole('button', { name: 'إنشاء حساب' }).click();
  await page.waitForURL((u) => !u.pathname.startsWith('/register'));
  return page;
}

/**
 * Is a cached session still accepted? Two checks, because Next can answer 200 and then move the browser to the
 * sign-in page on the client: a status check on the request context (no navigation, no ERR_ABORTED) and a short
 * wait for a marker that only renders for a signed-in user. Anything other than "clearly signed in" counts as
 * stale, and the caller signs in again.
 */
async function customerSessionAlive(ctx: BrowserContext, page: Page): Promise<boolean> {
  const res = await ctx.request.get('/account', { maxRedirects: 0 }).catch(() => null);
  if (!res || res.status() !== 200) return false;
  await page.goto('/account', { waitUntil: 'domcontentloaded' }).catch(() => undefined);
  return page
    .getByRole('button', { name: 'تسجيل الخروج' })
    .first()
    .waitFor({ state: 'visible', timeout: 15_000 })
    .then(() => true)
    .catch(() => false);
}

async function adminSessionAlive(ctx: BrowserContext, page: Page): Promise<boolean> {
  const res = await ctx.request.get('/admin', { maxRedirects: 0 }).catch(() => null);
  if (!res || res.status() !== 200) return false;
  await page.goto('/admin', { waitUntil: 'domcontentloaded' }).catch(() => undefined);
  const bounced = await page
    .waitForURL((u) => u.pathname.startsWith('/admin/login'), { timeout: 4_000 })
    .then(() => true)
    .catch(() => false);
  return !bounced;
}

export async function customerLogin(
  browser: Browser,
  email: string,
  password = DEMO_PASSWORD,
  opts: { viewport?: { width: number; height: number }; fresh?: boolean } = {},
): Promise<Page> {
  const saved = opts.fresh ? null : sessions.get(email) ?? readAuthState(email)?.state;
  if (saved) {
    const ctx = await browser.newContext({ locale: 'ar-EG', viewport: opts.viewport, storageState: saved as never });
    const page = await ctx.newPage();
    if (await customerSessionAlive(ctx, page)) {
      sessions.set(email, await ctx.storageState());
      return page;
    }
    await ctx.close();
    sessions.delete(email);
    dropAuthState(email);
  }
  const ctx = await browser.newContext({ locale: 'ar-EG', viewport: opts.viewport });
  const page = await ctx.newPage();
  await page.goto('/login');
  await page.locator('input[name=identifier]').fill(email);
  await page.locator('input[name=password]').fill(password);
  await page.locator('form button[type=submit]').first().click();
  await page.waitForURL((u) => !u.pathname.startsWith('/login'));
  const state = await ctx.storageState();
  if (!opts.fresh) {
    sessions.set(email, state);
    writeAuthState(email, state);
  }
  return page;
}

let lastStep = 0;
/**
 * PKG-QA-FIXES-08: a staff session is only reusable while its step-up is still valid. Money actions call
 * requireStepUp(), which refuses anything whose stepUpAt is more than 10 minutes old (src/server/core/actor.ts).
 * Reusing a cached staff session past that point let a two-person payment confirmation be silently refused and
 * left the deal in PAYMENT_UNDER_REVIEW — a failure that only appeared late in a full run, never when the spec ran
 * alone. So the on-disk cache is honoured for 8 minutes, exactly like the in-memory one, and after that the
 * account signs in again (a fresh login also sets a fresh stepUpAt).
 */
const STAFF_REUSE_MS = 8 * 60_000;
/**
 * Staff sessions are reused like customer sessions (same production login rate limit), but only while the
 * 2FA performed at login is still fresh for step-up actions (window 10 min → reuse for at most 8 min).
 */
const adminSessions = new Map<string, { state: Awaited<ReturnType<import('@playwright/test').BrowserContext['storageState']>>; at: number }>();
/** Staff login + TOTP. Codes are single-use, so wait for a fresh 30s step if the last one was consumed. */
export async function adminLogin(browser: Browser, email = 'admin@edmn.local'): Promise<Page> {
  const stored = readAuthState(`admin-${email}`);
  if (stored && Date.now() - stored.at < STAFF_REUSE_MS) {
    const c = await browser.newContext({ locale: 'ar-EG', storageState: stored.state as never });
    const p = await c.newPage();
    if (await adminSessionAlive(c, p)) {
      adminSessions.set(email, { state: stored.state as never, at: stored.at });
      return p;
    }
    await c.close();
    dropAuthState(`admin-${email}`);
  }
  const saved = adminSessions.get(email);
  if (saved && Date.now() - saved.at < STAFF_REUSE_MS) {
    const c = await browser.newContext({ locale: 'ar-EG', storageState: saved.state });
    const p = await c.newPage();
    if (await adminSessionAlive(c, p)) return p;
    await c.close();
  }
  adminSessions.delete(email);
  const ctx = await browser.newContext({ locale: 'ar-EG' });
  const page = await ctx.newPage();
  await page.goto('/admin/login');
  await page.locator('input[name=email]').fill(email);
  await page.locator('input[name=password]').fill(DEMO_ADMIN_PASSWORD);
  await page.locator('form button[type=submit]').click();
  await page.waitForURL(/\/admin\/2fa/);
  while (Math.floor(Date.now() / 30_000) <= lastStep) await page.waitForTimeout(1000);
  lastStep = Math.floor(Date.now() / 30_000);
  await page.locator('input[name=code]').fill(totpCode(DEMO_TOTP_SECRET));
  await page.locator('form button[type=submit]').click();
  await page.waitForURL((u) => u.pathname === '/admin' || u.pathname === '/admin/');
  const state = await ctx.storageState();
  adminSessions.set(email, { state, at: Date.now() });
  writeAuthState(`admin-${email}`, state);
  return page;
}

export function acceptDialogs(page: Page) {
  page.on('dialog', (d) => void d.accept());
}

/**
 * Two-person payment confirmation through the real staff UI (PKG-PAY-01): the payments reviewer presses
 * «بدء المراجعة» (maker), then a DIFFERENT staff member confirms (checker). Returns the confirmer's page.
 */
export async function reviewThenConfirmPayment(browser: Browser, paymentId: string, opts: { reviewer?: string; confirmer?: string } = {}) {
  const reviewer = await adminLogin(browser, opts.reviewer ?? 'payments@edmn.local');
  acceptDialogs(reviewer);
  await reviewer.goto(`/admin/payments/${paymentId}`);
  await reviewer.waitForLoadState('networkidle'); // hydrated before interacting (slow serverless cold starts)
  const started = reviewer.waitForResponse((r) => new URL(r.url()).pathname === `/admin/payments/${paymentId}` && r.request().method() === 'POST', { timeout: 60000 });
  await reviewer.getByRole('button', { name: 'بدء المراجعة' }).click();
  await started;
  await reviewer.context().close();
  const confirmer = await adminLogin(browser, opts.confirmer ?? 'admin@edmn.local');
  acceptDialogs(confirmer);
  await confirmer.goto(`/admin/payments/${paymentId}`);
  await confirmer.waitForLoadState('networkidle');
  const confirmed = confirmer.waitForResponse((r) => new URL(r.url()).pathname === `/admin/payments/${paymentId}` && r.request().method() === 'POST', { timeout: 60000 });
  await confirmer.getByRole('button', { name: /تأكيد دفع/ }).click();
  await confirmed;
  return confirmer;
}

/** Submit the form that contains the given button text and wait for the success toast/alert. */
export async function submitAndExpect(page: Page, button: string | RegExp, expectText: string | RegExp = /تم/) {
  await page.getByRole('button', { name: button }).first().click();
  await expect(page.getByText(expectText).first()).toBeVisible();
}

/**
 * Batch 1.5: the user's GLOBAL identity through the real UI — the user submits the National ID (front + back),
 * an independent identity reviewer (catalog@, SELLER_REVIEWER) approves it. Never a direct database write.
 */
export async function verifyIdentityViaUi(browser: Browser, page: Page, email: string, nationalId: string, legalName = 'مستخدم اختبار ثلاثي الاسم') {
  await page.goto('/account/identity');
  await page.locator('input[name=legalName]').fill(legalName);
  await page.locator('input[name=nationalId]').fill(nationalId);
  await page.locator('input[name=front]').setInputFiles({ name: 'id-front.png', mimeType: 'image/png', buffer: await png() });
  await page.locator('input[name=back]').setInputFiles({ name: 'id-back.png', mimeType: 'image/png', buffer: await png() });
  await page.getByRole('button', { name: 'إرسال للمراجعة' }).click();
  await expect(page.getByTestId('identity-status')).toContainText('قيد المراجعة');
  const caseOf = async () => (await q<{ id: string; status: string }>(`select v.id, v.status from user_identity_verifications v join users u on u.id = v.user_id where u.email = $1`, [email]))[0];
  const reviewer = await adminLogin(browser, 'catalog@edmn.local');
  await reviewer.goto(`/admin/identity/${(await caseOf()).id}`);
  await reviewer.locator('select[name=decision]').selectOption('APPROVE');
  await reviewer.getByRole('button', { name: 'تسجيل القرار' }).click();
  await expect.poll(async () => (await caseOf()).status).toBe('APPROVED');
  await reviewer.context().close();
}
