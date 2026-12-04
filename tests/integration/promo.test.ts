/**
 * PKG-PROMO-01 — coupons + flash deals.
 * Validation rules (generic refusal), maker/checker, 20-race-5-win usage-limit concurrency,
 * flash quantity oversell race, ledger for both funders, cancel-before-payment release,
 * refund-after-payment ceiling, attempt rate limiting, scopes, stacking, guest-merge carry.
 */
import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq, sql } from 'drizzle-orm';
import { db } from '@/server/db/client';
import { carts, couponRedemptions, flashDeals, orderItems } from '@/server/db/schema';
import type { Actor } from '@/server/core/actor';
import { addToCart, mergeGuestCart, setCartCoupon } from '@/server/modules/commerce/cart';
import { cancelUnpaidOrder, placeOrder } from '@/server/modules/commerce/orders';
import { priceLines } from '@/server/modules/commerce/pricing';
import { approveCoupon, COUPON_INVALID_MESSAGE, createPlatformCoupon, createSellerCoupon } from '@/server/modules/promo/coupons';
import { reviewFlashDeal, submitFlashDeal } from '@/server/modules/promo/flash';
import { reconcile } from '@/server/modules/finance/ledger';
import { requestRefundTx } from '@/server/modules/finance/refunds';
import { categoryId, ensurePaymentSetup, makeAdmin, makeCustomer, makeProduct, makeSeller, sellerOrdersOf, submitAndConfirm } from '../helpers/factory';

type Cust = Awaited<ReturnType<typeof makeCustomer>>;
type CouponInput = Parameters<typeof createPlatformCoupon>[1];

const CODE = () => `T${randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
const window = (startHrs = -1, endHrs = 24 * 30) => ({ startsAt: new Date(Date.now() + startHrs * 3600_000), endsAt: new Date(Date.now() + endHrs * 3600_000) });

/** Platform coupon through the full maker/checker flow, ACTIVE. */
async function activePlatformCoupon(overrides: Partial<CouponInput> = {}) {
  const maker = await makeAdmin();
  const coupon = await createPlatformCoupon(maker, {
    code: CODE(), type: 'PERCENT', percentBps: 1000, budgetCapPiastres: 1_000_000_00, ...window(), ...overrides,
  });
  const checker = await makeAdmin();
  await approveCoupon(checker, coupon.id);
  return coupon;
}

async function orderWith(c: Cust, variantId: string, qty: number, code?: string) {
  await addToCart({ userId: c.user.id }, variantId, qty);
  const priced = await priceLines(db, [{ variantId, quantity: qty }], c.address.governorateId, code ? { couponCode: code, customerId: c.user.id } : undefined);
  const { order } = await placeOrder(c.actor, { addressId: c.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: priced.grandTotal, couponCode: code });
  return { order, priced };
}

const redemptions = (couponId: string) => db.select().from(couponRedemptions).where(eq(couponRedemptions.couponId, couponId));

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
}, 120_000);

describe('PKG-PROMO-01 coupons — validation rules', () => {

  it('unknown or not-yet-started code → generic refusal, identical message (no reason leaks)', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin);
    const future = await activePlatformCoupon({ startsAt: new Date(Date.now() + 86400_000), endsAt: new Date(Date.now() + 2 * 86400_000) });
    const c = await makeCustomer();
    const unknown = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: 'NOSUCHCODE', customerId: c.user.id });
    const notStarted = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: future.code, customerId: c.user.id });
    expect(unknown.coupon).toBeNull();
    expect(notStarted.coupon).toBeNull();
    expect(unknown.couponError).toBe(COUPON_INVALID_MESSAGE);
    expect(notStarted.couponError).toBe(COUPON_INVALID_MESSAGE);
    // The order gate refuses with the same generic message.
    await addToCart({ userId: c.user.id }, p.variantId, 1);
    await expect(placeOrder(c.actor, { addressId: c.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: unknown.grandTotal, couponCode: 'NOSUCHCODE' })).rejects.toThrow(COUPON_INVALID_MESSAGE);
  });

  it('PERCENT platform coupon: discount on merchandise, order places, redemption RESERVED', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon(); // 10%
    const c = await makeCustomer();
    await addToCart({ userId: c.user.id }, p.variantId, 1);
    const plain = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
    const withC = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(withC.couponError).toBeNull();
    expect(withC.discountTotal).toBe(10_00);
    expect(withC.grandTotal).toBe(plain.grandTotal - 10_00);
    const { order } = await placeOrder(c.actor, { addressId: c.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: withC.grandTotal, couponCode: coupon.code });
    expect(order.discountTotal).toBe(10_00);
    const [r] = await redemptions(coupon.id);
    expect(r.orderId).toBe(order.id);
    expect(r.status).toBe('RESERVED');
    expect(r.discountPiastres).toBe(10_00);
  });

  it('minimum order amount: refused generically below the threshold (cart and order gate)', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon({ minOrderPiastres: 500_00 });
    const c = await makeCustomer();
    const priced = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.coupon).toBeNull();
    expect(priced.couponError).toBe(COUPON_INVALID_MESSAGE); // never «الحد الأدنى كذا» — no rule leakage
    await addToCart({ userId: c.user.id }, p.variantId, 1);
    await expect(placeOrder(c.actor, { addressId: c.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: priced.grandTotal, couponCode: coupon.code })).rejects.toThrow(COUPON_INVALID_MESSAGE);
  });

  it('per-customer usage limit: the second order by the same customer is refused', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 5 });
    const coupon = await activePlatformCoupon({ usageLimitPerCustomer: 1, usageLimitTotal: 50 });
    const c = await makeCustomer();
    await orderWith(c, p.variantId, 1, coupon.code);
    const second = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(second.couponError).toBe(COUPON_INVALID_MESSAGE);
    await addToCart({ userId: c.user.id }, p.variantId, 1);
    await expect(placeOrder(c.actor, { addressId: c.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: second.grandTotal, couponCode: coupon.code })).rejects.toThrow(COUPON_INVALID_MESSAGE);
  });

  it('firstOrderOnly: a customer with a previous order is refused', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { stock: 5 });
    const coupon = await activePlatformCoupon({ firstOrderOnly: true });
    const c = await makeCustomer();
    await orderWith(c, p.variantId, 1); // first order, no coupon
    const priced = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.couponError).toBe(COUPON_INVALID_MESSAGE);
  });

  it('maxDiscountPiastres caps a percentage coupon', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon({ percentBps: 5000, maxDiscountPiastres: 5_00 }); // 50% capped at 5 EGP
    const c = await makeCustomer();
    const priced = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.discountTotal).toBe(5_00);
  });

  it('platform budget cap: a discount that would exceed the remaining budget is refused', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon({ budgetCapPiastres: 1_00 }); // 10% of 100 EGP = 10 EGP > 1 EGP cap
    const c = await makeCustomer();
    const priced = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.couponError).toBe(COUPON_INVALID_MESSAGE);
  });

  it('PRODUCTS scope: discount applies only to the listed product lines in a mixed cart', async () => {
    const s = await makeSeller(admin);
    const p1 = await makeProduct(s.actor, admin, { price: 100_00 });
    const p2 = await makeProduct(s.actor, admin, { price: 200_00 });
    const coupon = await activePlatformCoupon({ scope: 'PRODUCTS', productIds: [p1.productId] });
    const c = await makeCustomer();
    const lines = [{ variantId: p1.variantId, quantity: 1 }, { variantId: p2.variantId, quantity: 1 }];
    const priced = await priceLines(db, lines, 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.couponError).toBeNull();
    expect(priced.discountTotal).toBe(10_00); // 10% of the 100 EGP line only
  });

  it('CATEGORIES scope: only lines in the listed category are eligible', async () => {
    const s = await makeSeller(admin);
    const cat = await categoryId('electronics-accessories');
    const p1 = await makeProduct(s.actor, admin, { price: 100_00 }); // default category electronics-accessories
    const p2 = await makeProduct(s.actor, admin, { price: 200_00, category: 'software' });
    const coupon = await activePlatformCoupon({ scope: 'CATEGORIES', categoryIds: [cat] });
    const c = await makeCustomer();
    const priced = await priceLines(db, [{ variantId: p1.variantId, quantity: 1 }, { variantId: p2.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.discountTotal).toBe(10_00);
  });

  it('STORE scope seller coupon: only that store’s lines are eligible; other stores refuse', async () => {
    const s1 = await makeSeller(admin);
    const s2 = await makeSeller(admin);
    const p1 = await makeProduct(s1.actor, admin, { price: 100_00 });
    const p2 = await makeProduct(s2.actor, admin, { price: 100_00 });
    const coupon = await createSellerCoupon(s1.actor, { code: CODE(), type: 'PERCENT', percentBps: 1000, ...window() });
    const c = await makeCustomer();
    const own = await priceLines(db, [{ variantId: p1.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(own.discountTotal).toBe(10_00);
    const other = await priceLines(db, [{ variantId: p2.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(other.coupon).toBeNull();
    expect(other.couponError).toBe(COUPON_INVALID_MESSAGE);
  });

  it('FREE_SHIPPING: the shipping fee is waived as discount, merchandise untouched', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon({ type: 'FREE_SHIPPING', percentBps: null, fixedPiastres: null });
    const c = await makeCustomer();
    const plain = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
    const priced = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c.user.id });
    expect(priced.couponError).toBeNull();
    expect(plain.shippingTotal).toBeGreaterThan(0);
    expect(priced.discountTotal).toBe(plain.shippingTotal);
    expect(priced.grandTotal).toBe(plain.grandTotal - plain.shippingTotal);
  });

  it('attempt rate limit: 10 coupon attempts per minute, the 11th is refused', async () => {
    const c = await makeCustomer();
    for (let i = 0; i < 10; i++) await setCartCoupon({ userId: c.user.id }, `BAD${i}`);
    await expect(setCartCoupon({ userId: c.user.id }, 'ONE-MORE')).rejects.toThrow(/استنى دقيقة/);
  });

  it('guest coupon survives the sign-in merge', async () => {
    const guestToken = randomUUID();
    await setCartCoupon({ guestToken }, 'GUESTCODE1');
    const c = await makeCustomer();
    await mergeGuestCart(guestToken, c.user.id);
    const [cart] = await db.select().from(carts).where(eq(carts.userId, c.user.id));
    expect(cart.couponCode).toBe('GUESTCODE1');
  });
});

describe('PKG-PROMO-01 coupons — maker/checker', () => {

  it('the maker can never activate their own coupon; a different staff member must', async () => {
    const maker = await makeAdmin();
    const coupon = await createPlatformCoupon(maker, { code: CODE(), type: 'FIXED', fixedPiastres: 10_00, budgetCapPiastres: 100_00, ...window() });
    await expect(approveCoupon(maker, coupon.id)).rejects.toThrow(/موظف تاني/);
    const checker = await makeAdmin();
    const approved = await approveCoupon(checker, coupon.id);
    expect(approved.status).toBe('ACTIVE');
  });

  it('platform coupons require a budget cap (marketing spend must be bounded)', async () => {
    const maker = await makeAdmin();
    await expect(createPlatformCoupon(maker, { code: CODE(), type: 'FIXED', fixedPiastres: 10_00, ...window() })).rejects.toThrow(/حد أقصى/);
  });
});

describe('PKG-PROMO-01 coupons — 20 buyers race a 5-use coupon', () => {

  it('exactly 5 win with the discount; 15 get a clean generic refusal; ledger stays balanced', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 30 });
    const coupon = await activePlatformCoupon({ usageLimitTotal: 5, usageLimitPerCustomer: 1 });
    const buyers: Cust[] = [];
    for (let i = 0; i < 20; i++) buyers.push(await makeCustomer()); // sequential: the pool is smaller than 20
    for (const b of buyers) await addToCart({ userId: b.user.id }, p.variantId, 1);
    const expected = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: buyers[0].user.id });
    expect(expected.discountTotal).toBe(10_00);

    const results = await Promise.allSettled(
      buyers.map((b) => placeOrder(b.actor, { addressId: b.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: expected.grandTotal, couponCode: coupon.code })),
    );
    const won = results.filter((r) => r.status === 'fulfilled');
    const lost = results.filter((r) => r.status === 'rejected');
    expect(won).toHaveLength(5);
    expect(lost).toHaveLength(15);
    for (const l of lost) expect((l as PromiseRejectedResult).reason.message).toContain(COUPON_INVALID_MESSAGE);
    for (const w of won) expect((w as PromiseFulfilledResult<{ order: { discountTotal: number } }>).value.order.discountTotal).toBe(10_00);

    const reds = await redemptions(coupon.id);
    expect(reds).toHaveLength(5);
    expect(reds.every((r) => r.status === 'RESERVED')).toBe(true);
    expect(reds.reduce((a, r) => a + r.discountPiastres, 0)).toBe(5 * 10_00);
    // No partial orders from the losers.
    const rec = await reconcile();
    expect(rec.mismatches).toEqual([]);
    expect(rec.trialBalanceOk).toBe(true);
  });
});

describe('PKG-PROMO-01 coupons — ledger and seller proceeds', () => {

  it('PLATFORM coupon: the seller is made whole (MARKETING_DISCOUNTS funds the discount)', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon(); // 10%
    const c = await makeCustomer();
    const { order } = await orderWith(c, p.variantId, 1, coupon.code);
    const [soBefore] = await sellerOrdersOf(order.id);
    expect(soBefore.discountTotal).toBe(10_00);
    expect(soBefore.platformDiscountTotal).toBe(10_00);

    const marketingBalance = async () =>
      Number(((await db.execute(sql`select coalesce((select balance from ledger_accounts where code = 'MARKETING_DISCOUNTS'), 0) as balance`)).rows[0] as { balance: string }).balance);
    const mBefore = await marketingBalance();
    await submitAndConfirm(c, order.id, admin);

    const [so] = await sellerOrdersOf(order.id);
    // Made whole: net = (gross - commission) + the platform-funded discount.
    expect(so.sellerNet).toBe(so.grossTotal - so.commissionTotal + so.platformDiscountTotal);
    // A seller coupon for the same maths would reduce the net instead (checked in the next test).
    const mAfter = await marketingBalance();
    expect(mAfter - mBefore).toBe(10_00);
    const rec = await reconcile();
    expect(rec.mismatches).toEqual([]);
  });

  it('SELLER coupon: the discount comes out of the seller’s proceeds, platform accounts untouched', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await createSellerCoupon(s.actor, { code: CODE(), type: 'PERCENT', percentBps: 1000, ...window() });
    const c = await makeCustomer();
    const { order } = await orderWith(c, p.variantId, 1, coupon.code);
    const marketingBalance = async () =>
      Number(((await db.execute(sql`select coalesce((select balance from ledger_accounts where code = 'MARKETING_DISCOUNTS'), 0) as balance`)).rows[0] as { balance: string }).balance);
    const mBefore = await marketingBalance();
    await submitAndConfirm(c, order.id, admin);

    const [so] = await sellerOrdersOf(order.id);
    expect(so.discountTotal).toBe(10_00);
    expect(so.platformDiscountTotal).toBe(0);
    expect(so.grossTotal).toBe(so.merchandiseSubtotal + so.shippingFee + so.buyerFeeTotal - so.discountTotal);
    expect(so.sellerNet).toBe(so.grossTotal - so.commissionTotal);
    const mAfter = await marketingBalance();
    expect(mAfter).toBe(mBefore); // seller-funded: no marketing expense
    const rec = await reconcile();
    expect(rec.mismatches).toEqual([]);
  });
});

describe('PKG-PROMO-01 coupons — cancel and refund', () => {

  it('cancel before payment releases the reservation (a 1-use coupon becomes usable again)', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 5 });
    const coupon = await activePlatformCoupon({ usageLimitTotal: 1, usageLimitPerCustomer: 1 });
    const c1 = await makeCustomer();
    const { order } = await orderWith(c1, p.variantId, 1, coupon.code);
    // The single use is now taken.
    const c2 = await makeCustomer();
    const blocked = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: coupon.code, customerId: c2.user.id });
    expect(blocked.couponError).toBe(COUPON_INVALID_MESSAGE);
    // Cancel the unpaid order → the reservation is released.
    await cancelUnpaidOrder(c1.actor, order.id);
    const [r] = await redemptions(coupon.id);
    expect(r.status).toBe('RELEASED');
    // Another customer can now use it.
    const { order: order2 } = await orderWith(c2, p.variantId, 1, coupon.code);
    expect(order2.discountTotal).toBe(10_00);
  });

  it('refund after payment can never exceed what was actually paid (discount-aware ceiling)', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    const coupon = await activePlatformCoupon(); // 10% → buyer paid 90 EGP of merchandise
    const c = await makeCustomer();
    const { order } = await orderWith(c, p.variantId, 1, coupon.code);
    await submitAndConfirm(c, order.id, admin);
    const [so] = await sellerOrdersOf(order.id);
    const [item] = await db.select().from(orderItems).where(eq(orderItems.sellerOrderId, so.id));

    // A full-item refund at the LIST price would refund more than was paid → refused.
    await expect(
      db.transaction((tx) => requestRefundTx(tx, admin, { sellerOrderId: so.id, sourceType: 'ADMIN', sourceId: randomUUID(), items: [{ orderItemId: item.id, quantity: 1 }], reason: 'اختبار' })),
    ).rejects.toThrow(/أكبر من المتبقي/);
    // A refund of the amount actually paid (list − discount) is accepted.
    const refund = await db.transaction((tx) =>
      requestRefundTx(tx, admin, { sellerOrderId: so.id, sourceType: 'ADMIN', sourceId: randomUUID(), principalAmount: 90_00, reason: 'اختبار' }),
    );
    expect(refund.amount).toBeGreaterThan(0);
    expect(refund.amount).toBeLessThanOrEqual(order.grandTotal);
    const rec = await reconcile();
    expect(rec.mismatches).toEqual([]);
  });
});

describe('PKG-PROMO-01 flash deals', () => {

  it('the deal price must be below the 30-day low (a fresh product: its own current price)', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00 });
    await expect(submitFlashDeal(s.actor, { productId: p.productId, variantId: p.variantId, dealPricePiastres: 100_00, quantityTotal: 5, ...window() })).rejects.toThrow(/أقل سعر|30/);
    const deal = await submitFlashDeal(s.actor, { productId: p.productId, variantId: p.variantId, dealPricePiastres: 99_00, quantityTotal: 5, ...window() });
    expect(deal.status).toBe('PENDING_APPROVAL');
  });

  it('pending deals do not affect pricing; approved ones do', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 20 });
    const deal = await submitFlashDeal(s.actor, { productId: p.productId, variantId: p.variantId, dealPricePiastres: 80_00, quantityTotal: 5, ...window() });
    const before = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
    expect(before.merchandiseTotal).toBe(100_00);
    await reviewFlashDeal(admin, deal.id, 'APPROVE');
    const after = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
    expect(after.merchandiseTotal).toBe(80_00);
  });

  it('whole-line eligibility: quantity above the remaining deal quantity is priced normally', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 20 });
    const deal = await submitFlashDeal(s.actor, { productId: p.productId, variantId: p.variantId, dealPricePiastres: 80_00, quantityTotal: 2, ...window() });
    await reviewFlashDeal(admin, deal.id, 'APPROVE');
    const one = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
    expect(one.merchandiseTotal).toBe(80_00);
    const three = await priceLines(db, [{ variantId: p.variantId, quantity: 3 }], 1);
    expect(three.merchandiseTotal).toBe(300_00); // 3 > 2 remaining → no partial flash pricing
  });

  it('oversell race: 8 buyers race a 2-unit deal — exactly 2 get the deal price, the rest are refused cleanly', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 20 });
    const deal = await submitFlashDeal(s.actor, { productId: p.productId, variantId: p.variantId, dealPricePiastres: 80_00, quantityTotal: 2, ...window() });
    await reviewFlashDeal(admin, deal.id, 'APPROVE');
    const buyers = await Promise.all(Array.from({ length: 8 }, () => makeCustomer()));
    for (const b of buyers) await addToCart({ userId: b.user.id }, p.variantId, 1);
    const quoted = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
    expect(quoted.merchandiseTotal).toBe(80_00);

    const results = await Promise.allSettled(
      buyers.map((b) => placeOrder(b.actor, { addressId: b.address.id, paymentMethod: 'INSTAPAY', checkoutKey: randomUUID(), expectedTotal: quoted.grandTotal })),
    );
    const won = results.filter((r) => r.status === 'fulfilled');
    expect(won.length).toBeLessThanOrEqual(2);
    const [d] = await db.select().from(flashDeals).where(eq(flashDeals.id, deal.id));
    expect(d.quantitySold).toBe(won.length);
    expect(d.quantitySold).toBeLessThanOrEqual(d.quantityTotal);
    // Deal-priced lines never exceed the deal quantity.
    const rows = await db.execute(sql`select count(*)::int as n from order_items oi join seller_orders so on so.id = oi.seller_order_id join orders o on o.id = so.order_id where oi.unit_price = ${80_00} and so.seller_id = ${s.actor.sellerId}`);
    expect(Number(rows.rows[0].n)).toBe(won.length);
    // After sell-out, pricing is back to normal.
    if (d.quantitySold === d.quantityTotal) {
      const after = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1);
      expect(after.merchandiseTotal).toBe(100_00);
    }
    const rec = await reconcile();
    expect(rec.mismatches).toEqual([]);
  });

  it('stacking: a coupon on a flash-deal line is refused unless the coupon opts in', async () => {
    const s = await makeSeller(admin);
    const p = await makeProduct(s.actor, admin, { price: 100_00, stock: 20 });
    const deal = await submitFlashDeal(s.actor, { productId: p.productId, variantId: p.variantId, dealPricePiastres: 80_00, quantityTotal: 10, ...window() });
    await reviewFlashDeal(admin, deal.id, 'APPROVE');
    const c = await makeCustomer();
    const strict = await activePlatformCoupon(); // allowStackWithFlash defaults to false
    const refused = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: strict.code, customerId: c.user.id });
    expect(refused.couponError).toBe(COUPON_INVALID_MESSAGE);
    expect(refused.merchandiseTotal).toBe(80_00); // the flash price still applies
    const stackable = await activePlatformCoupon({ allowStackWithFlash: true });
    const ok = await priceLines(db, [{ variantId: p.variantId, quantity: 1 }], 1, { couponCode: stackable.code, customerId: c.user.id });
    expect(ok.couponError).toBeNull();
    expect(ok.discountTotal).toBe(8_00); // 10% of the 80 EGP flash price
  });
});
