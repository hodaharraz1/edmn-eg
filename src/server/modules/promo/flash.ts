import { and, eq, gt, inArray, lte, sql } from 'drizzle-orm';
import { z } from 'zod';
import { audit } from '@/server/audit/audit';
import { requirePermission, requireUser, type Actor } from '@/server/core/actor';
import { DomainError, forbidden, notFound, validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import { auditLogs, flashDeals, products, productVariants, sellers, stores } from '@/server/db/schema';
import type { FlashDealStatus } from '@/server/db/schema';
export { FLASH_DEAL_STATUSES } from '@/server/db/schema/promo';
import { notify } from '@/server/modules/notifications/notify';

/**
 * PKG-PROMO-01: flash deals («عروض اليوم»).
 * Seller submits a product (all variants) or one variant; staff approve. The deal price must be
 * below the product's lowest price of the last 30 days (audit trail of product.price_changed +
 * the current price), snapshotted at submission, so an inflated-then-discounted price can never
 * pass. Deal quantity is consumed INSIDE the order transaction with a conditional update that
 * cannot oversell; when the quantity or the window ends the listing returns to its normal price.
 */

/** A deal is live for buyers while ACTIVE and inside its window; expiry is derived at read time. */
export function flashEffectiveStatus(d: { status: string; startsAt: Date; endsAt: Date }, now = new Date()) {
  if (d.status !== 'ACTIVE') return d.status;
  if (now < d.startsAt) return 'ACTIVE' as const; // approved but not started yet
  if (now >= d.endsAt) return 'ENDED';
  return 'ACTIVE';
}

export interface ActiveFlashDeal {
  id: string;
  productId: string;
  variantId: string | null;
  dealPricePiastres: number;
  /** quantityTotal - quantitySold at read time (indicative; the order tx re-checks under lock). */
  remainingQty: number;
  endsAt: Date;
}

/** Variant-level deal wins over a product-level one. Only deals with remaining quantity. */
export async function activeDealsForVariants(conn: DbOrTx, variantIds: string[], now = new Date()): Promise<Map<string, ActiveFlashDeal>> {
  const map = new Map<string, ActiveFlashDeal>();
  if (!variantIds.length) return map;
  const rows = await conn
    .select({
      id: flashDeals.id,
      productId: flashDeals.productId,
      variantId: flashDeals.variantId,
      dealPricePiastres: flashDeals.dealPricePiastres,
      remaining: sql<number>`${flashDeals.quantityTotal} - ${flashDeals.quantitySold}`,
      endsAt: flashDeals.endsAt,
      variantPk: productVariants.id,
    })
    .from(flashDeals)
    .innerJoin(productVariants, and(eq(productVariants.productId, flashDeals.productId), inArray(productVariants.id, variantIds)))
    .where(
      and(
        eq(flashDeals.status, 'ACTIVE'),
        lte(flashDeals.startsAt, now),
        gt(flashDeals.endsAt, now),
        sql`${flashDeals.quantitySold} < ${flashDeals.quantityTotal}`,
        sql`(${flashDeals.variantId} is null or ${flashDeals.variantId} = ${productVariants.id})`,
      ),
    );
  for (const r of rows) {
    const cur = map.get(r.variantPk);
    const cand: ActiveFlashDeal = { id: r.id, productId: r.productId, variantId: r.variantId, dealPricePiastres: r.dealPricePiastres, remainingQty: Number(r.remaining), endsAt: r.endsAt };
    // A variant-specific deal beats a product-wide one; between equals, the cheaper price wins.
    if (!cur || (cand.variantId && !cur.variantId) || cand.dealPricePiastres < cur.dealPricePiastres) map.set(r.variantPk, cand);
  }
  return map;
}

/**
 * Consume deal quantity inside the order transaction. Conditional update: cannot oversell and
 * cannot consume an ended/expired deal. Returns false when the deal can no longer cover the
 * quantity — the caller aborts the checkout with a re-confirm conflict (never a silent reprice).
 */
export async function consumeFlashQuantity(tx: DbOrTx, dealId: string, qty: number, now = new Date()): Promise<boolean> {
  const res = await tx.execute(sql`
    update flash_deals
       set quantity_sold = quantity_sold + ${qty},
           status = case when quantity_sold + ${qty} >= quantity_total then 'ENDED' else status end,
           updated_at = now()
     where id = ${dealId}
       and status = 'ACTIVE'
       and starts_at <= ${now} and ends_at > ${now}
       and quantity_sold + ${qty} <= quantity_total
     returning id`);
  return res.rows.length === 1;
}

/** Lowest price (piastres) the variant had over the last 30 days: current price + audit trail. */
export async function baselineMinPrice(conn: DbOrTx, variantId: string, now = new Date()): Promise<number> {
  const [v] = await conn.select({ price: productVariants.price }).from(productVariants).where(eq(productVariants.id, variantId));
  if (!v) throw notFound('المنتج');
  const since = new Date(now.getTime() - 30 * 86400_000);
  const changes = await conn
    .select({ oldValues: auditLogs.oldValues, newValues: auditLogs.newValues })
    .from(auditLogs)
    .where(and(eq(auditLogs.action, 'product.price_changed'), eq(auditLogs.entityType, 'product_variant'), eq(auditLogs.entityId, variantId), gt(auditLogs.createdAt, since)));
  let min = v.price;
  for (const c of changes) {
    for (const bag of [c.oldValues, c.newValues]) {
      const p = (bag as { price?: unknown } | null)?.price;
      if (typeof p === 'number' && p > 0 && p < min) min = p;
    }
  }
  return min;
}

export const flashSubmitSchema = z.object({
  productId: z.string().uuid(),
  variantId: z.string().uuid().nullish(),
  dealPricePiastres: z.number().int().min(1, 'سعر العرض لازم يكون أكبر من صفر'),
  quantityTotal: z.number().int().min(1, 'كمية العرض لازم تكون قطعة واحدة على الأقل').max(100_000),
  startsAt: z.coerce.date(),
  endsAt: z.coerce.date(),
});

/** Seller submits a product/variant for a flash deal. PENDING_APPROVAL until staff accept. */
export async function submitFlashDeal(actor: Actor, input: z.input<typeof flashSubmitSchema>) {
  const sellerId = requireUser(actor);
  const d = flashSubmitSchema.parse(input);
  if (d.endsAt <= d.startsAt) throw validation('وقت نهاية العرض لازم يكون بعد بدايته');
  return db.transaction(async (tx) => {
    const [row] = await tx
      .select({ product: products, sellerOwner: sellers.ownerUserId, sellerStatus: sellers.status })
      .from(products)
      .innerJoin(sellers, eq(sellers.id, products.sellerId))
      .where(eq(products.id, d.productId));
    if (!row || row.product.status !== 'LIVE') throw notFound('المنتج');
    const own = await tx.execute(sql`select 1 from sellers s left join seller_members m on m.seller_id = s.id and m.user_id = ${sellerId} and m.is_active
      where s.id = ${row.product.sellerId} and (s.owner_user_id = ${sellerId} or m.user_id is not null) limit 1`);
    if (!own.rows.length) throw forbidden('المنتج ده مش بتاع متجرك');
    let variantIds: string[];
    if (d.variantId) {
      const [v] = await tx.select({ id: productVariants.id }).from(productVariants).where(and(eq(productVariants.id, d.variantId), eq(productVariants.productId, d.productId)));
      if (!v) throw validation('النسخة دي مش تبع المنتج ده');
      variantIds = [v.id];
    } else {
      variantIds = (await tx.select({ id: productVariants.id }).from(productVariants).where(eq(productVariants.productId, d.productId))).map((x) => x.id);
      if (!variantIds.length) throw validation('المنتج ده مالوش نسخ متاحة');
    }
    // The 30-day floor is per variant; a product-wide deal must beat EVERY variant's floor.
    let baseline = Infinity;
    for (const vid of variantIds) baseline = Math.min(baseline, await baselineMinPrice(tx, vid));
    if (d.dealPricePiastres >= baseline) {
      throw validation(`سعر العرض لازم يكون أقل من أقل سعر للمنتج خلال آخر 30 يوم`);
    }
    const [deal] = await tx
      .insert(flashDeals)
      .values({
        productId: d.productId,
        variantId: d.variantId ?? null,
        dealPricePiastres: d.dealPricePiastres,
        quantityTotal: d.quantityTotal,
        startsAt: d.startsAt,
        endsAt: d.endsAt,
        status: 'PENDING_APPROVAL',
        baselineMinPricePiastres: baseline,
        submittedBy: sellerId,
      })
      .returning();
    await audit(tx, actor, { action: 'flash_deal.submitted', entityType: 'flash_deal', entityId: deal.id, newValues: { productId: d.productId, variantId: d.variantId ?? null, dealPricePiastres: d.dealPricePiastres, quantityTotal: d.quantityTotal, baseline } });
    return deal;
  });
}

/** Staff approve or reject a submitted flash deal (maker/checker: approver ≠ submitter is N/A here — the submitter is the seller). */
export async function reviewFlashDeal(actor: Actor, dealId: string, decision: 'APPROVE' | 'REJECT', note?: string) {
  const adminId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [deal] = await tx.select().from(flashDeals).where(eq(flashDeals.id, dealId)).for('update');
    if (!deal) throw notFound('العرض');
    if (deal.status !== 'PENDING_APPROVAL') throw new DomainError('INVALID_STATE', 'العرض ده اتقرر قبل كده');
    const approving = decision === 'APPROVE';
    if (approving) {
      // Re-check the 30-day floor at approval time: a price cut after submission must not strand a fake deal.
      const variantIds = deal.variantId
        ? [deal.variantId]
        : (await tx.select({ id: productVariants.id }).from(productVariants).where(eq(productVariants.productId, deal.productId))).map((x) => x.id);
      let baseline = Infinity;
      for (const vid of variantIds) baseline = Math.min(baseline, await baselineMinPrice(tx, vid));
      if (deal.dealPricePiastres >= baseline) {
        await tx.update(flashDeals).set({ status: 'REJECTED', decisionNote: 'سعر العرض لم يعد أقل من أقل سعر خلال 30 يوم', updatedAt: new Date() }).where(eq(flashDeals.id, deal.id));
        throw new DomainError('INVALID_STATE', 'سعر المنتج اتخفض بعد التقديم — العرض مرفوض تلقائيًا');
      }
    }
    const [updated] = await tx
      .update(flashDeals)
      .set({ status: approving ? 'ACTIVE' : 'REJECTED', approvedBy: adminId, approvedAt: new Date(), decisionNote: note ?? null, updatedAt: new Date() })
      .where(eq(flashDeals.id, deal.id))
      .returning();
    await audit(tx, actor, { action: approving ? 'flash_deal.approved' : 'flash_deal.rejected', entityType: 'flash_deal', entityId: deal.id, reason: note });
    const [product] = await tx.select({ titleAr: products.titleAr, sellerId: products.sellerId }).from(products).where(eq(products.id, deal.productId));
    const [seller] = await tx.select({ ownerUserId: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, product?.sellerId ?? ''));
    if (seller) {
      await notify(tx, {
        event: 'FLASH_DEAL_REVIEWED',
        userIds: [seller.ownerUserId],
        vars: { product: product?.titleAr ?? '', result: approving ? 'اتقبل' : 'اترفض' },
        link: '/seller/promotions',
        dedupeKey: `flash:${deal.id}:reviewed`,
      });
    }
    return updated;
  });
}

/** Live deals for the home «عروض اليوم» section: empty when nothing is running (never fake content). */
export async function liveFlashDeals(conn: DbOrTx, limit = 20, now = new Date()) {
  return conn
    .select({
      id: flashDeals.id,
      productId: flashDeals.productId,
      variantId: flashDeals.variantId,
      dealPricePiastres: flashDeals.dealPricePiastres,
      quantityTotal: flashDeals.quantityTotal,
      quantitySold: flashDeals.quantitySold,
      endsAt: flashDeals.endsAt,
      titleAr: products.titleAr,
      slug: products.slug,
      imageKey: sql<string | null>`(select f.storage_key from product_images pi join files f on f.id = pi.file_id where pi.product_id = ${products.id} order by pi.sort_order limit 1)`,
      price: sql<number>`coalesce((select min(pv.price) from product_variants pv where pv.product_id = ${products.id} and pv.is_active), 0)`,
    })
    .from(flashDeals)
    .innerJoin(products, and(eq(products.id, flashDeals.productId), eq(products.status, 'LIVE')))
    .where(and(eq(flashDeals.status, 'ACTIVE'), lte(flashDeals.startsAt, now), gt(flashDeals.endsAt, now), sql`${flashDeals.quantitySold} < ${flashDeals.quantityTotal}`))
    .orderBy(flashDeals.endsAt)
    .limit(limit);
}

/** Public home rail (API routes may not touch db directly). */
export async function liveFlashDealsPublic(limit = 20) {
  return liveFlashDeals(db, limit);
}

/** Seller's own flash submissions (mobile Seller Center), newest first. */
export async function sellerOwnFlashDeals(actor: Actor, limit = 50) {
  const userId = requireUser(actor);
  return db
    .select({
      id: flashDeals.id,
      status: flashDeals.status,
      dealPricePiastres: flashDeals.dealPricePiastres,
      quantityTotal: flashDeals.quantityTotal,
      quantitySold: flashDeals.quantitySold,
      startsAt: flashDeals.startsAt,
      endsAt: flashDeals.endsAt,
      decisionNote: flashDeals.decisionNote,
      productId: products.id,
      productTitleAr: products.titleAr,
      productSlug: products.slug,
    })
    .from(flashDeals)
    .innerJoin(products, eq(products.id, flashDeals.productId))
    .innerJoin(sellers, eq(sellers.id, products.sellerId))
    .where(and(sql`${sellers.ownerUserId} = ${userId} or exists (select 1 from seller_members m where m.seller_id = ${sellers.id} and m.user_id = ${userId} and m.is_active)`))
    .orderBy(sql`${flashDeals.createdAt} desc`)
    .limit(limit);
}

/** Admin (web console + admin app): flash deal queue with product/store context. promo.manage only. */
export async function adminFlashDealQueue(actor: Actor, opts: { status?: FlashDealStatus; limit?: number } = {}) {
  requirePermission(actor, 'promo.manage');
  const rows = await db
    .select({
      id: flashDeals.id,
      status: flashDeals.status,
      dealPricePiastres: flashDeals.dealPricePiastres,
      baselineMinPricePiastres: flashDeals.baselineMinPricePiastres,
      quantityTotal: flashDeals.quantityTotal,
      quantitySold: flashDeals.quantitySold,
      startsAt: flashDeals.startsAt,
      endsAt: flashDeals.endsAt,
      decisionNote: flashDeals.decisionNote,
      createdAt: flashDeals.createdAt,
      productId: products.id,
      productTitleAr: products.titleAr,
      productSlug: products.slug,
      storeName: stores.name,
    })
    .from(flashDeals)
    .innerJoin(products, eq(products.id, flashDeals.productId))
    .innerJoin(stores, eq(stores.sellerId, products.sellerId))
    .where(opts.status ? eq(flashDeals.status, opts.status) : undefined)
    .orderBy(sql`${flashDeals.createdAt} desc`)
    .limit(Math.min(100, opts.limit ?? 50));
  return rows;
}
