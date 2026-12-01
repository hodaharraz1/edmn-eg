import { sql } from 'drizzle-orm';
import { boolean, check, index, integer, pgTable, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { createdAt, enumCheck, money, ts, updatedAt } from './_helpers';
import { categories, productVariants, products } from './catalog';
import { orders } from './commerce';
import { users } from './identity';
import { stores } from './sellers';

/* ═══════════════ PKG-PROMO-01: coupons & flash deals ═══════════════
 * Discount codes (platform- or seller-funded) and time-boxed flash deals.
 * All discount math happens server-side: the app displays, never computes.
 * Authoritative usage-limit enforcement lives inside the order transaction
 * (coupon row locked FOR UPDATE while the redemption is reserved).
 *
 * Accounting:
 *  - PLATFORM-funded: the seller is made whole on the ORIGINAL price; the discount is
 *    platform marketing expense (MARKETING_DISCOUNTS) in the payment entry.
 *  - SELLER-funded: the seller earns on the discounted price and the fee engine quotes
 *    that seller group on the discounted base (commission on the after-discount price).
 *  - Refunds always return what the customer actually paid; the discount never refunds as cash.
 */

export const COUPON_TYPES = ['PERCENT', 'FIXED', 'FREE_SHIPPING'] as const;
export type CouponType = (typeof COUPON_TYPES)[number];
export const COUPON_SCOPES = ['PLATFORM', 'CATEGORIES', 'STORE', 'PRODUCTS'] as const;
export type CouponScope = (typeof COUPON_SCOPES)[number];
export const COUPON_FUNDERS = ['PLATFORM', 'SELLER'] as const;
export type CouponFunder = (typeof COUPON_FUNDERS)[number];
/** Which listing conditions the coupon accepts. */
export const COUPON_CONDITIONS = ['NEW_ONLY', 'NEW_AND_USED'] as const;
export type CouponCondition = (typeof COUPON_CONDITIONS)[number];
/** DRAFT → PENDING_APPROVAL → ACTIVE → PAUSED | EXPIRED (seller coupons activate directly: no approval). */
export const COUPON_STATUSES = ['DRAFT', 'PENDING_APPROVAL', 'ACTIVE', 'PAUSED', 'EXPIRED'] as const;
export type CouponStatus = (typeof COUPON_STATUSES)[number];
/** RESERVED at order placement → APPLIED at payment, or RELEASED when the order cancels unpaid. */
export const REDEMPTION_STATUSES = ['RESERVED', 'APPLIED', 'RELEASED'] as const;
export type RedemptionStatus = (typeof REDEMPTION_STATUSES)[number];

export const FLASH_DEAL_STATUSES = ['PENDING_APPROVAL', 'ACTIVE', 'REJECTED', 'ENDED', 'CANCELLED'] as const;
export type FlashDealStatus = (typeof FLASH_DEAL_STATUSES)[number];

export const coupons = pgTable(
  'coupons',
  {
    id: uuid().primaryKey().defaultRandom(),
    /** Normalized: uppercased, no spaces. Unique platform-wide, case-insensitive by construction. */
    code: text().notNull(),
    type: text({ enum: COUPON_TYPES }).notNull(),
    /** PERCENT: discount in basis points of the eligible merchandise. */
    percentBps: integer(),
    /** FIXED: discount in piastres. */
    fixedPiastres: money(),
    /** Optional cap (piastres) on a PERCENT discount. */
    maxDiscountPiastres: money(),
    minOrderPiastres: money().notNull().default(0),
    startsAt: ts().notNull(),
    endsAt: ts().notNull(),
    /** null = unlimited total uses. */
    usageLimitTotal: integer(),
    usageLimitPerCustomer: integer().notNull().default(1),
    firstOrderOnly: boolean().notNull().default(false),
    scope: text({ enum: COUPON_SCOPES }).notNull().default('PLATFORM'),
    /** STORE scope: the store the coupon is limited to (mandatory for SELLER-funded). */
    storeId: uuid().references(() => stores.id),
    condition: text({ enum: COUPON_CONDITIONS }).notNull().default('NEW_AND_USED'),
    funder: text({ enum: COUPON_FUNDERS }).notNull(),
    status: text({ enum: COUPON_STATUSES }).notNull().default('DRAFT'),
    /** PLATFORM coupons: total marketing budget (piastres) across all redemptions. */
    budgetCapPiastres: money(),
    /** Admin opt-in: may this coupon apply to a line that is in an active flash deal? */
    allowStackWithFlash: boolean().notNull().default(false),
    createdBy: uuid().references(() => users.id),
    approvedBy: uuid().references(() => users.id),
    approvedAt: ts(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    uniqueIndex('coupons_code_unique').on(t.code),
    index('coupons_status_window_idx').on(t.status, t.startsAt, t.endsAt),
    index('coupons_store_idx').on(t.storeId),
    enumCheck('coupons_type_check', t.type, COUPON_TYPES),
    enumCheck('coupons_scope_check', t.scope, COUPON_SCOPES),
    enumCheck('coupons_funder_check', t.funder, COUPON_FUNDERS),
    enumCheck('coupons_condition_check', t.condition, COUPON_CONDITIONS),
    enumCheck('coupons_status_check', t.status, COUPON_STATUSES),
    check('coupons_value_by_type', sql`(
      (${t.type} = 'PERCENT' and ${t.percentBps} between 1 and 10000 and ${t.fixedPiastres} is null) or
      (${t.type} = 'FIXED' and ${t.fixedPiastres} > 0 and ${t.percentBps} is null) or
      (${t.type} = 'FREE_SHIPPING' and ${t.percentBps} is null and ${t.fixedPiastres} is null)
    )`),
    check('coupons_window_check', sql`${t.endsAt} > ${t.startsAt}`),
    check('coupons_limits_check', sql`(${t.usageLimitTotal} is null or ${t.usageLimitTotal} > 0) and ${t.usageLimitPerCustomer} > 0`),
    check('coupons_seller_scope_check', sql`${t.funder} = 'PLATFORM' or (${t.scope} = 'STORE' and ${t.storeId} is not null)`),
    check('coupons_code_shape', sql`${t.code} = upper(${t.code}) and ${t.code} !~ '\\s' and length(${t.code}) between 3 and 40`),
  ],
);

/** CATEGORIES scope: eligible categories. */
export const couponCategories = pgTable(
  'coupon_categories',
  {
    couponId: uuid().notNull().references(() => coupons.id, { onDelete: 'cascade' }),
    categoryId: uuid().notNull().references(() => categories.id),
  },
  (t) => [uniqueIndex('coupon_categories_pk').on(t.couponId, t.categoryId)],
);

/** PRODUCTS scope: eligible products (any variant of the product). */
export const couponProducts = pgTable(
  'coupon_products',
  {
    couponId: uuid().notNull().references(() => coupons.id, { onDelete: 'cascade' }),
    productId: uuid().notNull().references(() => products.id),
  },
  (t) => [uniqueIndex('coupon_products_pk').on(t.couponId, t.productId)],
);

export const couponRedemptions = pgTable(
  'coupon_redemptions',
  {
    id: uuid().primaryKey().defaultRandom(),
    couponId: uuid().notNull().references(() => coupons.id),
    customerId: uuid().notNull().references(() => users.id),
    orderId: uuid().notNull().references(() => orders.id),
    /** Final server-computed discount for this order (piastres), incl. any waived shipping. */
    discountPiastres: money().notNull(),
    status: text({ enum: REDEMPTION_STATUSES }).notNull().default('RESERVED'),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    // One coupon per order.
    uniqueIndex('coupon_redemptions_order_unique').on(t.orderId),
    index('coupon_redemptions_coupon_status_idx').on(t.couponId, t.status),
    index('coupon_redemptions_customer_idx').on(t.customerId, t.couponId),
    enumCheck('coupon_redemptions_status_check', t.status, REDEMPTION_STATUSES),
    check('coupon_redemptions_discount_positive', sql`${t.discountPiastres} > 0`),
  ],
);

/**
 * Flash deals («عروض اليوم»). Seller submits a product (all its variants) or a single variant;
 * staff approve. The deal price must be below the product's lowest price of the last 30 days
 * (snapshotted at submission as baselineMinPricePiastres) so an inflated-then-discounted price
 * can never pass. Deal quantity is consumed inside the order transaction.
 */
export const flashDeals = pgTable(
  'flash_deals',
  {
    id: uuid().primaryKey().defaultRandom(),
    productId: uuid().notNull().references(() => products.id),
    /** null = the deal covers every variant of the product. */
    variantId: uuid().references(() => productVariants.id),
    dealPricePiastres: money().notNull(),
    quantityTotal: integer().notNull(),
    quantitySold: integer().notNull().default(0),
    startsAt: ts().notNull(),
    endsAt: ts().notNull(),
    status: text({ enum: FLASH_DEAL_STATUSES }).notNull().default('PENDING_APPROVAL'),
    /** Lowest variant price seen in the 30 days before submission (piastres). Deal price must be lower. */
    baselineMinPricePiastres: money().notNull(),
    submittedBy: uuid().notNull().references(() => users.id),
    approvedBy: uuid().references(() => users.id),
    approvedAt: ts(),
    decisionNote: text(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    index('flash_deals_active_idx').on(t.status, t.startsAt, t.endsAt),
    index('flash_deals_product_idx').on(t.productId),
    index('flash_deals_variant_idx').on(t.variantId),
    enumCheck('flash_deals_status_check', t.status, FLASH_DEAL_STATUSES),
    check('flash_deals_qty_check', sql`${t.quantityTotal} > 0 and ${t.quantitySold} >= 0 and ${t.quantitySold} <= ${t.quantityTotal}`),
    check('flash_deals_window_check', sql`${t.endsAt} > ${t.startsAt}`),
    check('flash_deals_price_check', sql`${t.dealPricePiastres} > 0 and ${t.dealPricePiastres} < ${t.baselineMinPricePiastres}`),
  ],
);

/* ═══════════════ PKG-ENGAGE-01: price-drop / back-in-stock alerts ═══════════════
 * One row per (user, product, kind) while ACTIVE. PRICE_DROP: fires when the live price is ≥ 5% under the baseline
 * (the price when the alert was set, or when it last fired). BACK_IN_STOCK: fires once when stock returns.
 * Limits: 1 alert per product per 24 h (last_notified_at), 10 alerts per customer per day, ACTIVE alerts expire after 90 days. */
export const PRICE_ALERT_KINDS = ['PRICE_DROP', 'BACK_IN_STOCK'] as const;
export type PriceAlertKind = (typeof PRICE_ALERT_KINDS)[number];
export const PRICE_ALERT_STATUSES = ['ACTIVE', 'TRIGGERED', 'CANCELLED', 'EXPIRED'] as const;
export type PriceAlertStatus = (typeof PRICE_ALERT_STATUSES)[number];

export const priceAlerts = pgTable(
  'price_alerts',
  {
    id: uuid().primaryKey().defaultRandom(),
    userId: uuid().notNull().references(() => users.id, { onDelete: 'cascade' }),
    productId: uuid().notNull().references(() => products.id, { onDelete: 'cascade' }),
    kind: text().notNull(),
    status: text().notNull().default('ACTIVE'),
    /** Piastres at registration (or at the last firing). Always set for PRICE_DROP. */
    baselinePrice: money(),
    createdAt: createdAt(),
    expiresAt: ts().notNull(),
    lastNotifiedAt: ts(),
    endedAt: ts(),
  },
  (t) => [
    uniqueIndex('price_alerts_active_uq').on(t.userId, t.productId, t.kind).where(sql`${t.status} = 'ACTIVE'`),
    index('price_alerts_product_active_idx').on(t.productId).where(sql`${t.status} = 'ACTIVE'`),
    index('price_alerts_user_idx').on(t.userId, t.status),
    enumCheck('price_alerts_kind_check', t.kind, PRICE_ALERT_KINDS),
    enumCheck('price_alerts_status_check', t.status, PRICE_ALERT_STATUSES),
    check('price_alerts_baseline_check', sql`${t.kind} <> 'PRICE_DROP' or ${t.baselinePrice} is not null`),
  ],
);
