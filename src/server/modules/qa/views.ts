import { sql } from 'drizzle-orm';
import { createHash } from 'node:crypto';
import { eq } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { products, productViewDaily, sellers } from '@/server/db/schema';
import { logger } from '@/server/core/logger';

/**
 * PKG-QA-SELLERSTATS-01: product page view counting (owner spec).
 *  - Aggregate only: the daily counter is the ONLY thing ever persisted. Nothing about visitors is stored.
 *  - One view per device per product per 30 minutes. The device key lives ONLY in this in-memory map —
 *    it is hashed, rotated with a daily salt, and never written to the database or logs.
 *  - Views by the seller of the product never count.
 *  - Counting never slows the product page: this module keeps an in-memory buffer and the
 *    `qa.flush_product_views` job (every minute) writes the deltas in one upsert per product/day.
 */

const DEDUPE_WINDOW_MS = 30 * 60_000;
const MAX_BUFFER_PRODUCTS = 50_000;

/** deviceHash → last counted epoch ms. Pruned with every flush. */
const recent = new Map<string, number>();
/** productId → pending view count since the last flush. */
const pending = new Map<string, number>();

function dailySalt(day = new Date()): string {
  // A per-process random salt that rotates daily: hashes can never be correlated across days or restarts.
  const key = day.toISOString().slice(0, 10);
  if (saltCache.key !== key) {
    saltCache.key = key;
    saltCache.value = createHash('sha256').update(`${key}:${Math.random()}:${process.pid}`).digest('hex');
  }
  return saltCache.value;
}
const saltCache = { key: '', value: '' };

function deviceHash(productId: string, deviceKey: string): string {
  return createHash('sha256').update(`${dailySalt()}:${deviceKey}:${productId}`).digest('hex');
}

/**
 * Record one product page open. Synchronous, no I/O. `deviceKey` is the app installation id or the
 * web anonymous-view cookie; `viewerSellerId` is set when the viewer owns the product's store.
 */
export function recordProductView(productId: string, opts: { deviceKey: string; viewerSellerId?: string | null; productSellerId: string }): void {
  if (opts.viewerSellerId && opts.viewerSellerId === opts.productSellerId) return; // seller views never count
  const h = deviceHash(productId, opts.deviceKey);
  const now = Date.now();
  const last = recent.get(h);
  if (last && now - last < DEDUPE_WINDOW_MS) return;
  recent.set(h, now);
  if (pending.size >= MAX_BUFFER_PRODUCTS && !pending.has(productId)) return; // never grow without bound; drop the excess
  pending.set(productId, (pending.get(productId) ?? 0) + 1);
}

/** Flush buffered views into product_view_daily. Called by the qa.flush_product_views scheduled job. */
export async function flushProductViews(): Promise<{ flushed: number }> {
  if (!pending.size) {
    pruneRecent();
    return { flushed: 0 };
  }
  const batch = new Map(pending);
  pending.clear();
  pruneRecent();
  const day = new Date().toISOString().slice(0, 10);
  await db.transaction(async (tx) => {
    for (const [productId, n] of batch) {
      await tx
        .insert(productViewDaily)
        .values({ productId, day, views: n })
        .onConflictDoUpdate({ target: [productViewDaily.productId, productViewDaily.day], set: { views: sql`${productViewDaily.views} + ${n}` } });
    }
  });
  logger.info('qa.views_flushed', { products: batch.size, views: [...batch.values()].reduce((a, b) => a + b, 0) });
  return { flushed: batch.size };
}

function pruneRecent(): void {
  const cutoff = Date.now() - DEDUPE_WINDOW_MS;
  for (const [k, at] of recent) if (at < cutoff) recent.delete(k);
}

/** Sum of views for one product in [fromDay, toDay] (inclusive, ISO days). */
export async function productViewsBetween(productId: string, fromDay: string, toDay: string): Promise<number> {
  const [{ n }] = await db
    .select({ n: sql<number>`coalesce(sum(${productViewDaily.views}), 0)::int` })
    .from(productViewDaily)
    .where(sql`${productViewDaily.productId} = ${productId} and ${productViewDaily.day} between ${fromDay} and ${toDay}`);
  return n;
}

/** Sum of views across a seller's products in [fromDay, toDay]. */
export async function sellerViewsBetween(sellerId: string, fromDay: string, toDay: string): Promise<number> {
  const [{ n }] = await db
    .select({ n: sql<number>`coalesce(sum(${productViewDaily.views}), 0)::int` })
    .from(productViewDaily)
    .innerJoin(products, eq(productViewDaily.productId, products.id))
    .where(sql`${products.sellerId} = ${sellerId} and ${productViewDaily.day} between ${fromDay} and ${toDay}`);
  return n;
}

/** Resolve the seller that owns a product (for the self-view exclusion). */
export async function productSellerId(productId: string): Promise<string | null> {
  const [p] = await db.select({ sellerId: products.sellerId }).from(products).where(eq(products.id, productId));
  return p?.sellerId ?? null;
}

/** Seller id owned by a user, if any (cheap lookup for the self-view exclusion). */
export async function sellerIdOfUser(userId: string | null): Promise<string | null> {
  if (!userId) return null;
  const [s] = await db.select({ id: sellers.id }).from(sellers).where(eq(sellers.ownerUserId, userId));
  return s?.id ?? null;
}
