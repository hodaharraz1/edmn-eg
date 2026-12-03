import { and, eq, inArray } from 'drizzle-orm';
import type { ReturnPolicy } from '@/domain/return-policy';
import { listingReturnPolicy } from '@/server/modules/catalog/return-policy';
import type { DbOrTx } from '@/server/db/client';
import { sql } from 'drizzle-orm';
import { productVariants, products, sellerShippingRates, sellers, stores } from '@/server/db/schema';
import { DomainError } from '@/server/core/errors';
import { activeVersionId, loadVersion, quoteMarketplace, type LoadedVersion, type MarketQuote } from '@/server/modules/pricing/service';
import { activeDealsForVariants } from '@/server/modules/promo/flash';
import { COUPON_INVALID_MESSAGE, eligibleLines, loadCouponContext, rawDiscount, type CouponContext } from '@/server/modules/promo/coupons';
import type { CouponFunder, CouponType } from '@/server/db/schema';

/**
 * Single source of truth for cart/checkout pricing. Used to DISPLAY the cart and, again,
 * inside the order transaction at submission — client-side totals are never trusted.
 */
export interface PricingLineInput {
  variantId: string;
  quantity: number;
  priceSeen?: number;
}

export type LineIssue = 'UNAVAILABLE' | 'INSUFFICIENT_STOCK' | 'PRICE_CHANGED' | 'SELLER_UNAVAILABLE' | 'NO_SHIPPING';

/** PKG-PROMO-01: the line is priced by a live flash deal (whole-line eligibility: quantity fits the remaining deal quantity). */
export interface FlashApplied {
  dealId: string;
  originalPrice: number;
  endsAt: Date;
}

/** PKG-PROMO-01: a validated coupon applied to the cart (server-computed; display only). */
export interface AppliedCoupon {
  couponId: string;
  code: string;
  type: CouponType;
  funder: CouponFunder;
  /** Ledger discount: merchandise discount + PLATFORM-funded waived shipping (matches order/seller-order discountTotal). */
  discountTotal: number;
  /** Customer value: discountTotal + SELLER-funded waived shipping (stored on the redemption; shown as «وفّرت»). */
  customerValue: number;
  /** Per-seller allocation: merchandise discount + shipping waived by a FREE_SHIPPING coupon. */
  perSeller: Record<string, { discount: number; shippingWaived: number }>;
}

export interface PricedLine {
  variantId: string;
  productId: string;
  productSlug: string;
  title: string;
  variantLabel: string;
  sku: string;
  condition: string;
  categoryId: string | null;
  imageKey: string | null;
  imageFileId: string | null;
  unitPrice: number;
  compareAtPrice: number | null;
  quantity: number;
  lineTotal: number;
  available: number;
  priceSeen?: number;
  issues: LineIssue[];
  /** Seller's voluntary return policy for this listing, shown before purchase (snapshotted on the order item). */
  returnPolicy: ReturnPolicy;
  /** Transparent EDMN fee on this line (basis: product value; shipping excluded), and its buyer / seller shares. */
  fee: { economicClass: string; total: number; buyer: number; seller: number } | null;
  /** PKG-PROMO-01: set when a flash deal prices this line. */
  flash: FlashApplied | null;
}

export interface SellerGroup {
  sellerId: string;
  storeName: string;
  storeSlug: string;
  storeVerified: boolean;
  lines: PricedLine[];
  merchandiseSubtotal: number;
  shippingFee: number | null; // null = seller does not ship to this governorate / not chosen yet
  freeShippingApplied: boolean;
  etaMinDays: number | null;
  etaMaxDays: number | null;
  processingDays: number;
  /** Buyer share of the EDMN fee for this seller group (added to the buyer total). */
  buyerFee: number;
  sellerFee: number;
  total: number;
  /** Fee-engine quote for this seller sub-order (null when pricing is unavailable). */
  quote: MarketQuote | null;
  /** PKG-PROMO-01: shipping CHARGED to the buyer (0 when a FREE_SHIPPING coupon waives it; the seller credit stays in shippingFee unless the seller funds the waiver). null = not priced yet. */
  shippingCharged: number | null;
  /** PKG-PROMO-01: coupon discount allocated to this seller group (merchandise + waived shipping). */
  discount: number;
}

export interface PricedCart {
  groups: SellerGroup[];
  merchandiseTotal: number;
  shippingTotal: number;
  discountTotal: number;
  /** Buyer share of the EDMN fee (Fb). Seller share (Fs) is deducted from the seller's proceeds. */
  buyerFeeTotal: number;
  sellerFeeTotal: number;
  /** Fee-engine version used for this quote (null → no valid pricing: checkout blocked, fail closed). */
  pricingVersionId: string | null;
  /** User-safe reason when fees cannot be calculated (no version / unmapped category). */
  pricingUnavailable: string | null;
  grandTotal: number;
  itemCount: number;
  hasIssues: boolean;
  shippingResolved: boolean;
  /** PKG-PROMO-01: applied coupon, or the (deliberately generic) reason the entered code was refused. */
  coupon: AppliedCoupon | null;
  couponError: string | null;
}

export interface PriceLinesOptions {
  /** PKG-PROMO-01: coupon code entered at cart/checkout (validated + computed server-side). */
  couponCode?: string | null;
  /** The customer, when signed in (per-customer limits + first-order rule are evaluated at order time; display needs no identity). */
  customerId?: string | null;
}

export async function priceLines(conn: DbOrTx, inputs: PricingLineInput[], governorateId: number | null, opts?: PriceLinesOptions): Promise<PricedCart> {
  if (!inputs.length) {
    return { groups: [], merchandiseTotal: 0, shippingTotal: 0, discountTotal: 0, buyerFeeTotal: 0, sellerFeeTotal: 0, pricingVersionId: null, pricingUnavailable: null, grandTotal: 0, itemCount: 0, hasIssues: false, shippingResolved: true, coupon: null, couponError: null };
  }
  const rows = await conn
    .select({
      variant: productVariants,
      product: products,
      sellerStatus: sellers.status,
      store: stores,
      image: sql<{ key: string; id: string } | null>`(select json_build_object('key', f.storage_key, 'id', f.id) from product_images pi join files f on f.id = pi.file_id where pi.product_id = ${products.id} order by pi.sort_order limit 1)`,
    })
    .from(productVariants)
    .innerJoin(products, eq(products.id, productVariants.productId))
    .innerJoin(sellers, eq(sellers.id, products.sellerId))
    .innerJoin(stores, eq(stores.sellerId, products.sellerId))
    .where(inArray(productVariants.id, inputs.map((i) => i.variantId)));

  const sellerIds = [...new Set(rows.map((r) => r.product.sellerId))];
  const rates = governorateId && sellerIds.length
    ? await conn.select().from(sellerShippingRates).where(and(inArray(sellerShippingRates.sellerId, sellerIds), eq(sellerShippingRates.governorateId, governorateId)))
    : [];

  const groups = new Map<string, SellerGroup>();
  for (const input of inputs) {
    const r = rows.find((x) => x.variant.id === input.variantId);
    if (!r) continue;
    const sellerOk = r.sellerStatus === 'APPROVED' || r.sellerStatus === 'RESTRICTED';
    const available = r.variant.stockOnHand - r.variant.reserved;
    const issues: LineIssue[] = [];
    if (r.product.status !== 'LIVE' || !r.variant.isActive) issues.push('UNAVAILABLE');
    if (!sellerOk) issues.push('SELLER_UNAVAILABLE');
    if (available < input.quantity) issues.push('INSUFFICIENT_STOCK');
    if (!groups.has(r.product.sellerId)) {
      groups.set(r.product.sellerId, {
        sellerId: r.product.sellerId,
        storeName: r.store.name,
        storeSlug: r.store.slug,
        storeVerified: r.store.isVerified,
        lines: [],
        merchandiseSubtotal: 0,
        shippingFee: null,
        freeShippingApplied: false,
        etaMinDays: null,
        etaMaxDays: null,
        processingDays: r.store.defaultProcessingDays,
        buyerFee: 0,
        sellerFee: 0,
        total: 0,
        quote: null,
        shippingCharged: null,
        discount: 0,
      });
    }
    const g = groups.get(r.product.sellerId)!;
    const lineTotal = r.variant.price * input.quantity;
    g.lines.push({
      variantId: r.variant.id,
      productId: r.product.id,
      productSlug: r.product.slug,
      title: r.product.titleAr,
      variantLabel: r.variant.label,
      sku: r.variant.sku,
      condition: r.product.condition,
      categoryId: r.product.categoryId,
      imageKey: r.image?.key ?? null,
      imageFileId: r.image?.id ?? null,
      unitPrice: r.variant.price,
      compareAtPrice: r.variant.compareAtPrice,
      quantity: input.quantity,
      lineTotal,
      available: Math.max(0, available),
      priceSeen: input.priceSeen,
      issues,
      returnPolicy: listingReturnPolicy(r.product, r.store),
      fee: null,
      flash: null,
    });
    g.merchandiseSubtotal += lineTotal;
    g.processingDays = Math.max(g.processingDays, r.product.processingDays ?? r.store.defaultProcessingDays);
  }

  // PKG-PROMO-01: flash deals reprice eligible lines BEFORE fees and coupons. Whole-line eligibility:
  // the deal prices the line only when its quantity fits the deal's remaining quantity; otherwise the
  // line keeps its normal price (a sold-out deal returns the product to its regular price).
  const allLines = [...groups.values()].flatMap((g) => g.lines);
  const deals = await activeDealsForVariants(conn, allLines.map((l) => l.variantId));
  if (deals.size) {
    for (const g of groups.values()) {
      for (const l of g.lines) {
        const deal = deals.get(l.variantId);
        if (!deal || deal.dealPricePiastres >= l.unitPrice || l.quantity > deal.remainingQty) continue;
        l.flash = { dealId: deal.id, originalPrice: l.unitPrice, endsAt: deal.endsAt };
        g.merchandiseSubtotal += deal.dealPricePiastres * l.quantity - l.lineTotal;
        l.unitPrice = deal.dealPricePiastres;
        l.lineTotal = deal.dealPricePiastres * l.quantity;
      }
    }
  }
  // A price DROP in the buyer's favor (flash) never blocks checkout; rises still require re-confirmation.
  for (const l of allLines) {
    if (l.priceSeen !== undefined && l.priceSeen !== l.unitPrice && l.unitPrice > l.priceSeen) l.issues.push('PRICE_CHANGED');
  }

  let shippingResolved = !!governorateId;
  for (const g of groups.values()) {
    if (!governorateId) continue;
    const rate = rates.find((x) => x.sellerId === g.sellerId && x.enabled);
    if (!rate) {
      shippingResolved = false;
      for (const l of g.lines) l.issues.push('NO_SHIPPING');
      continue;
    }
    const store = rows.find((x) => x.product.sellerId === g.sellerId)!.store;
    const free = store.freeShippingThreshold !== null && g.merchandiseSubtotal >= store.freeShippingThreshold;
    g.shippingFee = free ? 0 : rate.fee;
    g.freeShippingApplied = free;
    g.shippingCharged = g.shippingFee;
    g.etaMinDays = rate.etaMinDays;
    g.etaMaxDays = rate.etaMaxDays;
  }
  // PKG-PROMO-01: coupon validation + discount computation (server-side only, indicative here — the
  // order transaction re-checks every limit under a row lock). Per-seller allocation is proportional
  // to the eligible line totals, remainder piastres to the largest eligible line.
  let couponCtx: CouponContext | null = null;
  let couponError: string | null = null;
  let applied: AppliedCoupon | null = null;
  let couponSpent = 0; // piastres already redeemed against the candidate coupon (RESERVED + APPLIED)
  const lineDiscount = new Map<string, number>(); // variantId → merchandise discount (SELLER-funded, for the fee base)
  if (opts?.couponCode) {
    couponCtx = await loadCouponContext(conn, opts.couponCode);
    const now = new Date();
    const c = couponCtx?.coupon;
    const eligible = couponCtx
      ? eligibleLines(couponCtx, allLines.map((l) => ({ variantId: l.variantId, productId: l.productId, sellerId: rows.find((x) => x.variant.id === l.variantId)!.product.sellerId, categoryId: l.categoryId, condition: l.condition, lineTotal: l.lineTotal, quantity: l.quantity, inFlashDeal: l.flash !== null })))
      : [];
    const merchTotal = allLines.reduce((a, l) => a + l.lineTotal, 0);
    const eligibleMerch = eligible.reduce((a, l) => a + l.lineTotal, 0);
    if (!c || c.status !== 'ACTIVE' || now < c.startsAt || now >= c.endsAt || merchTotal < c.minOrderPiastres || !eligible.length) {
      couponError = COUPON_INVALID_MESSAGE;
    } else {
      // The same limit checks the order transaction enforces in reserveCoupon (read-only here): a
      // coupon that is exhausted / not for this customer shows the generic refusal at display time
      // instead of a discount that evaporates at checkout. The budget check runs below, once the
      // discount amount is known.
      const usage = await conn.execute(
        sql`select count(*)::int as total,
                   count(*) filter (where customer_id = ${opts.customerId ?? null})::int as mine,
                   coalesce(sum(discount_piastres), 0)::bigint as spent
              from coupon_redemptions
             where coupon_id = ${c.id} and status in ('RESERVED', 'APPLIED')`,
      );
      const u = usage.rows[0] as { total: number; mine: number; spent: string | number };
      couponSpent = Number(u.spent);
      if (c.usageLimitTotal !== null && u.total >= c.usageLimitTotal) couponError = COUPON_INVALID_MESSAGE;
      else if (opts.customerId && u.mine >= c.usageLimitPerCustomer) couponError = COUPON_INVALID_MESSAGE;
      else if (c.firstOrderOnly && opts.customerId) {
        const prior = await conn.execute(sql`select 1 from orders where customer_id = ${opts.customerId} and status <> 'CANCELLED' limit 1`);
        if (prior.rows.length) couponError = COUPON_INVALID_MESSAGE;
      }
    }
    if (!couponError && c) {
      const perSeller: AppliedCoupon['perSeller'] = {};
      let discount = 0;
      let sellerWaived = 0;
      if (c.type === 'FREE_SHIPPING') {
        // Waive the shipping of groups that contain at least one eligible line.
        const eligibleSellers = new Set(eligible.map((l) => l.sellerId));
        for (const g of groups.values()) {
          if (!eligibleSellers.has(g.sellerId) || g.shippingFee === null || g.shippingFee === 0) continue;
          if (c.funder === 'SELLER') {
            // The seller absorbs the shipping: not charged to the buyer, not credited to the seller.
            // Displayed as free shipping (like the store threshold), NOT as a discount line.
            perSeller[g.sellerId] = { discount: 0, shippingWaived: g.shippingFee };
            sellerWaived += g.shippingFee;
            g.shippingFee = 0;
            g.shippingCharged = 0;
            g.freeShippingApplied = true;
          } else {
            // The platform funds the waiver: the buyer pays no shipping, the seller is still credited,
            // and the waived fee is platform marketing expense (part of the discount total).
            perSeller[g.sellerId] = { discount: g.shippingFee, shippingWaived: g.shippingFee };
            discount += g.shippingFee;
            g.discount += g.shippingFee;
            g.freeShippingApplied = true;
          }
        }
        if (discount <= 0 && !Object.keys(perSeller).length) couponError = COUPON_INVALID_MESSAGE;
      } else {
        const total = rawDiscount(c, eligibleMerch);
        // Proportional allocation by eligible line total; the largest line absorbs the rounding remainder.
        let allocated = 0;
        const sorted = [...eligible].sort((a, b) => b.lineTotal - a.lineTotal);
        for (const [i, l] of sorted.entries()) {
          const share = i === 0 ? total - allocated : Math.floor((total * l.lineTotal) / eligibleMerch);
          const alloc = Math.max(0, Math.min(share, l.lineTotal, total - allocated));
          allocated += alloc;
          lineDiscount.set(l.variantId, alloc);
          perSeller[l.sellerId] = { discount: (perSeller[l.sellerId]?.discount ?? 0) + alloc, shippingWaived: 0 };
        }
        discount = allocated;
        for (const g of groups.values()) g.discount = perSeller[g.sellerId]?.discount ?? 0;
        if (discount <= 0) couponError = COUPON_INVALID_MESSAGE;
      }
      // Marketing budget: a discount that would push spend past the cap is refused (same check as the order gate).
      if (!couponError && c.budgetCapPiastres !== null && couponSpent + discount > c.budgetCapPiastres) couponError = COUPON_INVALID_MESSAGE;
      if (!couponError && (discount > 0 || c.type === 'FREE_SHIPPING')) {
        applied = { couponId: c.id, code: c.code, type: c.type, funder: c.funder, discountTotal: discount, customerValue: discount + sellerWaived, perSeller };
      }
    }
  }

  // Fee engine: the same version and calculation used inside the order transaction (one quote per
  // seller sub-order). No valid version or an unmapped category → fees unavailable → checkout blocked.
  let version: LoadedVersion | null = null;
  let pricingUnavailable: string | null = null;
  const vid = await activeVersionId(conn, 'MARKETPLACE');
  if (vid) version = await loadVersion(conn, vid);
  else pricingUnavailable = 'الشراء متوقف مؤقتًا: لا يوجد إصدار رسوم ساري.';
  for (const g of groups.values()) {
    if (version && !pricingUnavailable) {
      try {
        // A SELLER-funded discount shrinks the fee base: commission is quoted on the after-discount
        // price. PLATFORM-funded discounts keep the original base (the seller is made whole).
        const sellerFunded = applied?.funder === 'SELLER';
        const q = await quoteMarketplace(conn, version, g.lines.map((l) => ({ key: l.variantId, categoryId: l.categoryId, lineTotal: sellerFunded ? Math.max(0, l.lineTotal - (lineDiscount.get(l.variantId) ?? 0)) : l.lineTotal })));
        g.quote = q;
        for (const l of g.lines) {
          const lf = q.result.lines.find((x) => x.key === l.variantId)!;
          l.fee = { economicClass: lf.economicClass, total: lf.total, buyer: lf.buyer, seller: lf.seller };
        }
        g.buyerFee = q.result.buyer;
        g.sellerFee = q.result.seller;
      } catch (e) {
        pricingUnavailable = e instanceof DomainError ? e.message : 'تعذر حساب رسوم الخدمة';
      }
    }
    g.total = g.merchandiseSubtotal + (g.shippingCharged ?? 0) + g.buyerFee;
  }

  const list = [...groups.values()];
  // merchandiseSubtotal / shippingCharged are the ORIGINAL amounts (the seller's basis for a
  // PLATFORM-funded discount; the buyer pays merchandiseTotal + shippingTotal - discountTotal).
  const merchandiseTotal = list.reduce((a, g) => a + g.merchandiseSubtotal, 0);
  const shippingTotal = list.reduce((a, g) => a + (g.shippingCharged ?? 0), 0);
  const buyerFeeTotal = list.reduce((a, g) => a + g.buyerFee, 0);
  let discountTotal = applied?.discountTotal ?? 0;
  let grandTotal = merchandiseTotal + shippingTotal + buyerFeeTotal - discountTotal;
  // The discount never brings the order to zero: clamp it if it ever would.
  if (applied && grandTotal < 1 && discountTotal > 0) {
    const sellerWaivedPart = applied.customerValue - applied.discountTotal;
    const excess = Math.min(discountTotal - 1, 1 - grandTotal);
    discountTotal -= excess;
    grandTotal = merchandiseTotal + shippingTotal + buyerFeeTotal - discountTotal;
    // Re-apportion the clamp across funded groups (largest discount first).
    let rem = discountTotal;
    for (const g of [...list].sort((a, b) => b.discount - a.discount)) {
      const take = Math.min(g.discount, rem);
      if (applied.perSeller[g.sellerId]) applied.perSeller[g.sellerId].discount = take;
      g.discount = take;
      rem -= take;
    }
    applied.discountTotal = discountTotal;
    applied.customerValue = discountTotal + sellerWaivedPart;
  }
  return {
    groups: list,
    merchandiseTotal,
    shippingTotal,
    discountTotal,
    buyerFeeTotal,
    sellerFeeTotal: list.reduce((a, g) => a + g.sellerFee, 0),
    pricingVersionId: pricingUnavailable ? null : (version?.id ?? null),
    pricingUnavailable,
    grandTotal,
    itemCount: list.reduce((a, g) => a + g.lines.reduce((b, l) => b + l.quantity, 0), 0),
    hasIssues: list.some((g) => g.lines.some((l) => l.issues.length)),
    shippingResolved,
    coupon: applied,
    couponError,
  };
}
