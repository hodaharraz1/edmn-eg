/* PKG-WEB-APPLOOK-01 review screenshots: key pages on mobile (390px, the app look) and desktop
   (1440px) into docs/applook/. Runs against a local dev server seeded with demo data. */
import { chromium } from 'playwright';
import { existsSync } from 'node:fs';

const BASE = process.env.BASE_URL || 'http://localhost:3100';
const OUT = 'docs/applook';
const product = '/product/خلاط-فريش-600-وات-مع-مطحنه-a449f1';
const publicPages = [
  ['home', '/'],
  ['categories', '/categories'],
  ['category', '/category/electronics'],
  ['product', product],
  ['search', '/search?q=خلاط'],
];
const accountPages = [
  ['account', '/account'],
  ['wallet', '/account/wallet'],
  ['orders', '/account/orders'],
  ['cart', '/cart'],
];

const browser = await chromium.launch();
async function shot(page, name, vp) {
  if (existsSync(`${OUT}/${name}.png`)) { console.log('· skip', name); return; }
  await page.goto(BASE + vp[1], { waitUntil: 'load', timeout: 120000 });
  await page.waitForTimeout(1800); // fonts + client badges settle
  await page.screenshot({ path: `${OUT}/${name}.png`, fullPage: false });
  console.log('✓', name);
}
for (const [label, size] of [['mobile', { width: 390, height: 844 }], ['desktop', { width: 1440, height: 900 }]]) {
  const ctx = await browser.newContext({ viewport: size, locale: 'ar-EG' });
  const page = await ctx.newPage();
  for (const [name, path] of publicPages) await shot(page, `${label}-${name}`, [name, path]);
  // Sign in once per viewport with the demo customer, then the account pages.
  await page.goto(BASE + '/login', { waitUntil: 'load', timeout: 120000 });
  await page.getByLabel(/البريد الإلكتروني/).first().fill('ahmed@demo.edmn.local');
  await page.getByLabel(/كلمة المرور/).first().fill('Demo@12345');
  await page.getByRole('button', { name: 'تسجيل الدخول' }).first().click();
  await page.waitForURL((u) => !u.pathname.includes('/login'), { timeout: 45000 }).catch(() => {});
  await page.waitForTimeout(1200);
  const signedIn = !page.url().includes('/login');
  console.log(signedIn ? '✓ signed in' : '× login failed (account shots will show the login redirect)');
  if (signedIn) for (const [name, path] of accountPages) await shot(page, `${label}-${name}`, [name, path]);
  await ctx.close();
}
await browser.close();
console.log('done');
