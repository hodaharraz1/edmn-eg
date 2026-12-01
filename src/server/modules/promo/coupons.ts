import { and, desc, eq, sql } from 'drizzle-orm';
import { z } from 'zod';
import { audit } from '@/server/audit/audit';
import { hit } from '@/server/auth/rate-limit';
import { requirePermission, requireUser, type Actor } from '@/server/core/actor';
import { DomainError, forbidden, notFound, validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import { couponCategories, couponProducts, couponRedemptions, coupons, stores } from '@/server/db/schema';
import type { CouponFunder, CouponStatus, CouponType } from '@/server/db/schema';
export { COUPON_STATUSES } from '@/server/db/schema/promo';

/**
 * PKG-PROMO-01: discount codes (coupons).
 *
 *  - Codes are unique, case-insensitive (stored uppercase) and space-free.
 *  - All discount math happens server-side; the app displays the result and never computes.
 *  - Usage limits, the per-customer limit, the first-order rule and the platform budget are
 *    enforced INSIDE the order transaction while the coupon row is locked FOR UPDATE — the
 *    reservation and the limit checks commit or roll back with the order itself.
 *  - Code-entry attempts are rate limited (10/minute per customer) and every failure returns the
 *    same generic message so existing codes cannot be enumerated.
 *  - Accounting: PLATFORM-funded discounts keep the seller whole on the original price and post to
 *    MARKETING_DISCOUNTS; SELLER-funded discounts reduce the seller's base and the fee engine
 *    quotes the discounted base (commission on the after-discount price).
 */

export type CouponRow = typeof coupons.$inferSelect;

/** One generic message for every validation failure: never reveal whether a code exists. */
export const COUPON_INVALID_MESSAGE = 'الكود ده مش صالح للطلب ده';

export function normalizeCode(raw: string): string {
  return raw.trim().toUpperCase().replace(/\s+/g, '');
}

export function couponEffectiveStatus(c: { status: string; endsAt: Date }, now = new Date()) {
  return c.status === 'ACTIVE' && now >= c.endsAt ? 'EXPIRED' : c.status;
}

/** Rate limit for code-entry attempts: 10 per minute per customer (abuse protection). */
export async function assertCouponAttemptAllowed(customerId: string) {
  if (!(await hit(`coupon-attempt:u:${customerId}`, 10, 60))) {
    throw new DomainError('RATE_LIMITED', 'محاولات كتير. استنى دقيقة وجرب تاني');
  }
}

export interface CouponContext {
  coupon: CouponRow;
  categoryIds: string[];
  productIds: string[];
  storeId: string | null;
  /** STORE scope: the seller owning that store (lines carry sellerId, not storeId). */
  scopeSellerId: string | null;
}

/** Load a coupon with its scope rows. null when the code does not exist. */
export async function loadCouponContext(conn: DbOrTx, code: string): Promise<CouponContext | null> {
  const [coupon] = await conn.select().from(coupons).where(eq(coupons.code, normalizeCode(code)));
  if (!coupon) return null;
  const [cats, prods, store] = await Promise.all([
    coupon.scope === 'CATEGORIES' ? conn.select({ categoryId: couponCategories.categoryId }).from(couponCategories).where(eq(couponCategories.couponId, coupon.id)) : [],
    coupon.scope === 'PRODUCTS' ? conn.select({ productId: couponProducts.productId }).from(couponProducts).where(eq(couponProducts.couponId, coupon.id)) : [],
    coupon.scope === 'STORE' && coupon.storeId ? conn.select({ sellerId: stores.sellerId }).from(stores).where(eq(stores.id, coupon.storeId)) : [],
  ]);
  return { coupon, categoryIds: cats.map((x) => x.categoryId), productIds: prods.map((x) => x.productId), storeId: coupon.storeId, scopeSellerId: store[0]?.sellerId ?? null };
}

export interface EligibleLine {
  variantId: string;
  productId: string;
  sellerId: string;
  categoryId: string | null;
  condition: string;
  lineTotal: number;
  quantity: number;
  /** True when the line is priced by an active flash deal (stacking needs the coupon's opt-in). */
  inFlashDeal: boolean;
}

/**
 * Which cart lines the coupon can touch: scope + condition (new/used) + the flash-stacking rule.
 * Eligibility is about the LINE's merchandise value; shipping is handled separately (FREE_SHIPPING).
 */
export function eligibleLines(ctx: CouponContext, lines: EligibleLine[]): EligibleLine[] {
  const c = ctx.coupon;
  return lines.filter((l) => {
    if (c.condition === 'NEW_ONLY' && l.condition !== 'NEW') return false;
    if (l.inFlashDeal && !c.allowStackWithFlash) return false;
    switch (c.scope) {
      case 'PLATFORM':
        return true;
      case 'STORE':
        return ctx.scopeSellerId !== null && l.sellerId === ctx.scopeSellerId;
      case 'CATEGORIES':
        return l.categoryId !== null && ctx.categoryIds.includes(l.categoryId);
      case 'PRODUCTS':
        return ctx.productIds.includes(l.productId);
    }
  });
}

/** The discount for a set of eligible lines, before order-level caps. */
export function rawDiscount(c: CouponRow, eligibleMerch: number): number {
  if (c.type === 'PERCENT') {
    let d = Math.floor((eligibleMerch * (c.percentBps ?? 0)) / 10_000);
    if (c.maxDiscountPiastres !== null) d = Math.min(d, c.maxDiscountPiastres);
    return d;
  }
  if (c.type === 'FIXED') return Math.min(c.fixedPiastres ?? 0, eligibleMerch);
  return 0; // FREE_SHIPPING discounts shipping, not merchandise
}

/**
 * Authoritative in-transaction validation + reservation. The coupon row is locked FOR UPDATE, every
 * limit is re-checked under that lock, and the RESERVED redemption is inserted in the same commit as
 * the order — 20 simultaneous orders on a 5-use coupon reserve exactly 5.
 * All failures throw the same generic message (no code enumeration).
 */
export async function reserveCoupon(
  tx: DbOrTx,
  input: { code: string; customerId: string; orderId: string; discountPiastres: number; orderMerchTotal: number },
  now = new Date(),
): Promise<CouponRow> {
  const [coupon] = await tx.select().from(coupons).where(eq(coupons.code, normalizeCode(input.code))).for('update');
  if (!coupon) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  if (couponEffectiveStatus(coupon, now) !== 'ACTIVE') throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  if (now < coupon.startsAt) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  if (input.orderMerchTotal < coupon.minOrderPiastres) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  if (input.discountPiastres <= 0) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  const usage = await tx.execute(sql`
    select count(*)::int as total,
           count(*) filter (where customer_id = ${input.customerId})::int as mine,
           coalesce(sum(discount_piastres), 0)::bigint as spent
      from coupon_redemptions
     where coupon_id = ${coupon.id} and status in ('RESERVED', 'APPLIED')`);
  const u = usage.rows[0] as { total: number; mine: number; spent: string | number };
  if (coupon.usageLimitTotal !== null && u.total >= coupon.usageLimitTotal) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  if (u.mine >= coupon.usageLimitPerCustomer) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  if (coupon.budgetCapPiastres !== null && Number(u.spent) + input.discountPiastres > coupon.budgetCapPiastres) {
    throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  }
  if (coupon.firstOrderOnly) {
    const prior = await tx.execute(sql`select 1 from orders where customer_id = ${input.customerId} and status <> 'CANCELLED' and id <> ${input.orderId} limit 1`);
    if (prior.rows.length) throw new DomainError('INVALID_STATE', COUPON_INVALID_MESSAGE);
  }
  await tx.insert(couponRedemptions).values({
    couponId: coupon.id,
    customerId: input.customerId,
    orderId: input.orderId,
    discountPiastres: input.discountPiastres,
    status: 'RESERVED',
  });
  return coupon;
}

/** RESERVED → APPLIED when the order's payment is confirmed (COD counts at placement→PAID). */
export async function markRedemptionApplied(tx: DbOrTx, orderId: string) {
  await tx
    .update(couponRedemptions)
    .set({ status: 'APPLIED', updatedAt: new Date() })
    .where(and(eq(couponRedemptions.orderId, orderId), eq(couponRedemptions.status, 'RESERVED')));
}

/** RESERVED → RELEASED when the unpaid order cancels or expires: the usage goes back. */
export async function releaseRedemption(tx: DbOrTx, orderId: string) {
  await tx
    .update(couponRedemptions)
    .set({ status: 'RELEASED', updatedAt: new Date() })
    .where(and(eq(couponRedemptions.orderId, orderId), eq(couponRedemptions.status, 'RESERVED')));
}

/** The redemption attached to an order (one per order), for ledger postings and display. */
export async function orderRedemption(conn: DbOrTx, orderId: string) {
  const [row] = await conn
    .select({ redemption: couponRedemptions, coupon: coupons })
    .from(couponRedemptions)
    .innerJoin(coupons, eq(coupons.id, couponRedemptions.couponId))
    .where(eq(couponRedemptions.orderId, orderId));
  return row ?? null;
}

/* ─────────────────────────── Admin / seller management ─────────────────────────── */

export const couponInputSchema = z
  .object({
    code: z.string().min(3).max(40),
    type: z.enum(['PERCENT', 'FIXED', 'FREE_SHIPPING']),
    percentBps: z.number().int().min(1).max(10_000).nullish(),
    fixedPiastres: z.number().int().min(1).nullish(),
    maxDiscountPiastres: z.number().int().min(1).nullish(),
    minOrderPiastres: z.number().int().min(0).default(0),
    startsAt: z.coerce.date(),
    endsAt: z.coerce.date(),
    usageLimitTotal: z.number().int().min(1).nullish(),
    usageLimitPerCustomer: z.number().int().min(1).default(1),
    firstOrderOnly: z.boolean().default(false),
    scope: z.enum(['PLATFORM', 'CATEGORIES', 'STORE', 'PRODUCTS']).default('PLATFORM'),
    storeId: z.string().uuid().nullish(),
    categoryIds: z.array(z.string().uuid()).max(100).default([]),
    productIds: z.array(z.string().uuid()).max(500).default([]),
    condition: z.enum(['NEW_ONLY', 'NEW_AND_USED']).default('NEW_AND_USED'),
    budgetCapPiastres: z.number().int().min(1).nullish(),
    allowStackWithFlash: z.boolean().default(false),
  })
  .superRefine((d, ctx) => {
    if (d.type === 'PERCENT' && !d.percentBps) ctx.addIssue({ code: 'custom', message: 'حدد نسبة الخصم' });
    if (d.type === 'FIXED' && !d.fixedPiastres) ctx.addIssue({ code: 'custom', message: 'حدد قيمة الخصم' });
    if (d.endsAt <= d.startsAt) ctx.addIssue({ code: 'custom', message: 'تاريخ النهاية لازم يكون بعد البداية' });
    if (d.scope === 'STORE' && !d.storeId) ctx.addIssue({ code: 'custom', message: 'حدد المتجر' });
    if (d.scope === 'CATEGORIES' && !d.categoryIds.length) ctx.addIssue({ code: 'custom', message: 'حدد الأقسام' });
    if (d.scope === 'PRODUCTS' && !d.productIds.length) ctx.addIssue({ code: 'custom', message: 'حدد المنتجات' });
  });

function couponValues(d: z.infer<typeof couponInputSchema>, funder: CouponFunder) {
  return {
    code: normalizeCode(d.code),
    type: d.type as CouponType,
    percentBps: d.type === 'PERCENT' ? d.percentBps! : null,
    fixedPiastres: d.type === 'FIXED' ? d.fixedPiastres! : null,
    maxDiscountPiastres: d.type === 'PERCENT' ? (d.maxDiscountPiastres ?? null) : null,
    minOrderPiastres: d.minOrderPiastres,
    startsAt: d.startsAt,
    endsAt: d.endsAt,
    usageLimitTotal: d.usageLimitTotal ?? null,
    usageLimitPerCustomer: d.usageLimitPerCustomer,
    firstOrderOnly: d.firstOrderOnly,
    scope: d.scope,
    storeId: d.scope === 'STORE' ? d.storeId! : null,
    condition: d.condition,
    funder,
    budgetCapPiastres: funder === 'PLATFORM' ? (d.budgetCapPiastres ?? null) : null,
    allowStackWithFlash: d.allowStackWithFlash,
  };
}

async function insertScopeRows(tx: DbOrTx, couponId: string, d: z.infer<typeof couponInputSchema>) {
  if (d.scope === 'CATEGORIES') await tx.insert(couponCategories).values(d.categoryIds.map((categoryId) => ({ couponId, categoryId })));
  if (d.scope === 'PRODUCTS') await tx.insert(couponProducts).values(d.productIds.map((productId) => ({ couponId, productId })));
}

/**
 * Staff create a PLATFORM coupon: DRAFT → PENDING_APPROVAL, and a DIFFERENT staff member activates
 * it (maker/checker). The budget cap is mandatory for platform coupons — every pound of discount is
 * platform marketing expense.
 */
export async function createPlatformCoupon(actor: Actor, input: z.input<typeof couponInputSchema>) {
  const staffId = requireUser(actor);
  const d = couponInputSchema.parse(input);
  if (!d.budgetCapPiastres) throw validation('كوبون أضمن لازم يكون له حد أقصى للميزانية');
  return db.transaction(async (tx) => {
    const [coupon] = await tx
      .insert(coupons)
      .values({ ...couponValues(d, 'PLATFORM'), status: 'PENDING_APPROVAL', createdBy: staffId })
      .returning();
    await insertScopeRows(tx, coupon.id, d);
    await audit(tx, actor, { action: 'coupon.created', entityType: 'coupon', entityId: coupon.id, newValues: { code: coupon.code, funder: 'PLATFORM', budgetCapPiastres: d.budgetCapPiastres } });
    return coupon;
  });
}

/** Checker: activate a PENDING_APPROVAL platform coupon. The maker can never activate their own. */
export async function approveCoupon(actor: Actor, couponId: string) {
  const staffId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [coupon] = await tx.select().from(coupons).where(eq(coupons.id, couponId)).for('update');
    if (!coupon) throw notFound('الكوبون');
    if (coupon.status !== 'PENDING_APPROVAL') throw new DomainError('INVALID_STATE', 'الكوبون ده مش منتظر موافقة');
    if (coupon.createdBy === staffId) throw forbidden('مينفعش تعتمد كوبون إنت عملته — لازم موظف تاني');
    if (coupon.endsAt <= new Date()) throw new DomainError('INVALID_STATE', 'صلاحية الكوبون خلصت');
    const [updated] = await tx.update(coupons).set({ status: 'ACTIVE', approvedBy: staffId, approvedAt: new Date(), updatedAt: new Date() }).where(eq(coupons.id, coupon.id)).returning();
    await audit(tx, actor, { action: 'coupon.approved', entityType: 'coupon', entityId: coupon.id });
    return updated;
  });
}

export async function rejectCoupon(actor: Actor, couponId: string, note?: string) {
  const staffId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [coupon] = await tx.select().from(coupons).where(eq(coupons.id, couponId)).for('update');
    if (!coupon) throw notFound('الكوبون');
    if (coupon.status !== 'PENDING_APPROVAL') throw new DomainError('INVALID_STATE', 'الكوبون ده مش منتظر موافقة');
    if (coupon.createdBy === staffId) throw forbidden('مينفعش تراجع كوبون إنت عملته — لازم موظف تاني');
    const [updated] = await tx.update(coupons).set({ status: 'DRAFT', updatedAt: new Date() }).where(eq(coupons.id, coupon.id)).returning();
    await audit(tx, actor, { action: 'coupon.rejected', entityType: 'coupon', entityId: coupon.id, reason: note });
    return updated;
  });
}

/** Pause / resume an ACTIVE coupon (staff for platform coupons, the owning seller for theirs). */
export async function setCouponPaused(actor: Actor, couponId: string, paused: boolean) {
  const userId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [coupon] = await tx.select().from(coupons).where(eq(coupons.id, couponId)).for('update');
    if (!coupon) throw notFound('الكوبون');
    if (actor.type !== 'ADMIN') {
      // Seller path: only their own store's coupons.
      const own = await tx.execute(sql`select 1 from sellers s left join seller_members m on m.seller_id = s.id and m.user_id = ${userId} and m.is_active
        join stores st on st.seller_id = s.id
        where st.id = ${coupon.storeId ?? ''} and (s.owner_user_id = ${userId} or m.user_id is not null) limit 1`);
      if (!own.rows.length || coupon.funder !== 'SELLER') throw forbidden('الكوبون ده مش بتاع متجرك');
    }
    if (paused && coupon.status !== 'ACTIVE') throw new DomainError('INVALID_STATE', 'مينفعش إيقاف كوبون مش شغال');
    if (!paused && coupon.status !== 'PAUSED') throw new DomainError('INVALID_STATE', 'الكوبون مش موقوف');
    if (!paused && coupon.endsAt <= new Date()) throw new DomainError('INVALID_STATE', 'صلاحية الكوبون خلصت');
    const [updated] = await tx.update(coupons).set({ status: paused ? 'PAUSED' : 'ACTIVE', updatedAt: new Date() }).where(eq(coupons.id, coupon.id)).returning();
    await audit(tx, actor, { action: paused ? 'coupon.paused' : 'coupon.resumed', entityType: 'coupon', entityId: coupon.id });
    return updated;
  });
}

/** Seller creates a coupon for THEIR store only, funded by themselves, no approval needed. */
export async function createSellerCoupon(actor: Actor, input: z.input<typeof couponInputSchema>) {
  const userId = requireUser(actor);
  const d = couponInputSchema.parse(input);
  return db.transaction(async (tx) => {
    const storeId = await ownStoreIdForUser(tx, userId);
    // Seller coupons are always scoped to their own store and funded by the seller.
    const forced = { ...d, scope: 'STORE' as const, storeId, categoryIds: [], productIds: [] };
    const [coupon] = await tx
      .insert(coupons)
      .values({ ...couponValues(forced, 'SELLER'), status: 'ACTIVE', createdBy: userId, approvedBy: userId, approvedAt: new Date() })
      .returning();
    await audit(tx, actor, { action: 'coupon.created', entityType: 'coupon', entityId: coupon.id, newValues: { code: coupon.code, funder: 'SELLER', storeId } });
    return coupon;
  });
}

/** Usage & cost report for one coupon (admin) — redemptions and the discount cost actually spent. */
export async function couponUsageReport(conn: DbOrTx, couponId: string) {
  const [coupon] = await conn.select().from(coupons).where(eq(coupons.id, couponId));
  if (!coupon) throw notFound('الكوبون');
  const rows = await conn
    .select({
      status: couponRedemptions.status,
      count: sql<number>`count(*)::int`,
      discount: sql<number>`coalesce(sum(${couponRedemptions.discountPiastres}), 0)::int`,
    })
    .from(couponRedemptions)
    .where(eq(couponRedemptions.couponId, couponId))
    .groupBy(couponRedemptions.status);
  const by = Object.fromEntries(rows.map((r) => [r.status, r]));
  return {
    coupon,
    applied: { count: by.APPLIED?.count ?? 0, discountPiastres: by.APPLIED?.discount ?? 0 },
    reserved: { count: by.RESERVED?.count ?? 0, discountPiastres: by.RESERVED?.discount ?? 0 },
    released: { count: by.RELEASED?.count ?? 0, discountPiastres: by.RELEASED?.discount ?? 0 },
  };
}

/** Public, currently-usable platform coupons for the home «كوبونات» row (empty = section hidden). */
export async function publicActiveCoupons(conn: DbOrTx, now = new Date()) {
  const rows = await conn
    .select()
    .from(coupons)
    .where(and(eq(coupons.status, 'ACTIVE'), eq(coupons.scope, 'PLATFORM'), sql`${coupons.startsAt} <= ${now}`, sql`${coupons.endsAt} > ${now}`))
    .orderBy(coupons.endsAt)
    .limit(20);
  // Hide exhausted coupons so the row never advertises a dead code.
  const out: typeof rows = [];
  for (const c of rows) {
    if (c.usageLimitTotal !== null) {
      const u = await conn.execute(sql`select count(*)::int as n from coupon_redemptions where coupon_id = ${c.id} and status in ('RESERVED','APPLIED')`);
      if ((u.rows[0] as { n: number }).n >= c.usageLimitTotal) continue;
    }
    out.push(c);
  }
  return out;
}

/** Public home row (API routes may not touch db directly). */
export async function publicActiveCouponsForHome() {
  return publicActiveCoupons(db);
}

/** The store owned/staffed by this user (one store per seller today). */
async function ownStoreIdForUser(conn: DbOrTx, userId: string): Promise<string> {
  const own = await conn.execute(sql`select st.id from sellers s join stores st on st.seller_id = s.id
    left join seller_members m on m.seller_id = s.id and m.user_id = ${userId} and m.is_active
    where (s.owner_user_id = ${userId} or m.user_id is not null) limit 1`);
  const storeId = (own.rows[0] as { id?: string } | undefined)?.id;
  if (!storeId) throw forbidden('مفيش متجر مرتبط بحسابك');
  return storeId;
}

/** Seller's own coupons (mobile Seller Center), newest first. */
export async function sellerOwnCoupons(actor: Actor, limit = 100) {
  const userId = requireUser(actor);
  const storeId = await ownStoreIdForUser(db, userId);
  return db.select().from(coupons).where(eq(coupons.storeId, storeId)).orderBy(desc(coupons.createdAt)).limit(limit);
}

/** API shape for a coupon row (mobile Seller Center / admin app). */
export function couponApiRow(c: CouponRow) {
  return {
    id: c.id,
    code: c.code,
    type: c.type,
    percentBps: c.percentBps,
    fixedPiastres: c.fixedPiastres,
    maxDiscountPiastres: c.maxDiscountPiastres,
    minOrderPiastres: c.minOrderPiastres,
    startsAt: c.startsAt.toISOString(),
    endsAt: c.endsAt.toISOString(),
    usageLimitTotal: c.usageLimitTotal,
    usageLimitPerCustomer: c.usageLimitPerCustomer,
    firstOrderOnly: c.firstOrderOnly,
    condition: c.condition,
    status: c.status,
  };
}

/** Admin (web console + admin app): all coupons, newest first, optional status filter. promo.manage only. */
export async function adminCouponList(actor: Actor, opts: { status?: CouponStatus; page?: number } = {}) {
  requirePermission(actor, 'promo.manage');
  const page = Math.max(1, opts.page ?? 1);
  const pageSize = 50;
  const where = opts.status ? eq(coupons.status, opts.status) : undefined;
  const [rows, count] = await Promise.all([
    db.select().from(coupons).where(where).orderBy(desc(coupons.createdAt)).limit(pageSize).offset((page - 1) * pageSize),
    db.select({ n: sql<number>`count(*)::int` }).from(coupons).where(where),
  ]);
  return { items: rows, total: count[0]?.n ?? 0, page, pageSize };
}

/** Admin: usage & cost report of one coupon. promo.manage only. */
export async function adminCouponUsage(actor: Actor, couponId: string) {
  requirePermission(actor, 'promo.manage');
  return couponUsageReport(db, couponId);
}
