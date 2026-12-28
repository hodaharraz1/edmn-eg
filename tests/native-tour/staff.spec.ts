import { test, expect, type Browser, type Page } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { adminLogin, customerLogin, acceptDialogs, q, PDF } from '../e2e/helpers';

/**
 * The staff and the seller of the native purchase tour, through the real web screens (the admin dashboard and the
 * seller dashboard), never through server functions. The buyer is the customer app on the emulator; this test waits
 * for each thing the buyer does and answers it the way the people at EDMN and the seller would:
 *
 *   identity sent        -> an identity reviewer approves it (/admin/identity/:id)
 *   transfer proof sent  -> a payments reviewer starts the review, a DIFFERENT staff member confirms (/admin/payments/:id)
 *   order paid           -> the seller confirms, prepares and ships it with a waybill (/seller/orders/:id)
 *   receipt confirmed    -> finance requests the release, a DIFFERENT checker executes it (/admin/releases/:id)
 *   funds available      -> the seller asks for a withdrawal, a checker approves it, finance records the transfer
 *
 * Only the buyer the app signs up during this run is followed (uitest.*@example.com, created after this test
 * started), so the demo seed's own queues stay as they are. Each screen is photographed into TOUR_SHOTS.
 */

const BASE = process.env.TOUR_BASE_URL ?? 'http://localhost:3000';
const host = new URL(BASE).hostname;
if (!['localhost', '127.0.0.1', '[::1]'].includes(host)) throw new Error(`the tour staff only work against a local server, not ${BASE}`);
const SHOTS = process.env.TOUR_SHOTS ?? 'test-results/native-tour/shots';
mkdirSync(SHOTS, { recursive: true });
// Whole-purchase steps the run must reach; the withdrawal can be left out (TOUR_STAFF_WITHDRAWAL=0).
const WITHDRAWAL = process.env.TOUR_STAFF_WITHDRAWAL !== '0';

let shot = 0;
async function snap(page: Page, name: string) {
  shot += 1;
  await page.screenshot({ path: join(SHOTS, `${String(shot).padStart(2, '0')} ${name}.png`), fullPage: true });
}

function log(line: string) {
  console.log(`tour-staff: ${line}`);
}

type Row = Record<string, string>;
const one = async (sql: string, params: unknown[]) => (await q<Row>(sql, params))[0];

async function approveIdentity(browser: Browser, id: string) {
  const reviewer = await adminLogin(browser, 'catalog@edmn.local');
  await reviewer.goto(`/admin/identity/${id}`);
  await reviewer.waitForLoadState('networkidle');
  await snap(reviewer, 'staff identity case');
  await reviewer.locator('select[name=decision]').selectOption('APPROVE');
  await reviewer.getByRole('button', { name: 'تسجيل القرار' }).click();
  await expect.poll(async () => (await one(`select status from user_identity_verifications where id = $1`, [id]))?.status).toBe('APPROVED');
  await reviewer.reload();
  await snap(reviewer, 'staff identity approved');
  await reviewer.context().close();
}

async function confirmPayment(browser: Browser, paymentId: string) {
  const reviewer = await adminLogin(browser, 'payments@edmn.local');
  acceptDialogs(reviewer);
  await reviewer.goto(`/admin/payments/${paymentId}`);
  await reviewer.waitForLoadState('networkidle');
  await snap(reviewer, 'staff payment proof');
  await reviewer.getByRole('button', { name: 'بدء المراجعة' }).click();
  await expect.poll(async () => (await one(`select review_started_by from payments where id = $1`, [paymentId]))?.review_started_by).toBeTruthy();
  await reviewer.context().close();
  const confirmer = await adminLogin(browser, 'admin@edmn.local');
  acceptDialogs(confirmer);
  await confirmer.goto(`/admin/payments/${paymentId}`);
  await confirmer.waitForLoadState('networkidle');
  await snap(confirmer, 'staff payment under review');
  await confirmer.getByRole('button', { name: /تأكيد دفع/ }).click();
  await expect.poll(async () => (await one(`select status from payments where id = $1`, [paymentId]))?.status).toBe('CONFIRMED');
  await confirmer.reload();
  await snap(confirmer, 'staff payment confirmed');
  await confirmer.context().close();
}

async function ship(browser: Browser, soId: string, sellerEmail: string) {
  const status = async () => (await one(`select status from seller_orders where id = $1`, [soId]))?.status;
  const seller = await customerLogin(browser, sellerEmail);
  await seller.goto(`/seller/orders/${soId}`);
  await seller.waitForLoadState('networkidle');
  await snap(seller, 'seller new paid order');
  await seller.getByRole('button', { name: 'تأكيد الطلب' }).click();
  await expect.poll(status).toBe('SELLER_CONFIRMED');
  await seller.reload();
  await seller.getByRole('button', { name: 'بدء التجهيز' }).click();
  await expect.poll(status).toBe('PROCESSING');
  await seller.reload();
  await seller.locator('input[name=carrierName]').fill('بوسطة');
  await seller.locator('input[name=trackingNumber]').fill(`BOSTA-TOUR-${Date.now()}`);
  await seller.locator('input[name=waybill]').setInputFiles({ name: 'waybill.pdf', mimeType: 'application/pdf', buffer: PDF });
  await seller.locator('input[name=markShipped]').check();
  await seller.getByRole('button', { name: 'حفظ' }).first().click();
  await expect.poll(status).toBe('SHIPPED');
  await seller.reload();
  await snap(seller, 'seller order shipped');
  await seller.context().close();
}

async function release(browser: Browser, soId: string) {
  const operator = await adminLogin(browser, 'finance@edmn.local');
  await operator.goto(`/admin/releases/${soId}`);
  await operator.waitForLoadState('networkidle');
  await snap(operator, 'finance release request');
  const maker = operator.getByTestId('movement-maker-SELLER_RELEASE');
  await maker.locator('input[name=reason]').fill('استلام مؤكد من المشتري ولا توجد موانع');
  await maker.getByRole('button', { name: /طلب إتاحة/ }).click();
  await expect(operator.getByTestId('movement-open-SELLER_RELEASE')).toContainText('بانتظار معتمد آخر');
  await operator.context().close();
  const checker = await adminLogin(browser, 'checker@edmn.local');
  await checker.goto(`/admin/releases/${soId}`);
  await checker.waitForLoadState('networkidle');
  const open = checker.getByTestId('movement-open-SELLER_RELEASE');
  await open.locator('form').filter({ has: checker.getByRole('button', { name: /اعتماد إتاحة/ }) }).locator('input[name=reason]').fill('مراجعة الطلب والتنفيذ');
  await checker.getByRole('button', { name: /اعتماد إتاحة/ }).click();
  await expect.poll(async () => (await one(`select status from seller_orders where id = $1`, [soId]))?.status).toBe('COMPLETED');
  await checker.reload();
  await snap(checker, 'finance release executed');
  await checker.context().close();
}

async function withdraw(browser: Browser, sellerId: string, sellerEmail: string) {
  const seller = await customerLogin(browser, sellerEmail);
  await seller.goto('/seller/withdrawals');
  await seller.waitForLoadState('networkidle');
  const before = new Date().toISOString();
  await seller.locator('input[name=preview]').fill('500');
  await seller.getByRole('button', { name: 'احسب رسوم التحويل' }).click();
  await expect(seller.getByTestId('transfer-net')).toBeVisible();
  await snap(seller, 'seller withdrawal preview');
  await seller.getByRole('button', { name: /تأكيد طلب سحب/ }).click();
  await expect.poll(async () => (await q(`select id from withdrawal_requests where seller_id = $1 and created_at >= $2`, [sellerId, before])).length).toBe(1);
  const w = await one(`select id from withdrawal_requests where seller_id = $1 and created_at >= $2`, [sellerId, before]);
  await seller.context().close();
  const wStatus = async () => (await one(`select status from withdrawal_requests where id = $1`, [w.id]))?.status;
  const checker = await adminLogin(browser, 'checker@edmn.local');
  await checker.goto(`/admin/withdrawals/${w.id}`);
  await checker.waitForLoadState('networkidle');
  await snap(checker, 'finance withdrawal request');
  await checker.getByRole('button', { name: /اعتماد وحجز/ }).click();
  await expect.poll(wStatus).toBe('APPROVED');
  await checker.context().close();
  const operator = await adminLogin(browser, 'finance@edmn.local');
  await operator.goto(`/admin/withdrawals/${w.id}`);
  await operator.waitForLoadState('networkidle');
  await operator.locator('input[name=reference]').fill(`TRX-TOUR-${Date.now()}`);
  await operator.getByRole('button', { name: 'تأكيد الصرف' }).click();
  await expect.poll(wStatus).toBe('PAID');
  await operator.reload();
  await snap(operator, 'finance withdrawal paid');
  await operator.context().close();
}

test('the staff and the seller answer the app buyer through the web screens, end to end', async ({ browser }) => {
  const since = new Date().toISOString();
  const done = new Set<string>();
  let finished = false;
  log('ready');
  while (!finished) {
    const buyer = await one(`select id from users where email like 'uitest.%@example.com' and created_at >= $1 order by created_at desc limit 1`, [since]);
    if (buyer) {
      const id = await one(`select id from user_identity_verifications where user_id = $1 and status = 'PENDING_REVIEW'`, [buyer.id]);
      if (id && !done.has(`id:${id.id}`)) {
        done.add(`id:${id.id}`);
        await approveIdentity(browser, id.id);
        log(`identity ${id.id} approved`);
      }
      const proof = await one(
        `select s.payment_id from payment_submissions s join payments p on p.id = s.payment_id join orders o on o.id = p.order_id
         where o.customer_id = $1 and s.status = 'SUBMITTED' order by s.created_at desc limit 1`, [buyer.id]);
      if (proof && !done.has(`pay:${proof.payment_id}`)) {
        done.add(`pay:${proof.payment_id}`);
        await confirmPayment(browser, proof.payment_id);
        log(`payment ${proof.payment_id} confirmed`);
      }
      const orders = await q<Row>(
        `select so.id, so.status, so.seller_id, u.email seller_email from seller_orders so join orders o on o.id = so.order_id
         join sellers s on s.id = so.seller_id join users u on u.id = s.owner_user_id where o.customer_id = $1`, [buyer.id]);
      for (const so of orders) {
        if (so.status === 'PAID' && !done.has(`ship:${so.id}`)) {
          done.add(`ship:${so.id}`);
          await ship(browser, so.id, so.seller_email);
          log(`seller order ${so.id} shipped`);
        }
        if (so.status === 'DELIVERED' && !done.has(`release:${so.id}`)) {
          done.add(`release:${so.id}`);
          await release(browser, so.id);
          log(`seller order ${so.id} released to the seller`);
          if (WITHDRAWAL) {
            await withdraw(browser, so.seller_id, so.seller_email);
            log(`seller ${so.seller_id} withdrawal paid`);
          }
          finished = true;
        }
      }
    }
    if (!finished) await new Promise((r) => setTimeout(r, 3000));
  }
  log('done');
});
