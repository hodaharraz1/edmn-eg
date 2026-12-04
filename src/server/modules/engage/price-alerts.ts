import { and, count, eq, gt, inArray, isNotNull, lte, sql } from 'drizzle-orm';
import { requireUser, type Actor } from '@/server/core/actor';
import { notFound, validation } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { notifications, priceAlerts, type PriceAlertKind } from '@/server/db/schema';
import { publicProductCards } from '@/server/modules/catalog/public-read';
import { notify } from '@/server/modules/notifications/notify';
import { formatEGP } from '@/lib/format';

/**
 * PKG-ENGAGE-01 — «نبّهني لو السعر نزل» / «نبّهني لما يرجع».
 * Money-free: it only reads the public price and stock and sends a notification. A drop is ≥ 5% under the baseline
 * (the price when the alert was set, or when it last fired). Limits (server-enforced, not UI hints):
 *   1 notification per product per 24 h, 10 per customer per 24 h, 50 active alerts per customer, 90 days to expiry.
 */
export const DROP_PERCENT = 5;
export const PRODUCT_COOLDOWN_MS = 24 * 3600_000;
export const CUSTOMER_DAILY_CAP = 10;
export const MAX_ACTIVE_ALERTS = 50;
export const ALERT_TTL_DAYS = 90;
const ALERT_EVENTS = ['PRICE_DROP_ALERT', 'BACK_IN_STOCK_ALERT'];

export async function setPriceAlert(actor: Actor, productId: string, kind: PriceAlertKind, now = new Date()) {
  const userId = requireUser(actor);
  const [card] = await publicProductCards([productId]);
  if (!card) throw notFound();
  if (kind === 'BACK_IN_STOCK' && card.inStock) throw validation('المنتج متاح دلوقتي');
  if (kind === 'PRICE_DROP' && card.minPricePiastres == null) throw validation('مفيش سعر للمنتج دلوقتي');
  const expiresAt = new Date(now.getTime() + ALERT_TTL_DAYS * 86400_000);
  await db.transaction(async (tx) => {
    // Serialize one user's alert changes so the active-alert cap cannot be raced past.
    await tx.execute(sql`select pg_advisory_xact_lock(hashtextextended(${'price-alerts:' + userId}, 0))`);
    const [{ n }] = await tx.select({ n: count() }).from(priceAlerts).where(and(eq(priceAlerts.userId, userId), eq(priceAlerts.status, 'ACTIVE')));
    const [existing] = await tx.select({ id: priceAlerts.id }).from(priceAlerts).where(and(eq(priceAlerts.userId, userId), eq(priceAlerts.productId, productId), eq(priceAlerts.kind, kind), eq(priceAlerts.status, 'ACTIVE')));
    if (existing) return; // idempotent
    if (n >= MAX_ACTIVE_ALERTS) throw validation('وصلت للحد الأقصى من التنبيهات. الغي تنبيه قديم الأول');
    await tx.insert(priceAlerts).values({ userId, productId, kind, baselinePrice: kind === 'PRICE_DROP' ? card.minPricePiastres : null, expiresAt });
  });
  return myPriceAlerts(actor, productId);
}

export async function cancelPriceAlert(actor: Actor, productId: string, kind: PriceAlertKind, now = new Date()) {
  const userId = requireUser(actor);
  await db
    .update(priceAlerts)
    .set({ status: 'CANCELLED', endedAt: now })
    .where(and(eq(priceAlerts.userId, userId), eq(priceAlerts.productId, productId), eq(priceAlerts.kind, kind), eq(priceAlerts.status, 'ACTIVE')));
  return myPriceAlerts(actor, productId);
}

/** Active alerts of the session user (optionally for one product). */
export async function myPriceAlerts(actor: Actor, productId?: string) {
  const userId = requireUser(actor);
  const rows = await db
    .select({ productId: priceAlerts.productId, kind: priceAlerts.kind, baselinePrice: priceAlerts.baselinePrice, expiresAt: priceAlerts.expiresAt })
    .from(priceAlerts)
    .where(and(eq(priceAlerts.userId, userId), eq(priceAlerts.status, 'ACTIVE'), productId ? eq(priceAlerts.productId, productId) : undefined))
    .limit(200);
  return { items: rows.map((r) => ({ productId: r.productId, kind: r.kind as PriceAlertKind, baselinePricePiastres: r.baselinePrice, expiresAt: r.expiresAt.toISOString() })) };
}

export function isPriceDrop(baseline: number, current: number): boolean {
  return baseline > 0 && current * 100 <= baseline * (100 - DROP_PERCENT);
}

/**
 * Hourly job. Idempotent: an alert that fired is stamped (last_notified_at) in the same transaction as its
 * notification, so a retry or a second worker cannot send it twice.
 */
export async function runPriceAlerts(now = new Date()): Promise<{ expired: number; sent: number; skipped: number }> {
  const expired = await db
    .update(priceAlerts)
    .set({ status: 'EXPIRED', endedAt: now })
    .where(and(eq(priceAlerts.status, 'ACTIVE'), lte(priceAlerts.expiresAt, now)))
    .returning({ id: priceAlerts.id });

  const active = await db.select().from(priceAlerts).where(eq(priceAlerts.status, 'ACTIVE')).limit(5000);
  const productIds = [...new Set(active.map((a) => a.productId))];
  const cards = new Map<string, Awaited<ReturnType<typeof publicProductCards>>[number]>();
  for (let i = 0; i < productIds.length; i += 200) for (const c of await publicProductCards(productIds.slice(i, i + 200))) cards.set(c.id, c);

  const dayAgo = new Date(now.getTime() - 24 * 3600_000);
  let sent = 0;
  let skipped = 0;
  for (const a of active) {
    const card = cards.get(a.productId);
    if (!card) continue; // not publicly visible now: keep waiting (it expires on its own)
    let fire = false;
    if (a.kind === 'PRICE_DROP') fire = card.minPricePiastres != null && a.baselinePrice != null && isPriceDrop(a.baselinePrice, card.minPricePiastres);
    else fire = card.inStock;
    if (!fire) {
      // A price that rose resets the baseline upward, so the next drop is measured from the higher price.
      if (a.kind === 'PRICE_DROP' && card.minPricePiastres != null && a.baselinePrice != null && card.minPricePiastres > a.baselinePrice) {
        await db.update(priceAlerts).set({ baselinePrice: card.minPricePiastres }).where(eq(priceAlerts.id, a.id));
      }
      continue;
    }
    // Cooldown: one notification per product per 24 h (across both kinds), counted from the stamps.
    if (a.lastNotifiedAt && a.lastNotifiedAt > dayAgo) { skipped++; continue; }
    const [recentSameProduct] = await db
      .select({ id: priceAlerts.id })
      .from(priceAlerts)
      .where(and(eq(priceAlerts.userId, a.userId), eq(priceAlerts.productId, a.productId), isNotNull(priceAlerts.lastNotifiedAt), gt(priceAlerts.lastNotifiedAt, dayAgo)))
      .limit(1);
    if (recentSameProduct) { skipped++; continue; }

    const ok = await db.transaction(async (tx) => {
      await tx.execute(sql`select pg_advisory_xact_lock(hashtextextended(${'price-alerts:' + a.userId}, 0))`);
      const [cur] = await tx.select({ status: priceAlerts.status, last: priceAlerts.lastNotifiedAt }).from(priceAlerts).where(eq(priceAlerts.id, a.id)).for('update');
      if (!cur || cur.status !== 'ACTIVE' || (cur.last && cur.last > dayAgo)) return false;
      const [{ n }] = await tx
        .select({ n: count() })
        .from(notifications)
        .where(and(eq(notifications.userId, a.userId), inArray(notifications.event, ALERT_EVENTS), gt(notifications.createdAt, dayAgo)));
      if (n >= CUSTOMER_DAILY_CAP) return false;
      if (a.kind === 'PRICE_DROP') {
        await tx.update(priceAlerts).set({ lastNotifiedAt: now, baselinePrice: card.minPricePiastres }).where(eq(priceAlerts.id, a.id));
        await notify(tx, {
          event: 'PRICE_DROP_ALERT',
          userIds: [a.userId],
          vars: { product: card.titleAr, price: formatEGP(card.minPricePiastres!), was: formatEGP(a.baselinePrice!) },
          link: `/product/${card.slug}`,
          dedupeKey: `alert:${a.id}:${now.toISOString().slice(0, 13)}`,
        });
      } else {
        await tx.update(priceAlerts).set({ status: 'TRIGGERED', lastNotifiedAt: now, endedAt: now }).where(eq(priceAlerts.id, a.id));
        await notify(tx, {
          event: 'BACK_IN_STOCK_ALERT',
          userIds: [a.userId],
          vars: { product: card.titleAr },
          link: `/product/${card.slug}`,
          dedupeKey: `alert:${a.id}`,
        });
      }
      return true;
    });
    if (ok) sent++; else skipped++;
  }
  return { expired: expired.length, sent, skipped };
}
