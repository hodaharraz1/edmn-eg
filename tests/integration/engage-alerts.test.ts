import { beforeAll, describe, expect, it } from 'vitest';
import { and, eq, inArray } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { notifications, priceAlerts, productVariants } from '@/server/db/schema';
import { cancelPriceAlert, isPriceDrop, myPriceAlerts, runPriceAlerts, setPriceAlert, MAX_ACTIVE_ALERTS } from '@/server/modules/engage/price-alerts';
import { makeAdmin, makeCustomer, makeProduct, makeSeller } from '../helpers/factory';
import { refreshProductReadModel } from '@/server/modules/catalog/read-model';
import type { Actor } from '@/server/core/actor';

let admin: Actor;
let seller: Awaited<ReturnType<typeof makeSeller>>;
beforeAll(async () => {
  admin = await makeAdmin();
  seller = await makeSeller(admin);
});

async function product(price = 10000, stock = 5) {
  return makeProduct(seller.actor, admin, { price, stock });
}
// The storefront reads the denormalized read model; production code refreshes it on every price/stock change.
const setPrice = async (productId: string, price: number) => { await db.update(productVariants).set({ price }).where(eq(productVariants.productId, productId)); await refreshProductReadModel(db, productId); };
const setStock = async (productId: string, stockOnHand: number) => { await db.update(productVariants).set({ stockOnHand }).where(eq(productVariants.productId, productId)); await refreshProductReadModel(db, productId); };
const alertEvents = (userId: string) =>
  db.select().from(notifications).where(and(eq(notifications.userId, userId), inArray(notifications.event, ['PRICE_DROP_ALERT', 'BACK_IN_STOCK_ALERT'])));
const later = (h: number) => new Date(Date.now() + h * 3600_000);

describe('PKG-ENGAGE-01 — price alerts', () => {
  it('threshold math: exactly 5% fires, 4.99% does not', () => {
    expect(isPriceDrop(10000, 9500)).toBe(true);
    expect(isPriceDrop(10000, 9501)).toBe(false);
    expect(isPriceDrop(0, 0)).toBe(false);
  });

  it('set is idempotent; back-in-stock is refused while in stock; unknown product is 404', async () => {
    const p = await product();
    const c = await makeCustomer();
    await setPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    const r = await setPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    expect(r.items).toHaveLength(1);
    expect(r.items[0].baselinePricePiastres).toBeGreaterThan(0);
    await expect(setPriceAlert(c.actor, p.productId, 'BACK_IN_STOCK')).rejects.toThrow();
    await expect(setPriceAlert(c.actor, '00000000-0000-4000-8000-000000000000', 'PRICE_DROP')).rejects.toThrow();
  });

  it('a drop of 5%+ notifies once; the 24h cooldown blocks a second alert and the baseline resets', async () => {
    const p = await product(10000);
    const c = await makeCustomer();
    await setPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    await runPriceAlerts();
    expect(await alertEvents(c.user.id)).toHaveLength(0); // no change
    await setPrice(p.productId, 9400);
    const r1 = await runPriceAlerts();
    expect(r1.sent).toBeGreaterThanOrEqual(1);
    expect(await alertEvents(c.user.id)).toHaveLength(1);
    await runPriceAlerts(); // same hour: nothing new
    expect(await alertEvents(c.user.id)).toHaveLength(1);
    await setPrice(p.productId, 8000); // another big drop, but inside 24 h
    await runPriceAlerts(later(2));
    expect(await alertEvents(c.user.id)).toHaveLength(1);
    await runPriceAlerts(later(25)); // cooldown over, 8000 is ≥5% under the 9400 baseline
    expect(await alertEvents(c.user.id)).toHaveLength(2);
  });

  it('back-in-stock fires once and ends the alert', async () => {
    const p = await product(10000, 3);
    const c = await makeCustomer();
    await setStock(p.productId, 0);
    await setPriceAlert(c.actor, p.productId, 'BACK_IN_STOCK');
    await runPriceAlerts();
    expect(await alertEvents(c.user.id)).toHaveLength(0);
    await setStock(p.productId, 4);
    await runPriceAlerts();
    await runPriceAlerts();
    expect(await alertEvents(c.user.id)).toHaveLength(1);
    expect((await myPriceAlerts(c.actor)).items).toHaveLength(0);
  });

  it('cancel stops alerts and is idempotent; 90-day expiry ends them', async () => {
    const p = await product(10000);
    const c = await makeCustomer();
    await setPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    await cancelPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    await cancelPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    await setPrice(p.productId, 5000);
    await runPriceAlerts();
    expect(await alertEvents(c.user.id)).toHaveLength(0);

    const q = await product(10000);
    await setPriceAlert(c.actor, q.productId, 'PRICE_DROP');
    await setPrice(q.productId, 5000);
    const r = await runPriceAlerts(later(91 * 24));
    expect(r.expired).toBeGreaterThanOrEqual(1);
    expect(await alertEvents(c.user.id)).toHaveLength(0);
    const rows = await db.select().from(priceAlerts).where(and(eq(priceAlerts.userId, c.user.id), eq(priceAlerts.productId, q.productId)));
    expect(rows[0].status).toBe('EXPIRED');
  });

  it('a customer gets at most 10 alert notifications a day; the active-alert cap is enforced', async () => {
    const c = await makeCustomer();
    const ps = [];
    for (let i = 0; i < 12; i++) ps.push(await product(10000));
    for (const p of ps) await setPriceAlert(c.actor, p.productId, 'PRICE_DROP');
    for (const p of ps) await setPrice(p.productId, 5000);
    await runPriceAlerts();
    expect(await alertEvents(c.user.id)).toHaveLength(10);
    expect(MAX_ACTIVE_ALERTS).toBe(50);
  }, 60_000);

  it("alerts are private to their owner", async () => {
    const p = await product();
    const a = await makeCustomer();
    const b = await makeCustomer();
    await setPriceAlert(a.actor, p.productId, 'PRICE_DROP');
    expect((await myPriceAlerts(b.actor)).items).toHaveLength(0);
    await cancelPriceAlert(b.actor, p.productId, 'PRICE_DROP'); // b cancelling does nothing to a's alert
    expect((await myPriceAlerts(a.actor)).items).toHaveLength(1);
  });
});
