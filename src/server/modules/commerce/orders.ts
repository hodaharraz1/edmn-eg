import { and, asc, desc, eq, inArray, lte, sql } from 'drizzle-orm';
import { z } from 'zod';
import { orderMachine, paymentMachine, sellerOrderMachine, PAYMENT_METHOD_CODES, type OrderStatus, type PaymentMethodCode } from '@/domain/machines';
import { audit } from '@/server/audit/audit';
import { requireUser, SYSTEM_ACTOR, type Actor } from '@/server/core/actor';
import { DomainError, forbidden, invalidState, notFound, validation } from '@/server/core/errors';
import { db, type DbOrTx } from '@/server/db/client';
import {
  addresses,
  governorates,
  orderItems,
  orders,
  paymentDestinations,
  paymentMethods,
  payments,
  sellerOrders,
  sellers,
  stores,
  users,
  products,
  cancellationRequests,
} from '@/server/db/schema';
import { enqueueJob } from '@/server/jobs/queue';
import { notify } from '@/server/modules/notifications/notify';
import { getSetting, realMoneyEnabled } from '@/server/modules/settings';
import { effectiveBps, lockPricingShared, marketplaceSnapshot, requireActiveVersion } from '@/server/modules/pricing/service';
import { releaseReservation, reserve } from '@/server/modules/catalog/inventory';
import { transition, parse } from '../_shared';
import { acknowledgePrices, cartLines, clearVariants } from './cart';
import { priceLines } from './pricing';
import { consumeFlashQuantity } from '@/server/modules/promo/flash';
import { COUPON_INVALID_MESSAGE, releaseRedemption, reserveCoupon } from '@/server/modules/promo/coupons';
import { offeredDestinations } from '@/server/modules/payments/service';
import { listingReturnPolicy } from '@/server/modules/catalog/return-policy';
import { currentLegalVersion } from '@/server/modules/sellers/service';
import { formatEGP } from '@/lib/format';

export const checkoutSchema = z.object({
  addressId: z.string().uuid('اختار عنوان التوصيل'),
  paymentMethod: z.enum(PAYMENT_METHOD_CODES, { message: 'اختار طريقة الدفع' }),
  checkoutKey: z.string().min(8).max(100),
  expectedTotal: z.number().int().min(0),
  /** Pricing version the buyer was quoted; a different version at commit → re-confirm (stale quote). */
  expectedPricingVersionId: z.string().uuid().optional(),
  note: z.string().trim().max(500).optional().default(''),
  /** PKG-PROMO-01: coupon code from cart/checkout; re-validated under a row lock inside the transaction. */
  couponCode: z.string().trim().max(40).optional(),
});

const SUFFIXES = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';

export function orderLabel(number: number, suffix?: string) {
  return suffix ? `${number}-${suffix}` : String(number);
}

/**
 * Place an order from the customer's cart.
 * Transaction boundary: everything below commits atomically or not at all.
 *  - idempotent on (customer, checkoutKey): a retried submission returns the original order
 *  - prices, stock, product/seller status, shipping and totals are re-validated server-side
 *  - one parent order + one seller sub-order per seller; immutable item & commission snapshots
 *  - inventory reserved with conditional updates (cannot oversell the last unit)
 */
/**
 * PKG-PERF-01 (P3): checkout must not queue behind a hot product. Every checkout transaction caps how long it may
 * wait for a row/advisory lock (2.5 s) and how long it may run (15 s), and a lock timeout/deadlock is reported as a
 * clear "nothing was reserved, try again" conflict instead of a raw 500 or an open connection. The reservation is
 * all-or-nothing inside the transaction, so a refused checkout leaves no partial order and no ledger entry.
 */
const CHECKOUT_LOCK_TIMEOUT_MS = 2_500;
const CHECKOUT_STATEMENT_TIMEOUT_MS = 15_000;
const LOCK_CONTENTION_CODES = new Set(['55P03', '40P01', '57014']);

function isLockContention(e: unknown): boolean {
  const code = (e as { code?: unknown } | null)?.code;
  return typeof code === 'string' && LOCK_CONTENTION_CODES.has(code);
}

export async function placeOrder(actor: Actor, input: z.input<typeof checkoutSchema>) {
  const customerId = requireUser(actor);
  // A closed shop says so first (before form validation or identity requirements).
  const { assertTransactionsOpen } = await import('@/server/ops/commerce-gate');
  await assertTransactionsOpen(db);
  const d = parse(checkoutSchema, input);
  const { requireApprovedIdentity } = await import('@/server/modules/identity/service');
  await requireApprovedIdentity(db, actor, 'ORDER_PLACEMENT');
  const { assertPilotAllowed } = await import('@/server/ops/pilot');
  await assertPilotAllowed(db, customerId, 'ORDER');
  try {
    return await placeOrderTx(actor, customerId, d);
  } catch (e) {
    // The customer has now been shown the current prices: accept them so the next review passes.
    if (e instanceof DomainError && e.code === 'CONFLICT') await acknowledgePrices(db, { userId: customerId });
    if (isLockContention(e)) {
      throw new DomainError('CONFLICT', 'المنتج عليه طلبات كتير في نفس اللحظة. مفيش أي حجز اتعمل ولا أي مبلغ اتخصم — جرّب تأكيد الطلب تاني بعد لحظات');
    }
    throw e;
  }
}

async function placeOrderTx(actor: Actor, customerId: string, d: z.infer<typeof checkoutSchema>) {
  return db.transaction(async (tx) => {
    // P3: bound the wait for a lock instead of holding a request open behind a hot row.
    // SET cannot take a bind parameter; set_config(..., is_local => true) is the parameterised SET LOCAL.
    await tx.execute(sql`select set_config('lock_timeout', ${String(CHECKOUT_LOCK_TIMEOUT_MS)}, true), set_config('statement_timeout', ${String(CHECKOUT_STATEMENT_TIMEOUT_MS)}, true)`);
    // Serialize concurrent checkouts of the same customer, then check idempotency.
    await tx.execute(sql`select pg_advisory_xact_lock(hashtext(${'checkout:' + customerId}))`);
    const [dupe] = await tx.select().from(orders).where(and(eq(orders.customerId, customerId), eq(orders.checkoutKey, d.checkoutKey)));
    if (dupe) return { order: dupe, created: false };
    // Same lock as account closure: a closing account can never race a new order.
    await tx.execute(sql`select pg_advisory_xact_lock(hashtext(${'account:' + customerId}))`);
    const [buyer] = await tx.select({ status: users.status }).from(users).where(eq(users.id, customerId));
    if (buyer?.status !== 'ACTIVE') throw new DomainError('FORBIDDEN', 'الشراء غير متاح لحالة حسابك الحالية');
    const pendingClosure = await tx.execute(sql`select 1 from account_closure_requests where user_id = ${customerId} and status = 'PENDING' limit 1`);
    if (pendingClosure.rows.length) throw invalidState('عندك طلب إغلاق حساب قيد التنفيذ. ألغِه الأول لو عايز تشتري');
    // Fee engine: serialize against a pricing publication, then require a valid version (fail closed).
    await lockPricingShared(tx, 'MARKETPLACE');
    const pricing = await requireActiveVersion(tx, 'MARKETPLACE');

    const [address] = await tx.select().from(addresses).where(eq(addresses.id, d.addressId));
    if (!address || address.userId !== customerId || address.archivedAt) throw validation('عنوان التوصيل ده غير صالح. اختار عنوان تاني');
    const [gov] = await tx.select().from(governorates).where(eq(governorates.id, address.governorateId));

    // Cash on delivery has no company destination: the courier collects at the door. Every other
    // method still needs an enabled method row with at least one offered destination.
    const isCod = d.paymentMethod === 'COD';
    // PKG-WALLET-02: paying from the wallet balance — gated by wallet.topUpEnabled, no transfer destinations.
    const isWallet = d.paymentMethod === 'WALLET';
    let destinations: (typeof paymentDestinations.$inferSelect)[] = [];
    if (isCod) {
      if (!(await getSetting('orders.codEnabled', tx))) throw validation('الدفع عند الاستلام مش متاح دلوقتي');
    } else if (isWallet) {
      if (!(await getSetting('wallet.topUpEnabled', tx))) throw validation('الدفع من المحفظة مش متاح حاليًا');
    } else {
      const [method] = await tx.select().from(paymentMethods).where(eq(paymentMethods.code, d.paymentMethod));
      if (!method?.isEnabled) throw validation('طريقة الدفع دي مش متاحة دلوقتي');
      destinations = await tx
        .select()
        .from(paymentDestinations)
        .where(and(eq(paymentDestinations.methodCode, d.paymentMethod), offeredDestinations(await realMoneyEnabled(tx))))
        .orderBy(asc(paymentDestinations.sortOrder));
      if (!destinations.length) throw validation('طريقة الدفع دي مش جاهزة دلوقتي. اختار طريقة تانية');
    }

    const lines = await cartLines(tx, { userId: customerId });
    if (!lines.length) throw validation('السلة فاضية');
    // PKG-PROMO-01: the coupon comes from the request, falling back to the one stored on the cart —
    // what checkout displayed is what the order applies.
    let couponCode = d.couponCode;
    if (couponCode === undefined) {
      const [cartRow] = await tx.execute(sql`select coupon_code from carts where user_id = ${customerId} limit 1`).then((r) => r.rows as { coupon_code: string | null }[]);
      couponCode = cartRow?.coupon_code ?? undefined;
    }
    const priced = await priceLines(tx, lines.map((l) => ({ variantId: l.variantId, quantity: l.quantity, priceSeen: l.priceSeen })), address.governorateId, { couponCode: couponCode ?? null, customerId });
    // A coupon that no longer applies must never slip through silently: the customer re-confirms without it.
    if (couponCode && (priced.couponError || !priced.coupon)) throw new DomainError('CONFLICT', COUPON_INVALID_MESSAGE);

    const problems: string[] = [];
    for (const g of priced.groups) {
      if (g.lines.some((l) => l.issues.includes('NO_SHIPPING'))) problems.push(`المتجر "${g.storeName}" لا يشحن إلى ${gov?.nameAr ?? 'محافظتك'}`);
      for (const l of g.lines) {
        if (l.issues.includes('UNAVAILABLE') || l.issues.includes('SELLER_UNAVAILABLE')) problems.push(`"${l.title}" مبقاش متاح`);
        else if (l.available === 0) problems.push(`"${l.title}" المنتج خلص`);
        else if (l.issues.includes('INSUFFICIENT_STOCK')) problems.push(`الكمية اللي طلبتها من "${l.title}" مش متوفرة (المتاح ${l.available})`);
      }
    }
    if (problems.length) throw new DomainError('INVALID_STATE', problems.join('، '));
    if (priced.pricingUnavailable || priced.pricingVersionId !== pricing.id) throw new DomainError('INVALID_STATE', priced.pricingUnavailable ?? 'تعذر حساب رسوم الخدمة');
    if (d.expectedPricingVersionId && d.expectedPricingVersionId !== pricing.id) {
      throw new DomainError('CONFLICT', 'رسوم خدمة اضمن اتحدثت من وقت ما فتحت الصفحة. راجع الإجمالي الجديد وأكّد تاني');
    }
    // No self-purchase (wash sales / fake verified reviews), whatever path the cart was filled by.
    for (const g of priced.groups) {
      const own = await tx.execute(sql`select 1 from sellers s left join seller_members m on m.seller_id = s.id and m.user_id = ${customerId} and m.is_active
        where s.id = ${g.sellerId} and (s.owner_user_id = ${customerId} or m.user_id is not null) limit 1`);
      if (own.rows.length) throw new DomainError('INVALID_STATE', `مينفعش تشتري منتجات من متجرك "${g.storeName}"`);
    }
    // Batch 1.5: a NEW sale is new transactional risk for the seller too — the store owner's identity must be
    // APPROVED (legacy sellers under review keep fulfilling their EXISTING orders, but take no new ones).
    for (const g of priced.groups) {
      const ok = await tx.execute(sql`select 1 from sellers s join user_identity_verifications v on v.user_id = s.owner_user_id and v.status = 'APPROVED' where s.id = ${g.sellerId}`);
      if (!ok.rows.length) throw new DomainError('INVALID_STATE', `المتجر "${g.storeName}" مش بيستقبل طلبات جديدة حاليًا. شيل منتجاته من السلة وكمّل`);
    }
    const changedPrices = priced.groups.flatMap((g) => g.lines.filter((l) => l.issues.includes('PRICE_CHANGED')).map((l) => l.title));
    if (changedPrices.length) throw new DomainError('CONFLICT', `السعر اتغير: ${changedPrices.join('، ')}. راجع الإجمالي الجديد وأكّد تاني`);
    const { assertPilotAllowed } = await import('@/server/ops/pilot');
    const codFee = isCod ? await getSetting('orders.codFee', tx) : 0;
    const grandTotal = priced.grandTotal + codFee;
    if (isCod) {
      const codMax = await getSetting('orders.codMaxAmount', tx);
      if (grandTotal > codMax) throw validation(`الدفع عند الاستلام متاح للطلبات حتى ${formatEGP(codMax)} بس. اختار طريقة دفع تانية`);
    }
    await assertPilotAllowed(tx, customerId, 'ORDER', grandTotal);
    if (grandTotal !== d.expectedTotal) {
      // Never silently charge an old or new amount: the buyer must see and confirm the changed total.
      throw new DomainError('CONFLICT', `الإجمالي اتغير من ${formatEGP(d.expectedTotal)} إلى ${formatEGP(grandTotal)} (الشحن أو رسوم الخدمة اتغيرت). راجع وأكّد تاني`);
    }

    const windowHours = await getSetting('payments.paymentWindowHours', tx);
    const dueAt = new Date(Date.now() + windowHours * 3600_000);
    const shippingAddress = {
      recipientName: address.recipientName,
      phone: address.phone,
      governorateId: address.governorateId,
      governorate: gov?.nameAr,
      city: address.city,
      district: address.district,
      street: address.street,
      building: address.building,
      floor: address.floor,
      apartment: address.apartment,
      landmark: address.landmark,
    };
    const [order] = await tx
      .insert(orders)
      .values({
        customerId,
        status: 'PENDING_PAYMENT',
        shippingAddress,
        governorateId: address.governorateId,
        merchandiseTotal: priced.merchandiseTotal,
        shippingTotal: priced.shippingTotal,
        discountTotal: priced.discountTotal,
        buyerFeeTotal: priced.buyerFeeTotal,
        codFee,
        grandTotal,
        economicSnapshot: {
          version: 2,
          currency: 'EGP',
          feeBasis: 'PRODUCT_VALUE_EXCL_SHIPPING',
          feeEngine: { pricingVersionId: pricing.id, pricingVersionNo: pricing.versionNo, model: 'MARKETPLACE', feeUnit: 'SELLER_SUB_ORDER' },
          feeRounding: 'TOTAL_HALF_UP__BUYER_HALF_UP__SELLER_REMAINDER',
          buyerFeeTotal: priced.buyerFeeTotal,
          sellerFeeTotal: priced.sellerFeeTotal,
          codFee,
          shippingPayer: 'BUYER',
          shippingPayee: 'SELLER_FULFILMENT',
          shippingInputs: { governorateId: address.governorateId, perSeller: priced.groups.map((g) => ({ sellerId: g.sellerId, fee: g.shippingFee, free: g.freeShippingApplied })) },
          discounts: priced.coupon
            ? { total: priced.coupon.discountTotal, customerValue: priced.coupon.customerValue, funder: priced.coupon.funder, code: priced.coupon.code, couponId: priced.coupon.couponId }
            : { total: 0, funder: null },
          termsVersions: { buyerTerms: await currentLegalVersion(tx, 'BUYER_TERMS'), feesPolicy: await currentLegalVersion(tx, 'FEES_POLICY'), termsOfUse: await currentLegalVersion(tx, 'TERMS_OF_USE') },
          acceptedAt: new Date().toISOString(),
        },
        paymentMethod: d.paymentMethod,
        paymentDueAt: dueAt,
        checkoutKey: d.checkoutKey,
        customerNote: d.note || null,
      })
      .returning();
    await transitionNew(tx, actor, 'order', order.id, 'PENDING_PAYMENT');

    for (const [i, g] of priced.groups.entries()) {
      let commissionTotal = 0;
      const itemRows: (typeof orderItems.$inferInsert)[] = [];
      // Snapshot the seller's voluntary return policy as shown at purchase time (immune to later edits).
      const [store] = await tx.select().from(stores).where(eq(stores.sellerId, g.sellerId));
      const policyProducts = await tx.select().from(products).where(inArray(products.id, g.lines.map((l) => l.productId)));
      const legalNoticeVersion = await currentLegalVersion(tx, 'RETURNS_POLICY');
      const q = g.quote!;
      const buyerFee = q.result.buyer;
      const sellerFee = q.result.seller;
      commissionTotal = q.result.total;
      const refundPolicyVersion = await currentLegalVersion(tx, 'RETURNS_POLICY');
      const pricingSnapshot = marketplaceSnapshot(q, {
        shipping: g.shippingFee ?? 0,
        categoryByLine: Object.fromEntries(g.lines.map((l) => [l.variantId, l.categoryId])),
        refundPolicyVersion,
      });
      for (const l of g.lines) {
        const lf = q.result.lines.find((x) => x.key === l.variantId)!;
        itemRows.push({
          sellerOrderId: '',
          productId: l.productId,
          variantId: l.variantId,
          titleSnapshot: l.title,
          variantLabel: l.variantLabel,
          skuSnapshot: l.sku,
          conditionSnapshot: l.condition,
          imageFileId: l.imageFileId,
          categoryIdSnapshot: l.categoryId,
          unitPrice: l.unitPrice,
          quantity: l.quantity,
          lineTotal: l.lineTotal,
          commissionRuleId: null,
          commissionBps: effectiveBps(lf.total, l.lineTotal),
          commissionAmount: lf.total,
          buyerFeeAmount: lf.buyer,
          sellerFeeAmount: lf.seller,
          economicClass: lf.economicClass,
          pricingVersionId: pricing.id,
          returnPolicySnapshot: { ...listingReturnPolicy(policyProducts.find((x) => x.id === l.productId)!, store), legalNoticeVersion },
        });
      }
      // PKG-PROMO-01: gross is what the buyer pays for the sub-order (after the coupon); a
      // PLATFORM-funded discount is added back to the seller's net (the platform absorbs it).
      const platformDiscount = priced.coupon?.funder === 'PLATFORM' ? g.discount : 0;
      const gross = g.merchandiseSubtotal + (g.shippingFee ?? 0) + buyerFee - g.discount;
      const [so] = await tx
        .insert(sellerOrders)
        .values({
          orderId: order.id,
          sellerId: g.sellerId,
          suffix: SUFFIXES[i],
          status: 'PENDING_PAYMENT',
          merchandiseSubtotal: g.merchandiseSubtotal,
          shippingFee: g.shippingFee ?? 0,
          buyerFeeTotal: buyerFee,
          sellerFeeTotal: sellerFee,
          grossTotal: gross,
          discountTotal: g.discount,
          platformDiscountTotal: platformDiscount,
          commissionBasis: priced.coupon?.funder === 'SELLER' ? g.merchandiseSubtotal - g.discount : g.merchandiseSubtotal,
          commissionTotal,
          shippingPayee: 'SELLER_FULFILMENT',
          sellerNet: gross - commissionTotal + platformDiscount,
          shippingEtaMinDays: g.etaMinDays,
          shippingEtaMaxDays: g.etaMaxDays,
          processingDays: g.processingDays,
          pricingSource: 'ENGINE',
          pricingVersionId: pricing.id,
          pricingSnapshot,
        })
        .returning();
      await transitionNew(tx, actor, 'seller_order', so.id, 'PENDING_PAYMENT');
      const reservationDueAt = isCod ? new Date(Date.now() + 14 * 86400_000) : dueAt;
      for (const row of itemRows) {
        const [item] = await tx.insert(orderItems).values({ ...row, sellerOrderId: so.id }).returning({ id: orderItems.id });
        await reserve(tx, row.variantId, row.quantity, item.id, reservationDueAt);
      }
    }

    // PKG-PROMO-01: consume flash-deal quantity inside the transaction. A deal that sold out (or
    // ended) between the quote and here refuses the checkout with a re-confirm conflict — never a
    // silent reprice. A refused checkout rolls everything back (no reservation, no redemption).
    for (const g of priced.groups) {
      for (const l of g.lines) {
        if (!l.flash) continue;
        const ok = await consumeFlashQuantity(tx, l.flash.dealId, l.quantity);
        if (!ok) throw new DomainError('CONFLICT', `عرض "${l.title}" خلص أثناء إتمام الطلب. راجع السعر وأكّد تاني`);
      }
    }
    // PKG-PROMO-01: reserve the coupon under its row lock — limits, first-order rule and budget are
    // re-checked HERE (authoritative), inside the same commit as the order.
    if (couponCode && priced.coupon) {
      await reserveCoupon(tx, {
        code: couponCode,
        customerId,
        orderId: order.id,
        discountPiastres: Math.max(1, priced.coupon.customerValue),
        orderMerchTotal: priced.merchandiseTotal,
      });
    }

    // Product Condition Freeze for documented used items (the buyer accepts the listing as documented).
    const { freezeOrderConditions } = await import('@/server/modules/used/snapshots');
    await freezeOrderConditions(tx, order.id);

    const [payment] = await tx
      .insert(payments)
      .values({
        orderId: order.id,
        payerUserId: customerId,
        isTest: !(await realMoneyEnabled(tx)),
        method: d.paymentMethod,
        status: isCod ? 'COD_PENDING' : 'AWAITING_PAYMENT',
        destinationId: isCod || isWallet ? null : destinations[0].id,
        destinationSnapshot: isCod || isWallet ? [] : destinations.map((x) => ({ label: x.label, details: x.details, instructions: x.instructionsAr, isTest: x.isTest })),
        amountDue: order.grandTotal,
        dueAt,
      })
      .returning();
    await transitionNew(tx, actor, 'payment', payment.id, isCod ? 'COD_PENDING' : 'AWAITING_PAYMENT');
    await clearVariants(tx, customerId, lines.map((l) => l.variantId));
    // PKG-PROMO-01: the applied coupon leaves the cart with the items.
    if (couponCode) await tx.execute(sql`update carts set coupon_code = null where user_id = ${customerId}`);
    // Cash-on-delivery orders cannot expire unpaid — fulfilment starts at once, below.
    if (!isCod && !isWallet) await enqueueJob(tx, 'orders.expire', { orderId: order.id }, { runAt: new Date(dueAt.getTime() + 60_000) });
    // PKG-WALLET-02: wallet payment settles inside this transaction (fails loudly and rolls back on low balance).
    if (isWallet) {
      const { payOrderWithWallet } = await import('@/server/modules/finance/wallet-spend');
      await payOrderWithWallet(tx, actor, order, payment);
    }
    if (isCod) {
      // No money has moved and no ledger entry exists yet: the courier company's cash is a receivable
      // recorded only when staff confirm the remittance (two people). Stock stays RESERVED until delivery.
      const { moveOrderTo } = await import('@/server/modules/payments/service');
      const { sellerOrders: sos } = await moveOrderTo(tx, actor, order.id, 'PAID');
      const confirmHours = await getSetting('sla.sellerConfirmHours', tx);
      const grace = await getSetting('sla.shipGraceDays', tx);
      const nowMs = Date.now();
      for (const so of sos) {
        await tx
          .update(sellerOrders)
          .set({ sellerResponseDueAt: new Date(nowMs + confirmHours * 3600_000), shipByDueAt: new Date(nowMs + ((so.processingDays ?? 2) + grace) * 86400_000) })
          .where(eq(sellerOrders.id, so.id));
        const [st] = await tx.select({ ownerUserId: sellers.ownerUserId }).from(sellers).where(eq(sellers.id, so.sellerId));
        await notify(tx, { event: 'SELLER_NEW_ORDER', userIds: [st.ownerUserId], vars: { order: `${order.number}-${so.suffix}`, amount: formatEGP(so.grossTotal) }, link: `/seller/orders/${so.id}`, dedupeKey: `so:${so.id}:paid` });
      }
    }
    await audit(tx, actor, { action: 'order.placed', entityType: 'order', entityId: order.id, newValues: { number: order.number, grandTotal: order.grandTotal, sellers: priced.groups.length, cod: isCod } });
    await notify(tx, {
      event: 'ORDER_CREATED',
      userIds: [customerId],
      vars: { order: order.number, amount: formatEGP(order.grandTotal), due: dueAt.toLocaleString('ar-EG-u-nu-latn') },
      link: `/account/orders/${order.id}`,
    });
    return { order, created: true };
  });
}

async function transitionNew(tx: DbOrTx, actor: Actor, entity: string, id: string, to: string) {
  const { recordTransition } = await import('@/server/audit/audit');
  await recordTransition(tx, actor, entity, id, null, to);
}

/** Cancel / expire an unpaid order: payment closed, sub-orders cancelled, reservations released. */
async function closeUnpaid(tx: DbOrTx, actor: Actor, orderId: string, paymentTo: 'EXPIRED' | 'CANCELLED', reason: string) {
  const [order] = await tx.select().from(orders).where(eq(orders.id, orderId)).for('update');
  if (!order) throw notFound('الطلب');
  if (order.status !== 'PENDING_PAYMENT') return false;
  const [payment] = await tx.select().from(payments).where(eq(payments.orderId, orderId)).for('update');
  if (payment && !['AWAITING_PAYMENT', 'REJECTED'].includes(payment.status)) return false;
  if (payment) {
    await transition(tx, actor, paymentMachine, payment.id, payment.status, paymentTo, reason);
    await tx.update(payments).set({ status: paymentTo }).where(eq(payments.id, payment.id));
  }
  await transition(tx, actor, orderMachine, order.id, order.status, 'CANCELLED', reason);
  await tx.update(orders).set({ status: 'CANCELLED', cancelledAt: new Date(), cancelReason: reason }).where(eq(orders.id, order.id));
  const sos = await tx.select().from(sellerOrders).where(eq(sellerOrders.orderId, order.id)).for('update');
  // PKG-PROMO-01: an unpaid cancellation releases the coupon reservation (the usage goes back).
  await releaseRedemption(tx, order.id);
  for (const so of sos) {
    await transition(tx, actor, sellerOrderMachine, so.id, so.status, 'CANCELLED', reason);
    await tx
      .update(sellerOrders)
      .set({ status: 'CANCELLED', cancelledAt: new Date(), cancelReason: reason, cancelledBy: actor.userId, cancelReasonCode: paymentTo === 'EXPIRED' ? 'PAYMENT_FAILURE' : 'BUYER_REQUEST', cancellationRequestedAt: null })
      .where(eq(sellerOrders.id, so.id));
    const items = await tx.select({ id: orderItems.id }).from(orderItems).where(eq(orderItems.sellerOrderId, so.id));
    for (const it of items) await releaseReservation(tx, it.id, paymentTo === 'EXPIRED' ? 'EXPIRED' : 'RELEASED');
    await tx
      .update(cancellationRequests)
      .set({ status: 'ACCEPTED', decidedAt: new Date(), decisionNote: reason })
      .where(and(eq(cancellationRequests.sellerOrderId, so.id), eq(cancellationRequests.status, 'PENDING')));
  }
  await audit(tx, actor, { action: paymentTo === 'EXPIRED' ? 'order.expired' : 'order.cancelled_unpaid', entityType: 'order', entityId: order.id, reason });
  return true;
}

export async function cancelUnpaidOrder(actor: Actor, orderId: string) {
  const userId = requireUser(actor);
  return db.transaction(async (tx) => {
    const [o] = await tx.select({ customerId: orders.customerId }).from(orders).where(eq(orders.id, orderId));
    if (!o) throw notFound('الطلب');
    if (o.customerId !== userId) throw forbidden();
    const ok = await closeUnpaid(tx, actor, orderId, 'CANCELLED', 'ألغى العميل الطلب قبل الدفع');
    if (!ok) throw invalidState('مينفعش تلغي الطلب بعد ما بعت إثبات الدفع. تواصل مع الدعم');
  });
}

/** Job: expire orders whose payment window passed without a proof under review. */
export async function expireOrder(orderId: string) {
  return db.transaction(async (tx) => {
    const [o] = await tx.select().from(orders).where(eq(orders.id, orderId));
    if (!o || o.status !== 'PENDING_PAYMENT') return false;
    const [p] = await tx.select().from(payments).where(eq(payments.orderId, orderId));
    if (p && p.dueAt > new Date()) {
      await enqueueJob(tx, 'orders.expire', { orderId }, { runAt: new Date(p.dueAt.getTime() + 60_000) });
      return false;
    }
    return closeUnpaid(tx, SYSTEM_ACTOR, orderId, 'EXPIRED', 'انتهت مهلة الدفع');
  });
}

export async function expireOverdueOrders(now = new Date()) {
  const due = await db
    .select({ id: orders.id })
    .from(orders)
    .innerJoin(payments, eq(payments.orderId, orders.id))
    .where(and(eq(orders.status, 'PENDING_PAYMENT'), inArray(payments.status, ['AWAITING_PAYMENT', 'REJECTED']), lte(payments.dueAt, now)));
  let n = 0;
  for (const o of due) if (await expireOrder(o.id)) n++;
  return n;
}

/** Recompute the parent order status from its sub-orders after fulfilment events. */
export async function syncParentStatus(tx: DbOrTx, actor: Actor, orderId: string) {
  const [order] = await tx.select().from(orders).where(eq(orders.id, orderId)).for('update');
  const sos = await tx.select({ status: sellerOrders.status }).from(sellerOrders).where(eq(sellerOrders.orderId, orderId));
  const to = deriveParentStatus(sos.map((s) => s.status));
  if (to && to !== order.status && orderMachine.can(order.status, to)) {
    await transition(tx, actor, orderMachine, order.id, order.status, to);
    await tx.update(orders).set({ status: to, ...(to === 'CANCELLED' ? { cancelledAt: new Date() } : { completedAt: new Date() }) }).where(eq(orders.id, order.id));
  }
}

/**
 * Parent status from its sub-orders. Mixed outcomes stay explicit: a cancelled or failed sub-order is
 * never presented as successfully completed. Returns null while any sub-order is still in progress.
 */
export function deriveParentStatus(statuses: string[]): OrderStatus | null {
  if (!statuses.length) return null;
  const finalStates = ['COMPLETED', 'CANCELLED', 'DELIVERY_FAILED'];
  if (statuses.every((s) => s === 'CANCELLED')) return 'CANCELLED';
  if (!statuses.every((s) => finalStates.includes(s))) return null;
  if (statuses.every((s) => s === 'COMPLETED')) return 'COMPLETED';
  if (statuses.some((s) => s === 'COMPLETED')) return 'PARTIALLY_COMPLETED';
  return 'CLOSED_UNFULFILLED';
}

/* ───────── Reads (ownership enforced) ───────── */

export async function customerOrders(userId: string, page = 1) {
  return db.select().from(orders).where(eq(orders.customerId, userId)).orderBy(desc(orders.placedAt)).limit(20).offset((page - 1) * 20);
}

export async function orderForCustomer(actor: Actor, orderId: string) {
  const userId = requireUser(actor);
  const [order] = await db.select().from(orders).where(eq(orders.id, orderId));
  if (!order) throw notFound('الطلب');
  if (order.customerId !== userId) throw forbidden();
  return loadOrderGraph(order);
}

export async function loadOrderGraph(order: typeof orders.$inferSelect) {
  const sos = await db
    .select({ so: sellerOrders, storeName: stores.name, storeSlug: stores.slug })
    .from(sellerOrders)
    .innerJoin(stores, eq(stores.sellerId, sellerOrders.sellerId))
    .where(eq(sellerOrders.orderId, order.id))
    .orderBy(asc(sellerOrders.suffix));
  const items = sos.length ? await db.select().from(orderItems).where(inArray(orderItems.sellerOrderId, sos.map((s) => s.so.id))) : [];
  const [payment] = await db.select().from(payments).where(eq(payments.orderId, order.id));
  const [customer] = await db.select({ id: users.id, fullName: users.fullName, email: users.email, phone: users.phone }).from(users).where(eq(users.id, order.customerId));
  return { order, payment: payment ?? null, customer, sellerOrders: sos.map((s) => ({ ...s, items: items.filter((i) => i.sellerOrderId === s.so.id) })) };
}

export type PaymentMethodLabel = Record<PaymentMethodCode, string>;
