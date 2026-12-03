import { expect, test, type APIRequestContext, type Page } from '@playwright/test';
import { Client } from 'pg';
import type { VehicleSpec } from '../../src/domain/classifieds';
import { DB_URL, adminLogin, customerLogin, mobileAccessToken, png } from './helpers';

/**
 * PKG-QA-FIXES-03: classifieds (المبوبات) — the public surfaces plus the logged-in «إعلاناتي» page.
 *
 * The write flows (publish → first-ad review → phone request → approve → 5-live cap) are covered at the
 * API/service level by tests/integration/classifieds.test.ts, which runs against the real handlers and
 * database. This spec deliberately covers what only a browser can prove: the pages render, the gutter and
 * RTL layout hold at 390 px, the price filter speaks pounds (ج.م) rather than piasters, and the mandatory
 * safety warning is on every listing.
 */

test.describe.configure({ mode: 'serial' });

const WARNING =
  'متدفعش أي عربون أو فلوس قبل ما تعاين بنفسك وتتأكد من الأوراق. أضمن مش طرف في البيع ده.';
const EGYPTIAN_MOBILE = /01[0125]\d{8}/;

async function noOverflow(page: Page) {
  expect(
    await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth),
  ).toBeLessThanOrEqual(1);
}

/**
 * The classifieds pages must sit inside the shared page container, not flush against the screen edge.
 *
 * `main` is the full-width layout landmark (x = 0 by design), so it cannot show a gutter: measure the page
 * container inside it, and fall back to the level-1 heading on a page that has no container wrapper.
 */
async function hasGutter(page: Page) {
  const container = page.locator('main .container-page').first();
  const wrapped = (await container.count()) > 0;
  const target = wrapped ? container : page.locator('main').getByRole('heading', { level: 1 }).first();
  const box = await target.boundingBox();
  expect(box, 'gutter target is rendered').not.toBeNull();
  // `.container-page` is 100% wide and keeps its gutter as padding *inside* the box, so box.x is 0 at every
  // width. Measure where the content actually starts: box.x plus the inline-start padding, which is the edge
  // the eye sees. Without a container wrapper the heading itself is the content, so its own box is the start.
  const paddingStart = wrapped ? await target.evaluate((el) => parseFloat(getComputedStyle(el).paddingInlineStart) || 0) : 0;
  expect(box!.x + paddingStart, 'content starts away from the screen edge').toBeGreaterThanOrEqual(8);
  expect(box!.width).toBeLessThanOrEqual(1440);
}

test('hub: two sections, both viewports, container gutter, no horizontal overflow', async ({ page }) => {
  for (const width of [1440, 390]) {
    await page.setViewportSize({ width, height: 900 });
    await page.goto('/classifieds');
    await expect(page.getByRole('heading', { level: 1 })).toContainText('المبوبات');
    await expect(page.getByRole('region', { name: 'سيارات ومركبات' })).toBeVisible();
    await expect(page.getByRole('region', { name: 'عقارات' })).toBeVisible();
    await expect(page.getByRole('link', { name: 'انشر إعلان' }).first()).toBeVisible();
    await hasGutter(page);
    await noOverflow(page);
  }
});

test('section browse: the filter form is labelled and the price filter speaks pounds, not piasters', async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 900 });
  await page.goto('/classifieds/vehicles');
  await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
  const form = page.getByRole('form', { name: 'فلترة الإعلانات' });
  await expect(form).toBeVisible();

  const min = page.locator('input[name=priceMin]');
  const max = page.locator('input[name=priceMax]');
  await expect(min).toHaveAttribute('placeholder', /ج\.م/);
  await expect(max).toHaveAttribute('placeholder', /ج\.م/);

  // A buyer types pounds. After filtering, the field must still read back the same number: if the page
  // treated the value as piasters the round trip would come back a hundred times larger.
  await min.fill('25000');
  await max.fill('90000');
  await form.getByRole('button', { name: 'فلتر' }).click();
  await page.waitForURL(/priceMin=25000/);
  await expect(page.locator('input[name=priceMin]')).toHaveValue('25000');
  await expect(page.locator('input[name=priceMax]')).toHaveValue('90000');
  await noOverflow(page);
});

test('listing page: the mandatory safety warning is shown and no phone number leaks before approval', async ({ page }) => {
  await page.goto('/classifieds/vehicles');
  const cards = page.locator('main ul.grid li a[href^="/classifieds/listing/"]');
  if ((await cards.count()) === 0) {
    // No live vehicles right now: the page must say so honestly rather than render an empty grid.
    await expect(page.getByText('مفيش إعلانات مطابقة')).toBeVisible();
    return;
  }
  await cards.first().click();
  await page.waitForURL(/\/classifieds\/listing\//);
  await expect(page.getByRole('heading', { level: 1 })).toBeVisible();
  await expect(page.getByText(WARNING)).toBeVisible();
  const text = await page.locator('main').innerText();
  expect(text).not.toMatch(EGYPTIAN_MOBILE);
  await noOverflow(page);
});

test('«إعلاناتي» is behind login and shows the live-ads allowance once signed in', async ({ browser }) => {
  const anonymous = await (await browser.newContext({ locale: 'ar-EG' })).newPage();
  await anonymous.goto('/classifieds/mine');
  // The sign-in page can be reached by a server redirect or by a client one, so wait for it rather than reading
  // the URL the instant goto resolves.
  await expect(anonymous).toHaveURL(/\/login(\?|$)/);

  const page = await customerLogin(browser, 'ahmed@demo.edmn.local');
  await page.goto('/classifieds/mine');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('إعلاناتي');
  await expect(page.locator('main')).toContainText('إعلانات نشطة');
  await noOverflow(page);
});

/**
 * The write flows go through the real HTTP API with the same session cookies the browser holds, then check
 * that the UI reflects them. Driving the wizard field-by-field would be brittle; the rules that matter
 * (verified phone, 3+ photos, first-ad review, phone reveal, the 5-live cap) live on the server and are
 * exactly what these calls exercise.
 */
const idem = () => ({ 'Idempotency-Key': `e2e-${Date.now()}-${Math.random().toString(36).slice(2, 10)}` });

async function firstGovernorateId(): Promise<number> {
  const client = new Client({ connectionString: DB_URL });
  await client.connect();
  try {
    const { rows } = await client.query('SELECT id FROM governorates ORDER BY id LIMIT 1');
    expect(rows.length).toBeGreaterThan(0);
    return Number(rows[0].id);
  } finally {
    await client.end();
  }
}

const bearer = (token: string) => ({ authorization: `Bearer ${token}` });

/**
 * PKG-QA-FIXES-10: the vehicle specs a draft sends, typed by the schema's own inferred type.
 * `vehicleSpecSchema` (src/domain/classifieds.ts) is `.strict()` and takes `mileageKm` (not `mileage`) with the
 * upper-case enum values, so `satisfies VehicleSpec` makes any rename over there — field, brand key or enum value —
 * a `tsc` failure here instead of a 422 at run time.
 */
const VEHICLE_SPECS = {
  brand: 'toyota',
  model: 'Corolla',
  year: 2019,
  mileageKm: 90_000,
  transmission: 'AUTOMATIC',
  fuel: 'PETROL',
  condition: 'USED',
} satisfies VehicleSpec;

async function createDraft(request: APIRequestContext, token: string, governorateId: number, title: string, pricePiasters: number): Promise<string> {
  const photo = await png();
  // Three photos in one field. Playwright's `multipart` object form takes one value per key — an array is not part
  // of that option (its type is FormData or a single value), and passing one anyway makes the request serializer
  // treat the value as a stream ("stream4.on is not a function"). The documented way to repeat a field is a
  // FormData body with one append per file, which is what this is.
  const form = new FormData();
  form.append('section', 'vehicles');
  form.append('category', 'cars-for-sale');
  form.append('title', title);
  form.append('description', 'عربية حالة جيدة، صيانة دورية، والمعاينة في المعادي.');
  form.append('pricePiasters', String(pricePiasters));
  form.append('governorateId', String(governorateId));
  form.append('area', 'المعادي');
  form.append('specs', JSON.stringify(VEHICLE_SPECS));
  const bytes = Uint8Array.from(photo);
  for (const i of [0, 1, 2]) form.append('photos', new File([bytes], `p${i}.png`, { type: 'image/png' }));
  const res = await request.post('/api/v1/classifieds/listings', { headers: { ...idem(), ...bearer(token) }, multipart: form });
  expect(res.status(), await res.text()).toBe(200);
  return (await res.json()).id as string;
}

/**
 * The first-ad review, made the way a staff member makes it: the admin console's own «نشر» form
 * (adminDecideListingAction in src/app/_actions/classifieds.ts). The admin API would need an ADMIN_MOBILE session
 * with TOTP on top of the staff web session this suite already uses, and that second login flow has nothing to do
 * with what this test is about.
 */
async function publishFromReviewQueue(admin: Page, title: string) {
  await admin.goto('/admin/classifieds?status=PENDING');
  const row = admin.locator('li', { hasText: title }).first();
  await expect(row, `«${title}» is in the review queue`).toBeVisible();
  await row.getByRole('button', { name: 'نشر' }).click();
  await expect(row, `«${title}» left the review queue after the decision`).toHaveCount(0);
}

test('publish, first-ad review, phone request and approve, then the 5-live cap', async ({ browser, request }) => {
  const governorateId = await firstGovernorateId();
  // /api/v1 is Bearer-only by design (src/server/api/authenticate.ts) and never reads the web session cookie, so the
  // API calls authenticate the way the apps do, with an access token from the official login endpoint. A mobile
  // sign-in adds its own MOBILE-scope session and revokes nothing, so the web sessions — and every page below —
  // stay signed in.
  const sellerToken = await mobileAccessToken(request, 'ahmed@demo.edmn.local');
  const buyerToken = await mobileAccessToken(request, 'mona@demo.edmn.local');
  const admin = await adminLogin(browser);
  const seller = bearer(sellerToken);
  const buyer = bearer(buyerToken);

  const stamp = Date.now();
  const firstTitle = `تويوتا كورولا ${stamp}`;
  const firstId = await createDraft(request, sellerToken, governorateId, firstTitle, 950_000_00);
  const publish = await request.post(`/api/v1/classifieds/listings/${firstId}/publish`, { headers: { ...idem(), ...seller } });
  expect(publish.status(), await publish.text()).toBe(200);
  expect((await publish.json()).reviewRequired).toBe(true);

  // Held for review: not live yet, and the admin queue lists it. The detail route answers with the listing itself
  // (no wrapper), and only the owner can see a listing that is not ACTIVE.
  const publicView = await request.get(`/api/v1/classifieds/listings/${firstId}`, { headers: seller });
  const viewText = await publicView.text();
  expect(publicView.status(), viewText).toBe(200);
  const viewBody = JSON.parse(viewText);
  expect(viewBody.status, 'the first ad is held for review').toBe('PENDING');
  expect(viewBody.mine, 'the Bearer identity is the advertiser').toBe(true);

  await publishFromReviewQueue(admin, firstTitle);

  // A second customer asks for the number; the advertiser approves it.
  const ask = await request.post(`/api/v1/classifieds/listings/${firstId}/phone-reveal`, { headers: { ...idem(), ...buyer } });
  expect(ask.status(), await ask.text()).toBe(200);
  const reveal = await ask.json();

  const pending = await request.get('/api/v1/classifieds/phone-reveals', { headers: seller });
  expect((await pending.json()).items.map((i: { id: string }) => i.id)).toContain(reveal.id);

  const approve = await request.post(`/api/v1/classifieds/phone-reveals/${reveal.id}/decision`, {
    headers: { ...idem(), ...seller },
    data: { decision: 'APPROVED' },
  });
  expect(approve.status(), await approve.text()).toBe(200);

  const afterApprove = await request.get(`/api/v1/classifieds/listings/${firstId}`, { headers: buyer });
  const afterText = await afterApprove.text();
  expect(afterApprove.status(), afterText).toBe(200);
  const afterBody = JSON.parse(afterText);
  expect(afterBody.phoneRequest, 'the buyer’s request is approved').toBe('APPROVED');
  expect(afterBody.phone ?? '', 'the buyer now reads the advertiser’s number').toMatch(/01\d{9}/);

  // Fill the allowance to five live ads, then the sixth publish is refused with the cap message.
  for (let i = 2; i <= 5; i++) {
    const title = `عربية ${i} ${stamp}`;
    const id = await createDraft(request, sellerToken, governorateId, title, 500_000_00);
    const res = await request.post(`/api/v1/classifieds/listings/${id}/publish`, { headers: { ...idem(), ...seller } });
    expect(res.status(), await res.text()).toBe(200);
    const body = await res.json();
    if (body.reviewRequired) await publishFromReviewQueue(admin, title);
  }
  const sixthId = await createDraft(request, sellerToken, governorateId, `زيادة ${stamp}`, 400_000_00);
  const sixth = await request.post(`/api/v1/classifieds/listings/${sixthId}/publish`, { headers: { ...idem(), ...seller } });
  expect(sixth.status()).toBe(409);
  expect(await sixth.text()).toContain('إعلانات نشطة');

  // Free the allowance again so a second run of this spec on the same database starts from the same place.
  const mine = await request.get('/api/v1/classifieds/mine', { headers: seller });
  const live = ((await mine.json()).items as { id: string; status: string }[]).filter((l) => l.status === 'ACTIVE' || l.status === 'PENDING');
  for (const listing of live) {
    await request.post(`/api/v1/classifieds/listings/${listing.id}/status`, {
      headers: { ...idem(), ...seller },
      data: { status: 'SOLD' },
    });
  }
});
