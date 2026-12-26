import { randomUUID } from 'node:crypto';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import pg from 'pg';
import sharp from 'sharp';
import { db } from '@/server/db/client';
import { governorates, stores, users } from '@/server/db/schema';
import { adminActor, customerActor } from '@/server/auth/actors';
import { publicProductSearch } from '@/server/modules/catalog/public-read';
import { buyerOrders } from '@/server/modules/mobile/buyer';
import { sellerOrdersPage } from '@/server/modules/mobile/seller';
import { orderMonitor } from '@/server/modules/admin-mobile/monitoring';
import { browseListings, decideListing, publishListing, saveDraft } from '@/server/modules/classifieds/service';
import type { Actor } from '@/server/core/actor';
import { checkout, ensurePaymentSetup, makeAdmin, makeCustomer, makeProduct, makeSeller, makeUser, submitAndConfirm } from '../helpers/factory';

/**
 * N+1 guard for the list pages (the plan's readiness item 2).
 *
 * Each list is read twice: once with FEW items and once with MANY. The number of SQL statements must be the same: a
 * list that runs one more query per row (a lookup inside a loop) grows with the page and fails here. Statements are
 * counted at the driver (every `pg` client query), so a lookup the list does through any helper is counted too.
 */

const FEW = 2;
const MANY = 8;

let counting = false;
let statements = 0;
const original = pg.Client.prototype.query;

beforeAll(() => {
  pg.Client.prototype.query = function (this: pg.Client, ...args: unknown[]) {
    if (counting) statements += 1;
    return (original as (...a: unknown[]) => unknown).apply(this, args);
  } as typeof original;
});
afterAll(() => {
  pg.Client.prototype.query = original;
});

async function countStatements(read: () => Promise<unknown>): Promise<number> {
  await read(); // warm any per-process cache, so both reads are measured the same way
  statements = 0;
  counting = true;
  try {
    await read();
  } finally {
    counting = false;
  }
  return statements;
}

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
}, 120_000);

/** One seller with `n` live products and one customer with `n` orders from that seller. */
async function marketWith(n: number) {
  const s = await makeSeller(admin);
  const products = [];
  for (let i = 0; i < n; i += 1) products.push(await makeProduct(s.actor, admin, { stock: 20 }));
  const c = await makeCustomer();
  // A name nobody else has, so the admin search returns exactly this customer's orders.
  const name = `عميل عد ${randomUUID().slice(0, 8)}`;
  await db.update(users).set({ fullName: name }).where(eq(users.id, c.user.id));
  // Paid, because a seller only sees an order once its payment is confirmed.
  for (const p of products) await submitAndConfirm(c, (await checkout(c, [{ variantId: p.variantId, qty: 1 }])).id, admin);
  const [store] = await db.select({ slug: stores.slug }).from(stores).where(eq(stores.sellerId, s.actor.sellerId!));
  return { s, c, name, storeSlug: store.slug };
}

describe('list pages run the same number of queries for 2 items and for 8', () => {
  let few: Awaited<ReturnType<typeof marketWith>>;
  let many: Awaited<ReturnType<typeof marketWith>>;
  beforeAll(async () => {
    few = await marketWith(FEW);
    many = await marketWith(MANY);
  }, 300_000);

  it('catalog search (a store page)', async () => {
    const a = await countStatements(() => publicProductSearch({ storeSlug: few.storeSlug, pageSize: 24 }));
    const b = await countStatements(() => publicProductSearch({ storeSlug: many.storeSlug, pageSize: 24 }));
    expect((await publicProductSearch({ storeSlug: many.storeSlug, pageSize: 24 })).items).toHaveLength(MANY);
    expect(a).toBeGreaterThan(0); // the counter really counts
    expect(b).toBe(a);
  });

  it("the buyer's orders", async () => {
    const a = await countStatements(() => buyerOrders(few.c.actor, 1));
    const b = await countStatements(() => buyerOrders(many.c.actor, 1));
    expect((await buyerOrders(many.c.actor, 1)).items).toHaveLength(MANY);
    expect(a).toBeGreaterThan(0); // the counter really counts
    expect(b).toBe(a);
  });

  it("the seller's orders", async () => {
    const a = await countStatements(() => sellerOrdersPage(few.s.actor, null, 1));
    const b = await countStatements(() => sellerOrdersPage(many.s.actor, null, 1));
    expect((await sellerOrdersPage(many.s.actor, null, 1)).items).toHaveLength(MANY);
    expect(a).toBeGreaterThan(0); // the counter really counts
    expect(b).toBe(a);
  });

  it("the admin's order monitor", async () => {
    const a = await countStatements(() => orderMonitor(admin, { tab: 'all', q: few.name, page: 1 }));
    const b = await countStatements(() => orderMonitor(admin, { tab: 'all', q: many.name, page: 1 }));
    expect((await orderMonitor(admin, { tab: 'all', q: many.name, page: 1 })).items).toHaveLength(MANY);
    expect(a).toBeGreaterThan(0); // the counter really counts
    expect(b).toBe(a);
  });
});

describe('classified ads browse runs the same number of queries for 2 ads and for 8', () => {
  async function jpeg() {
    const data = await sharp({ create: { width: 900, height: 700, channels: 3, background: { r: 20, g: 90, b: 160 } } }).jpeg().toBuffer();
    return { data, name: 'photo.jpg' };
  }

  /** `n` live ads in an area of their own. One advertiser each: a first ad is reviewed by hand, and live ads are capped. */
  async function adsIn(n: number) {
    const area = `حي العد ${randomUUID().slice(0, 8)}`;
    const [gov] = await db.select({ id: governorates.id }).from(governorates).limit(1);
    const staff = await adminActor((await makeUser({ staff: true, roles: ['OPERATIONS_MANAGER'] })).id);
    for (let i = 0; i < n; i += 1) {
      const u = await makeUser();
      const actor = customerActor(u.id);
      const d = await saveDraft(
        actor,
        {
          section: 'vehicles',
          categorySlug: 'cars-for-sale',
          title: 'تويوتا كورولا 2019 حالة ممتازة',
          description: 'عربية حالة ممتازة، صيانة دورية في التوكيل، معاينة في المكان قبل أي اتفاق. رخصة سارية.',
          pricePiasters: 950_000_00,
          negotiable: true,
          governorateId: gov.id,
          area,
          specs: { brand: 'toyota', model: 'Corolla', year: 2019, mileageKm: 85000, transmission: 'AUTOMATIC', fuel: 'PETROL', condition: 'USED' },
        } as Parameters<typeof saveDraft>[1],
        await Promise.all([jpeg(), jpeg(), jpeg()]),
      );
      await publishListing(actor, d.id);
      await decideListing(staff, d.id, 'PUBLISH');
    }
    return area;
  }

  it('browse by area', async () => {
    const fewArea = await adsIn(FEW);
    const manyArea = await adsIn(MANY);
    const viewer = { userId: null };
    const a = await countStatements(() => browseListings(viewer, { area: fewArea }));
    const b = await countStatements(() => browseListings(viewer, { area: manyArea }));
    expect((await browseListings(viewer, { area: manyArea })).items).toHaveLength(MANY);
    expect(a).toBeGreaterThan(0); // the counter really counts
    expect(b).toBe(a);
  }, 300_000);
});
