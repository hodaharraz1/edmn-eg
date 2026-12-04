/* PKG-WEB-PARITY-01: web screenshots @390px (the app viewport) for every route that exists on the
   web, into docs/parity/web-*.png, to be paired with the Flutter app captures of the same screens.
   Runs in small batches against a fresh local dev server (it OOMs after a handful of page
   compiles): node scripts/parity-shots.mjs --batch anon1
   Batches: anon1..anon4, buyer1..buyer7, seller1..seller5. Existing shots are skipped. */
import { chromium } from 'playwright';
import { existsSync, mkdirSync } from 'node:fs';

const BASE = process.env.BASE_URL || 'http://localhost:3100';
const OUT = 'docs/parity';
mkdirSync(OUT, { recursive: true });
const BUYER = { email: 'ahmed@demo.edmn.local', pass: 'Demo@12345' };
const SELLER = { email: 'anaqa@demo.edmn.local', pass: 'Demo@12345' };
const SELLER2 = { email: 'techzone@demo.edmn.local', pass: 'Demo@12345' };

const which = process.argv[process.argv.indexOf('--batch') + 1];
if (!which) throw new Error('--batch required');

// name, path | {discover: fn} resolved after the listing loads, role: anon|buyer|seller
const batches = {
  anon1: [['home', '/'], ['categories', '/categories'], ['search', '/search?q=خلاط'], ['login', '/login']],
  anon2: [['register', '/register'], ['forgot-password', '/forgot-password'], ['reset-password', '/reset-password'], ['cart-anon', '/cart']],
  anon3: [
    ['category', async (p) => (await p.goto(BASE + '/categories', { waitUntil: 'load' }), await p.locator('a[href*="/category/"]').first().getAttribute('href'))],
    ['product', async (p) => (await p.goto(BASE + '/', { waitUntil: 'load' }), await p.locator('a[href*="/product/"]').first().getAttribute('href'))],
    ['product-questions', async (p) => { await p.goto(BASE + '/', { waitUntil: 'load' }); const h = await p.locator('a[href*="/product/"]').first().getAttribute('href'); return h + '/questions'; }],
    ['store', async (p) => { await p.goto(BASE + '/', { waitUntil: 'load' }); const h = await p.locator('a[href*="/product/"]').first().getAttribute('href'); await p.goto(BASE + h, { waitUntil: 'load' }); return await p.locator('a[href*="/store/"]').first().getAttribute('href'); }],
  ],
  anon4: [
    ['legal', async (p) => (await p.goto(BASE + '/', { waitUntil: 'load' }), await p.locator('a[href*="/legal/"]').first().getAttribute('href'))],
    ['pages', '/pages/about'],
  ],
  buyer1: [['account', '/account'], ['account-profile', '/account/profile'], ['account-security', '/account/security'], ['account-addresses', '/account/addresses']],
  buyer2: [['account-wallet', '/account/wallet'], ['account-orders', '/account/orders'], ['account-payments', '/account/payments'], ['account-wishlist', '/account/wishlist']],
  buyer3: [
    ['account-order', async (p) => pick(p, '/account/orders', 'a[href*="/account/orders/"]', ['/pay'])],
    ['account-order-pay', async (p) => { const h = await pick(p, '/account/orders', 'a[href*="/account/orders/"]', ['/pay']); return h + '/pay'; }],
    ['account-receiving', '/account/receiving'],
    ['checkout', '/checkout'],
  ],
  buyer4: [['account-deals', '/account/deals'], ['account-deal-new', '/account/deals/new'],
    ['account-deal', async (p) => pick(p, '/account/deals', 'a[href*="/account/deals/"]', ['/new'])],
    ['cart', '/cart']],
  buyer5: [['account-disputes', '/account/disputes'], ['account-dispute-new', '/account/disputes/new?so=41bc9941-6237-40da-8680-8ce25ce71b67'],
    ['account-dispute', async (p) => pick(p, '/account/disputes', 'a[href*="/account/disputes/"]', ['/new'])],
    ['account-returns', '/account/returns']],
  buyer6: [['account-return-new', '/account/returns/new?so=41bc9941-6237-40da-8680-8ce25ce71b67'],
    ['account-return', async (p) => pick(p, '/account/returns', 'a[href*="/account/returns/"]', ['/new'])],
    ['account-messages', '/account/messages'],
    ['account-message', async (p) => pick(p, '/account/messages', 'a[href*="/account/messages/"]', [])]],
  buyer7: [['account-notifications', '/account/notifications'], ['account-notifications-settings', '/account/notifications/settings'],
    ['account-identity', '/account/identity'], ['account-blocked', '/account/blocked']],
  buyer8: [['account-support-new', '/account/support/new'],
    ['account-support', async (p) => pick(p, '/account/support', 'a[href*="/account/support/"]', ['/new'])],
    ['account-addresses-form', async (p) => { await p.goto(BASE + '/account/addresses', { waitUntil: 'load' }); await p.getByRole('button', { name: /أضف|إضافة|جديد/ }).first().click().catch(() => {}); await p.waitForTimeout(800); return null; }],
  ],
  seller1: [['seller-dash', '/seller'], ['seller-products', '/seller/products'], ['seller-product-new', '/seller/products/new'], ['seller-orders', '/seller/orders']],
  seller2: [
    ['seller-product', async (p) => pick(p, '/seller/products', 'a[href*="/seller/products/"]', ['/new'])],
    ['seller-order', async (p) => pick(p, '/seller/orders', 'a[href*="/seller/orders/"]', [])],
    ['seller-balance', '/seller/balance'], ['seller-withdrawals', '/seller/withdrawals']],
  seller3: [['seller-messages', '/seller/messages'],
    ['seller-message', async (p) => pick(p, '/seller/messages', 'a[href*="/seller/messages/"]', [])],
    ['seller-promotions', '/seller/promotions'], ['seller-questions', '/seller/questions']],
  seller4: [['seller-returns', '/seller/returns'],
    ['seller-return', async (p) => pick(p, '/seller/returns', 'a[href*="/seller/returns/"]', [])],
    ['seller-shipping', '/seller/shipping'], ['seller-store', '/seller/store']],
  seller5: [['seller-settings', '/seller/settings'], ['seller-onboarding', '/seller/onboarding'], ['seller-finance', '/seller/finance']],

  buyer3a: [['account-order-pay', async (p) => { const h = await pick(p, '/account/orders', 'a[href*="/account/orders/"]', ['/pay']); return h + '/pay'; }], ['account-receiving', '/account/receiving'], ['checkout', '/checkout']],
  buyer4a: [['account-deals', '/account/deals'], ['account-deal-new', '/account/deals/new'], ['cart', '/cart']],
  buyer4b: [['account-deal', async (p) => pick(p, '/account/deals', 'a[href*="/account/deals/"]', ['/new'])]],
  buyer5a: [['account-disputes', '/account/disputes'], ['account-dispute-new', '/account/disputes/new?so=41bc9941-6237-40da-8680-8ce25ce71b67'], ['account-returns', '/account/returns']],
  buyer5b: [['account-dispute', async (p) => pick(p, '/account/disputes', 'a[href*="/account/disputes/"]', ['/new'])]],
  buyer6a: [['account-return-new', '/account/returns/new?so=41bc9941-6237-40da-8680-8ce25ce71b67'], ['account-return', async (p) => pick(p, '/account/returns', 'a[href*="/account/returns/"]', ['/new'])]],
  buyer6b: [['account-messages', '/account/messages'], ['account-message', async (p) => pick(p, '/account/messages', 'a[href*="/account/messages/"]', [])]],
  buyer7a: [['account-notifications', '/account/notifications'], ['account-notifications-settings', '/account/notifications/settings'], ['account-identity', '/account/identity']],
  buyer7b: [['account-blocked', '/account/blocked'], ['account-support-new', '/account/support/new']],
  buyer7c: [['account-support', async (p) => pick(p, '/account/support', 'a[href*="/account/support/"]', ['/new'])], ['account-addresses-form', async (p) => { await p.goto(BASE + '/account/addresses', { waitUntil: 'load' }); await p.getByRole('button', { name: /أضف|إضافة|جديد/ }).first().click().catch(() => {}); await p.waitForTimeout(800); return null; }]],
  seller1a: [['seller-dash', '/seller'], ['seller-products', '/seller/products']],
  seller1b: [['seller-product-new', '/seller/products/new'], ['seller-orders', '/seller/orders']],
  seller2a: [['seller-product', async (p) => pick(p, '/seller/products', 'a[href*="/seller/products/"]', ['/new'])], ['seller-order', async (p) => pick(p, '/seller/orders', 'a[href*="/seller/orders/"]', [])]],
  seller2b: [['seller-balance', '/seller/balance'], ['seller-withdrawals', '/seller/withdrawals']],
  seller3a: [['seller-messages', '/seller/messages'], ['seller-message', async (p) => pick(p, '/seller/messages', 'a[href*="/seller/messages/"]', [])]],
  seller3b: [['seller-promotions', '/seller/promotions'], ['seller-questions', '/seller/questions']],
  seller4a: [['seller-returns', '/seller/returns'], ['seller-return', async (p) => pick(p, '/seller/returns', 'a[href*="/seller/returns/"]', [])]],
  seller4b: [['seller-shipping', '/seller/shipping'], ['seller-store', '/seller/store']],
  seller5a: [['seller-settings', '/seller/settings'], ['seller-onboarding', '/seller/onboarding'], ['seller-finance', '/seller/finance']],
  x1: [['account-deal-new', '/account/deals/new']],
  fixBuyer: [['account-deal-new', '/account/deals/new'], ['sell', '/sell']],
  x2: [['checkout', '/checkout'], ['cart', '/cart']],
  buyerY: [['account-dispute', async (p) => pick(p, '/account/disputes', 'a[href*="/account/disputes/"]', ['/new'])], ['account-return', async (p) => pick(p, '/account/returns', 'a[href*="/account/returns/"]', ['/new'])]],
  buyerZ: [['account-message', async (p) => pick(p, '/account/messages', 'a[href*="/account/messages/"]', [])], ['account-support', async (p) => pick(p, '/account/support', 'a[href*="/account/support/"]', ['/new'])]],
  sellerY: [['seller-order', async (p) => pick(p, '/seller/orders', 'a[href*="/seller/orders/"]', [])]],
  sellerZ: [['seller-orders', '/seller/orders'], ['seller-order', '/seller/orders/41bc9941-6237-40da-8680-8ce25ce71b67']],
  buyerW: [['account-support-list', '/account/support']],
  buyer9: [['account-recently-viewed', '/account/recently-viewed'], ['account-reorder', '/account/reorder'], ['account-deletion', '/account/deletion'], ['account-questions', '/account/questions']],
  buyer10: [['account-wallet-activity', '/account/wallet/activity'],
    ['account-wallet-activity-detail', async (p) => pick(p, '/account/wallet/activity', 'a[href*="/account/wallet/activity/"]', [])],
    ['account-wallet-deposit', '/account/wallet/deposit']],
  buyer11: [['account-reviews', '/account/reviews']],
  seller6: [['account-earnings', '/account/earnings'], ['seller-disputes', '/seller/disputes'],
    ['seller-dispute', async (p) => pick(p, '/seller/disputes', 'a[href*="/seller/disputes/"]', [])]],
};

async function pick(p, listPath, selector, exclude) {
  await p.goto(BASE + listPath, { waitUntil: 'load', timeout: 120000 });
  await p.waitForTimeout(800);
  const hrefs = await p.locator(selector).evaluateAll((els) => els.map((e) => e.getAttribute('href')));
  const h = hrefs.find((x) => x && !exclude.some((e) => x.includes(e)));
  if (!h) throw new Error('no detail link on ' + listPath);
  return h;
}

const browser = await chromium.launch();
const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, locale: 'ar-EG' });
const page = await ctx.newPage();
const entries = batches[which];
const role = which.startsWith('buyer') ? 'buyer' : which.startsWith('seller') ? 'seller' : 'anon';
if (role !== 'anon') {
  const cred = role === 'buyer' ? BUYER : (['sellerY', 'sellerZ', 'seller6'].includes(which) ? SELLER2 : SELLER);
  await page.goto(BASE + '/login', { waitUntil: 'load', timeout: 120000 });
  await page.getByLabel(/البريد الإلكتروني/).first().fill(cred.email);
  await page.getByLabel(/كلمة المرور/).first().fill(cred.pass);
  await page.getByRole('button', { name: 'تسجيل الدخول' }).first().click();
  await page.waitForURL((u) => !u.pathname.includes('/login'), { timeout: 45000 }).catch(() => {});
  console.log(page.url().includes('/login') ? '× LOGIN FAILED' : '✓ signed in as ' + role);
}
for (const [name, spec] of entries) {
  const file = `${OUT}/web-${name}.png`;
  if (existsSync(file)) { console.log('· skip', name); continue; }
  try {
    let path = spec;
    if (typeof spec === 'function') { path = await spec(page); if (path) await page.goto(BASE + path, { waitUntil: 'load', timeout: 120000 }); }
    else await page.goto(BASE + path, { waitUntil: 'load', timeout: 120000 });
    await page.waitForTimeout(1500);
    await page.screenshot({ path: file, fullPage: false, animations: 'disabled', timeout: 60000 });
    console.log('✓', name, typeof spec === 'function' ? '(' + (path || 'in-place') + ')' : path);
  } catch (e) { console.log('×', name, String(e).slice(0, 120)); }
}
await browser.close();
console.log('batch', which, 'done');
