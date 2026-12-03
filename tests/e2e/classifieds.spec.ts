import { expect, test, type Page } from '@playwright/test';
import { Client } from 'pg';
import { DB_URL, adminLogin, customerLogin, png } from './helpers';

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

async function createDraft(page: Page, governorateId: number, title: string, pricePiasters: number): Promise<string> {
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
  form.append('specs', JSON.stringify({ brand: 'toyota', model: 'Corolla', year: 2019, mileage: 90000, transmission: 'automatic', fuel: 'petrol', condition: 'used' }));
  const bytes = Uint8Array.from(photo);
  for (const i of [0, 1, 2]) form.append('photos', new File([bytes], `p${i}.png`, { type: 'image/png' }));
  const res = await page.request.post('/api/v1/classifieds/listings', { headers: idem(), multipart: form });
  expect(res.status(), await res.text()).toBe(200);
  return (await res.json()).id as string;
}

test('publish, first-ad review, phone request and approve, then the 5-live cap', async ({ browser }) => {
  const governorateId = await firstGovernorateId();
  const seller = await customerLogin(browser, 'ahmed@demo.edmn.local');
  const admin = await adminLogin(browser);

  const stamp = Date.now();
  const firstId = await createDraft(seller, governorateId, `تويوتا كورولا ${stamp}`, 950_000_00);
  const publish = await seller.request.post(`/api/v1/classifieds/listings/${firstId}/publish`, { headers: idem() });
  expect(publish.status(), await publish.text()).toBe(200);
  expect((await publish.json()).reviewRequired).toBe(true);

  // Held for review: it is not visible to buyers yet, and the admin queue lists it.
  const publicView = await seller.request.get(`/api/v1/classifieds/listings/${firstId}`);
  expect((await publicView.json()).listing?.status ?? 'PENDING').toBe('PENDING');

  const decide = await admin.request.post(`/api/v1/admin/classifieds/listings/${firstId}/decision`, {
    headers: idem(),
    data: { decision: 'PUBLISH' },
  });
  expect(decide.status(), await decide.text()).toBe(200);

  // A second customer asks for the number; the advertiser approves it.
  const buyer = await customerLogin(browser, 'mona@demo.edmn.local');
  const request = await buyer.request.post(`/api/v1/classifieds/listings/${firstId}/phone-reveal`, { headers: idem() });
  expect(request.status(), await request.text()).toBe(200);
  const reveal = await request.json();

  const pending = await seller.request.get('/api/v1/classifieds/phone-reveals');
  expect((await pending.json()).items.map((i: { id: string }) => i.id)).toContain(reveal.id);

  const approve = await seller.request.post(`/api/v1/classifieds/phone-reveals/${reveal.id}/decision`, {
    headers: idem(),
    data: { decision: 'APPROVED' },
  });
  expect(approve.status(), await approve.text()).toBe(200);

  const afterApprove = await buyer.request.get(`/api/v1/classifieds/listings/${firstId}`);
  const afterBody = await afterApprove.json();
  expect(afterBody.listing?.phone ?? afterBody.phone ?? '').toMatch(/01\d{9}/);

  // Fill the allowance to five live ads, then the sixth publish is refused with the cap message.
  for (let i = 2; i <= 5; i++) {
    const id = await createDraft(seller, governorateId, `عربية ${i} ${stamp}`, 500_000_00);
    const res = await seller.request.post(`/api/v1/classifieds/listings/${id}/publish`, { headers: idem() });
    expect(res.status(), await res.text()).toBe(200);
    const body = await res.json();
    if (body.reviewRequired) {
      const ok = await admin.request.post(`/api/v1/admin/classifieds/listings/${id}/decision`, { headers: idem(), data: { decision: 'PUBLISH' } });
      expect(ok.status(), await ok.text()).toBe(200);
    }
  }
  const sixthId = await createDraft(seller, governorateId, `زيادة ${stamp}`, 400_000_00);
  const sixth = await seller.request.post(`/api/v1/classifieds/listings/${sixthId}/publish`, { headers: idem() });
  expect(sixth.status()).toBe(409);
  expect(await sixth.text()).toContain('إعلانات نشطة');

  // Free the allowance again so a second run of this spec on the same database starts from the same place.
  const mine = await seller.request.get('/api/v1/classifieds/mine');
  const live = ((await mine.json()).items as { id: string; status: string }[]).filter((l) => l.status === 'ACTIVE' || l.status === 'PENDING');
  for (const listing of live) {
    await seller.request.post(`/api/v1/classifieds/listings/${listing.id}/status`, {
      headers: idem(),
      data: { status: 'SOLD' },
    });
  }
});
