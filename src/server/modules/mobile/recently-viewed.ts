import { desc, eq, sql } from 'drizzle-orm';
import { requireUser, type Actor } from '@/server/core/actor';
import { notFound } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { recentlyViewed } from '@/server/db/schema';
import { publicProductCards } from '@/server/modules/catalog/public-read';

/**
 * «شوفتها مؤخراً» for the app: the last 20 products the session user opened, newest first.
 * Recording is an idempotent upsert: re-opening a product bumps it to the top and never duplicates
 * the row. Only publicly visible products can be recorded or listed — a product that is hidden
 * later drops out of the list while staying recorded, and reappears if it becomes visible again
 * (the same rule as the wishlist). Guest history never reaches the server; the app keeps it on-device.
 */
const MAX_ITEMS = 20;

export async function myRecentlyViewed(actor: Actor) {
  const userId = requireUser(actor);
  const rows = await db
    .select({ productId: recentlyViewed.productId })
    .from(recentlyViewed)
    .where(eq(recentlyViewed.userId, userId))
    .orderBy(desc(recentlyViewed.viewedAt))
    .limit(MAX_ITEMS);
  const items = await publicProductCards(rows.map((r) => r.productId));
  return { items, productIds: items.map((p) => p.id) };
}

export async function recordRecentlyViewed(actor: Actor, productId: string) {
  const userId = requireUser(actor);
  const [visible] = await publicProductCards([productId]);
  if (!visible) throw notFound();
  await db.transaction(async (tx) => {
    await tx
      .insert(recentlyViewed)
      .values({ userId, productId })
      .onConflictDoUpdate({ target: [recentlyViewed.userId, recentlyViewed.productId], set: { viewedAt: sql`now()` } });
    // Keep only the newest MAX_ITEMS per user (a single indexed delete of any older rows).
    await tx.execute(sql`
      DELETE FROM recently_viewed
      WHERE user_id = ${userId}
        AND product_id NOT IN (
          SELECT product_id FROM recently_viewed WHERE user_id = ${userId} ORDER BY viewed_at DESC LIMIT ${MAX_ITEMS}
        )
    `);
  });
  return myRecentlyViewed(actor);
}

export async function clearRecentlyViewed(actor: Actor) {
  const userId = requireUser(actor);
  await db.delete(recentlyViewed).where(eq(recentlyViewed.userId, userId));
  return { items: [], productIds: [] };
}
