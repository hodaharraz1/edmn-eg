/**
 * Production-sized LOCAL dataset for the load test (perf/k6-api.js). Runs after `npm run db:seed:demo` on a fresh
 * LOCAL database and refuses anything else (a non-local host, a STAGING or PRODUCTION marker).
 *
 *   DATABASE_URL=postgresql://…@127.0.0.1:5432/edmn_perf NODE_ENV=development npx tsx perf/seed-scale.ts
 *
 *   PERF_PRODUCTS   live products in the catalog after the run (default 20000): the demo's live listings are copied
 *                   with new ids, slugs and SKUs, so search and browse run over a production-sized table
 *   PERF_CUSTOMERS  extra customer accounts for the login scenario (default 500): perf<n>@demo.edmn.local, the demo
 *                   password
 *   PERF_BUYERS     of those, how many are checkout-ready (default 60): identity submitted and approved through the
 *                   real identity flow, a default address, and one unit of the test variant in the cart (the demo
 *                   variant with the most stock, which is fewer units than buyers on purpose)
 *
 * Prints the fixture variables perf/k6-api.js reads (TEST_VARIANT_ID, TEST_PRODUCT_SLUG, TEST_EXPECTED_TOTAL) and
 * writes the buyers (email + address id) to PERF_BUYERS_FILE for TEST_BUYERS_FILE. No secret is printed.
 */
import '../scripts/_env';
import { randomUUID } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { and, eq, sql } from 'drizzle-orm';
import { closeDb, getDb } from '../src/server/db/client';
import { assertNotProductionDatabase, databaseEnvironment } from '../src/server/db/environment';
import { addresses, productVariants, products, users } from '../src/server/db/schema';

const num = (name: string, fallback: number) => {
  const raw = process.env[name];
  const n = raw === undefined || raw.trim() === '' ? NaN : Number(raw);
  return Number.isInteger(n) && n >= 0 ? n : fallback;
};

async function columnsOf(db: ReturnType<typeof getDb>, table: string): Promise<string[]> {
  const r = await db.execute<{ column_name: string }>(sql`
    select column_name from information_schema.columns
     where table_schema = 'public' and table_name = ${table} and is_generated = 'NEVER' and identity_generation is null
     order by ordinal_position`);
  return r.rows.map((x) => x.column_name);
}

async function main() {
  const url = process.env.DATABASE_URL ?? '';
  if (!/@(localhost|127\.0\.0\.1)[:/]/.test(url)) throw new Error('perf/seed-scale: refused, DATABASE_URL must be a local database');
  const db = getDb();
  await assertNotProductionDatabase(db, 'seed a load-test dataset');
  const marker = await databaseEnvironment(db);
  if (marker === 'STAGING' || marker === 'PRODUCTION') throw new Error(`perf/seed-scale: refused, the database is marked ${marker}`);

  const wantProducts = num('PERF_PRODUCTS', 20000);
  const wantCustomers = num('PERF_CUSTOMERS', 500);
  const wantBuyers = Math.min(num('PERF_BUYERS', 60), wantCustomers);

  // ── Catalog: copy the live demo listings until the catalog holds wantProducts live products.
  const live = await db.select({ id: products.id }).from(products).where(eq(products.status, 'LIVE'));
  if (!live.length) throw new Error('perf/seed-scale: no LIVE products, run the demo seed first');
  const pCols = (await columnsOf(db, 'products')).filter((c) => c !== 'id' && c !== 'slug');
  // `reserved` is not copied: it mirrors the source's ACTIVE inventory_reservations, which belong to the source variant.
  // A copy starts with nothing reserved, or the RESERVATION_DRIFT invariant (and the restore drill) flags every copy.
  const vCols = (await columnsOf(db, 'product_variants')).filter((c) => !['id', 'product_id', 'sku', 'reserved'].includes(c));
  const iCols = (await columnsOf(db, 'product_images')).filter((c) => c !== 'id' && c !== 'product_id');
  const aCols = (await columnsOf(db, 'product_attribute_values')).filter((c) => c !== 'id' && c !== 'product_id');
  const list = (cols: string[]) => sql.raw(cols.map((c) => `"${c}"`).join(', '));
  const src = (cols: string[]) => sql.raw(cols.map((c) => `s."${c}"`).join(', '));
  const copies = Math.max(0, Math.ceil((wantProducts - live.length) / live.length));
  for (let n = 1; n <= copies; n++) {
    await db.transaction(async (tx) => {
      await tx.execute(sql`create temp table if not exists perf_map (old_id uuid, new_id uuid) on commit drop`);
      await tx.execute(sql`insert into perf_map select id, gen_random_uuid() from products where status = 'LIVE' and slug not like '%-perf-%'`);
      await tx.execute(sql`insert into products (id, slug, ${list(pCols)})
        select m.new_id, s.slug || '-perf-' || ${String(n)}, ${src(pCols)} from products s join perf_map m on m.old_id = s.id`);
      await tx.execute(sql`insert into product_variants (product_id, sku, reserved, ${list(vCols)})
        select m.new_id, s.sku || '-P' || ${String(n)}, 0, ${src(vCols)} from product_variants s join perf_map m on m.old_id = s.product_id`);
      if (iCols.length) await tx.execute(sql`insert into product_images (product_id, ${list(iCols)})
        select m.new_id, ${src(iCols)} from product_images s join perf_map m on m.old_id = s.product_id`);
      if (aCols.length) await tx.execute(sql`insert into product_attribute_values (product_id, ${list(aCols)})
        select m.new_id, ${src(aCols)} from product_attribute_values s join perf_map m on m.old_id = s.product_id`);
    });
  }
  await db.execute(sql`analyze products; analyze product_variants; analyze product_images`);

  // ── Customers: login accounts that share the demo customer's password hash.
  const [template] = await db.select().from(users).where(eq(users.email, 'ahmed@demo.edmn.local'));
  if (!template) throw new Error('perf/seed-scale: demo customer missing, run the demo seed first');
  const rows = Array.from({ length: wantCustomers }, (_, i) => ({
    email: `perf${i + 1}@demo.edmn.local`,
    fullName: `عميل اختبار الحمل ${i + 1}`,
    phone: `+2011${String(20000000 + i).padStart(8, '0')}`,
    passwordHash: template.passwordHash,
    passwordChangedAt: template.passwordChangedAt,
    emailVerifiedAt: new Date(),
    phoneVerifiedAt: new Date(),
  }));
  for (let i = 0; i < rows.length; i += 500) await db.insert(users).values(rows.slice(i, i + 500)).onConflictDoNothing();

  // ── Buyers: the real identity flow, an address, and the test variant in the cart.
  const { customerActor, adminActor } = await import('../src/server/auth/actors');
  const { submitIdentity, reviewIdentity, identityStatus } = await import('../src/server/modules/identity/service');
  const { addToCart, cartLines } = await import('../src/server/modules/commerce/cart');
  const { priceLines } = await import('../src/server/modules/commerce/pricing');
  const { demoDocument } = await import('../src/server/db/seed/demo-images');
  const [reviewer] = await db.select().from(users).where(eq(users.email, 'catalog@edmn.local'));
  const reviewerActor = await adminActor(reviewer.id, { stepUpAt: new Date() });
  const [variant] = await db
    .select({ id: productVariants.id, slug: products.slug })
    .from(productVariants)
    .innerJoin(products, eq(products.id, productVariants.productId))
    .where(and(eq(products.status, 'LIVE'), eq(products.condition, 'NEW'), eq(productVariants.isActive, true), sql`${products.slug} not like '%-perf-%'`))
    .orderBy(sql`${productVariants.stockOnHand} desc`)
    .limit(1);
  // The demo variant with the most stock. Fewer units than buyers is the point: the checkout scenario races every
  // buyer for it, and the stock must never be oversold.
  if (!variant) throw new Error('perf/seed-scale: no live demo variant');
  const front = await demoDocument('NATIONAL_ID_FRONT');
  const back = await demoDocument('NATIONAL_ID_BACK');
  const buyers: { email: string; addressId: string }[] = [];
  let expectedTotal = 0;
  for (let i = 0; i < wantBuyers; i++) {
    const [u] = await db.select().from(users).where(eq(users.email, `perf${i + 1}@demo.edmn.local`));
    if ((await identityStatus(db, u.id)) !== 'APPROVED') {
      const nationalId = `2990101${String(1000000 + i).slice(-7)}`;
      const r = await submitIdentity(customerActor(u.id), { legalName: `${u.fullName} محمد علي`, nationalId }, { front: { data: front, name: 'front.png' }, back: { data: back, name: 'back.png' } });
      await reviewIdentity(reviewerActor, r.id, 'APPROVE');
    }
    let [a] = await db.select().from(addresses).where(eq(addresses.userId, u.id));
    if (!a) [a] = await db.insert(addresses).values({ userId: u.id, label: 'المنزل', recipientName: u.fullName, phone: u.phone!, governorateId: 1, city: 'مدينة نصر', street: 'شارع عباس العقاد', building: String(10 + (i % 80)), floor: '2', apartment: '4', isDefault: true }).returning();
    const lines = await cartLines(db, { userId: u.id });
    if (!lines.some((l) => l.variantId === variant.id)) await addToCart({ userId: u.id }, variant.id, 1);
    if (!expectedTotal) {
      const priced = await priceLines(db, [{ variantId: variant.id, quantity: 1 }], a.governorateId);
      expectedTotal = priced.grandTotal;
    }
    buyers.push({ email: u.email!, addressId: a.id });
  }

  const [{ n: liveCount }] = (await db.execute<{ n: number }>(sql`select count(*)::int n from products where status = 'LIVE'`)).rows;
  const out = process.env.PERF_BUYERS_FILE ?? 'perf-buyers.json';
  writeFileSync(out, JSON.stringify(buyers));
  console.log(JSON.stringify({ liveProducts: liveCount, customers: wantCustomers, buyers: buyers.length, buyersFile: out, run: randomUUID().slice(0, 8) }));
  console.log(`export TEST_VARIANT_ID=${variant.id}`);
  console.log(`export TEST_PRODUCT_SLUG=${variant.slug}`);
  console.log(`export TEST_EXPECTED_TOTAL=${expectedTotal}`);
  await closeDb();
}

main().catch(async (e) => {
  console.error('✗ perf/seed-scale failed', e);
  await closeDb();
  process.exit(1);
});
