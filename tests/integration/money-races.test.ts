import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { journalEntries, productVariants } from '@/server/db/schema';
import { addToCart, cartLines } from '@/server/modules/commerce/cart';
import { placeOrder } from '@/server/modules/commerce/orders';
import { priceLines } from '@/server/modules/commerce/pricing';
import { confirmReceipt } from '@/server/modules/commerce/fulfilment';
import { confirmPayment, startReview, submitProof } from '@/server/modules/payments/service';
import { reconcile, sellerBalances } from '@/server/modules/finance/ledger';
import { approveWithdrawal, requestWithdrawal } from '@/server/modules/finance/withdrawals';
import { DomainError } from '@/server/core/errors';
import type { Actor } from '@/server/core/actor';
import {
  checkout,
  ensurePaymentSetup,
  makeAdmin,
  makeCustomer,
  makeProduct,
  makeSeller,
  paymentOf,
  png,
  receiveAndRelease,
  sellerOrdersOf,
  shipIt,
  submitAndConfirm,
} from '../helpers/factory';

/**
 * The four money races, each fired at once from many callers on a real Postgres (the plan's readiness item 1).
 *
 * The existing tests (checkout-payments EDGE 1 and 3/4, fulfilment-finance EDGE 10 and 12) race two callers. Here each
 * race has 10 or more, and after every race the whole ledger must still reconcile: every account's projected balance
 * equals the sum of its journal lines, and total debits equal total credits (what `npm run ledger:check` checks).
 * A loser must fail with a DomainError (a clear Arabic refusal), never an unexpected crash.
 */

const RACERS = Number(process.env.RACERS ?? 10);

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
}, 120_000);

async function ledgerIsClean() {
  const r = await reconcile(db);
  expect(r.mismatches).toEqual([]);
  expect(r.trialBalanceOk).toBe(true);
}

function losersAreDomainErrors(results: PromiseSettledResult<unknown>[]) {
  for (const r of results) {
    if (r.status === 'rejected' && !(r.reason instanceof DomainError)) {
      const e = r.reason as Error & { cause?: { message?: string; code?: string } };
      throw new Error(`not a DomainError: ${e.message.slice(0, 300)} | cause: ${e.cause?.code} ${e.cause?.message}`);
    }
  }
}

describe('money races under real concurrency', () => {
  it('the last unit: 10 buyers check out at once, exactly one order is placed', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { stock: 1 });
    // Built one after another: only the checkouts below are the race.
    const buyers = [];
    for (let i = 0; i < RACERS; i += 1) buyers.push(await makeCustomer());
    for (const b of buyers) await addToCart({ userId: b.user.id }, p.variantId, 1);
    const prepared = await Promise.all(
      buyers.map(async (b) => {
        const lines = await cartLines(db, { userId: b.user.id });
        const priced = await priceLines(db, lines.map((l) => ({ variantId: l.variantId, quantity: l.quantity })), 1);
        return { b, expectedTotal: priced.grandTotal };
      }),
    );

    const results = await Promise.allSettled(
      prepared.map(({ b, expectedTotal }) =>
        placeOrder(b.actor, { addressId: b.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal }),
      ),
    );

    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(1);
    losersAreDomainErrors(results);
    const [v] = await db.select().from(productVariants).where(eq(productVariants.id, p.variantId));
    expect(v.reserved).toBe(1);
    expect(v.stockOnHand - v.reserved).toBe(0);
    await ledgerIsClean();
  }, 120_000);

  it('the payment confirmed 10 times at once posts money exactly once', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { stock: 5 });
    const c = await makeCustomer();
    const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }]);
    const payment = await paymentOf(order.id);
    const { submission } = await submitProof(
      c.actor,
      payment.id,
      { claimedAmount: String(payment.amountDue / 100), clientKey: randomUUID() },
      { data: await png(), name: 'p.png' },
    );
    await startReview(await makeAdmin(['PAYMENT_REVIEWER']), payment.id);

    const results = await Promise.allSettled(Array.from({ length: RACERS }, () => confirmPayment(admin, payment.id, submission.id)));

    losersAreDomainErrors(results);
    const fulfilled = results.filter((r): r is PromiseFulfilledResult<{ alreadyConfirmed: boolean }> => r.status === 'fulfilled');
    expect(fulfilled.filter((r) => !r.value.alreadyConfirmed)).toHaveLength(1);
    const [so] = await sellerOrdersOf(order.id);
    const entries = await db.select().from(journalEntries).where(eq(journalEntries.sourceId, so.id));
    expect(entries.filter((e) => e.entryType === 'ORDER_PAYMENT')).toHaveLength(1);
    await ledgerIsClean();
  }, 120_000);

  it('receipt confirmed 10 times at once: no money moves and the seller balance stays pending', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 1000_00, stock: 10 });
    const c = await makeCustomer();
    const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }]);
    await submitAndConfirm(c, order.id, admin);
    const [so] = await sellerOrdersOf(order.id);
    await shipIt(s.actor, so.id);
    const before = await db.select().from(journalEntries).where(eq(journalEntries.sourceId, so.id));

    const results = await Promise.allSettled(Array.from({ length: RACERS }, () => confirmReceipt(c.actor, so.id)));

    losersAreDomainErrors(results);
    expect(results.some((r) => r.status === 'fulfilled')).toBe(true);
    const after = await db.select().from(journalEntries).where(eq(journalEntries.sourceId, so.id));
    expect(after).toHaveLength(before.length);
    const b = await sellerBalances(db, s.actor.sellerId!);
    expect(b.available).toBe(0);
    expect(b.pending).toBe(so.sellerNet);
    await ledgerIsClean();
  }, 120_000);

  it('10 withdrawals approved at once cannot spend more than the available balance', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 1000_00, stock: 10 });
    const c = await makeCustomer();
    const order = await checkout(c, [{ variantId: p.variantId, qty: 1 }]);
    await submitAndConfirm(c, order.id, admin);
    const [so] = await sellerOrdersOf(order.id);
    await shipIt(s.actor, so.id);
    await receiveAndRelease(c.actor, so.id);
    const available = (await sellerBalances(db, s.actor.sellerId!)).available;
    expect(available).toBeGreaterThan(0);
    // Each request is 30% of the balance in whole pounds: three fit, the fourth does not.
    const amountPounds = Math.floor((available * 0.3) / 100);
    const fits = Math.floor(available / (amountPounds * 100));
    const requests = [];
    for (let i = 0; i < RACERS; i += 1) requests.push(await requestWithdrawal(s.actor, { amount: String(amountPounds), clientKey: randomUUID() }));
    const checker = await makeAdmin(['FINANCE_CHECKER']);

    const results = await Promise.allSettled(requests.map((w) => approveWithdrawal(checker, w.withdrawal.id)));

    losersAreDomainErrors(results);
    expect(results.filter((r) => r.status === 'fulfilled')).toHaveLength(fits);
    const b = await sellerBalances(db, s.actor.sellerId!);
    expect(b.available).toBeGreaterThanOrEqual(0);
    expect(b.available + b.reserved).toBe(available);
    expect(b.reserved).toBe(fits * amountPounds * 100);
    await ledgerIsClean();
  }, 120_000);
});
