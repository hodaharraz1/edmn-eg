import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { externalDeals } from '@/server/db/schema';
import { confirmDealReceipt, createDeal, expireUnpaidDeals, inviteSeller, markDealDelivered, releaseDeal, reportNotReceived, respondToOffer, saveDealStep, startDealPayment, submitSellerOffer, claimInvitation } from '@/server/modules/deals/service';
import { confirmPayment, startReview, submitProof } from '@/server/modules/payments/service';
import { ensurePaymentSetup, makeAdmin, makeUser, makerRequest, png } from '../helpers/factory';
import { resolveDispute } from '@/server/modules/postpurchase/disputes';
import type { Actor } from '@/server/core/actor';

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

const statusOf = async (id: string) => (await db.select().from(externalDeals).where(eq(externalDeals.id, id)))[0];

/** Drive a SERVICE/ADVANCE deal to OFFER_PENDING_BUYER (buyer-initiated, same as the PRODUCT path). */
async function dealUntilOffer(dealType: 'SERVICE' | 'ADVANCE', extraStep3: Record<string, unknown> = {}) {
  const buyer = customerActor((await makeUser()).id);
  const seller = customerActor((await makeUser()).id);
  const deal = await createDeal(buyer, { title: 'تصميم شعار لمشروع صغير', description: 'تصميم شعار احترافي مع ملفات المصدر', condition: 'NEW', quantity: 1, dealType });
  await saveDealStep(buyer, deal.id, 2, { unitPrice: '4000' });
  await saveDealStep(buyer, deal.id, 3, { deliveryMethod: 'تسليم ملفات أونلاين', deliveryDeadline: new Date(Date.now() + 3 * 86400_000), inspectionDays: 2, ...extraStep3 });
  await saveDealStep(buyer, deal.id, 5, { loc_governorateId: '1', loc_building: '12', loc_city: 'القاهرة', loc_street: 'شارع التحرير' });
  const { link } = await inviteSeller(buyer, deal.id, true);
  await claimInvitation(seller, link.split('/').pop()!);
  const { version } = await submitSellerOffer(
    seller,
    deal.id,
    {
      details: { fullName: 'مقدم خدمة' },
      location: { governorateId: 2, city: 'الجيزة', street: 'شارع الهرم', building: '12' },
      payout: { type: 'INSTAPAY', holderName: 'مقدم خدمة', instapayAddress: 'svc@instapay' },
      offer: { shippingFee: '0', deliveryMethod: 'تسليم ملفات أونلاين', deliveryMinDays: 1, deliveryMaxDays: 3, processingDays: 1, defects: 'لا يوجد' },
      returnPolicy: { type: 'NONE' },
    },
    true,
  );
  return { buyer, seller, deal, version };
}

/** Drive it all the way to ACTIVE (payment confirmed). */
async function activeDeal(dealType: 'SERVICE' | 'ADVANCE', extraStep3: Record<string, unknown> = {}) {
  const ctx = await dealUntilOffer(dealType, extraStep3);
  await respondToOffer(ctx.buyer, ctx.deal.id, ctx.version, 'ACCEPT');
  const p = await startDealPayment(ctx.buyer, ctx.deal.id, 'INSTAPAY');
  const { submission } = await submitProof(ctx.buyer, p.id, { claimedAmount: String(p.amountDue / 100), clientKey: randomUUID() }, { data: await png(), name: 'p.png' });
  await startReview(await makeAdmin(['PAYMENT_REVIEWER']), p.id);
  await confirmPayment(admin, p.id, submission.id);
  return ctx;
}

describe('SAFE-DEALS — SERVICE without a handover code', () => {
  it('a documented declaration is the delivery evidence, the buyer confirms, and the admin can release', async () => {
    const { buyer, seller, deal } = await activeDeal('SERVICE');
    // The seller cannot declare delivery without a note and a proof file.
    await expect(markDealDelivered(seller, deal.id, 'تم', [])).rejects.toThrow();
    await markDealDelivered(seller, deal.id, 'تم تسليم ملفات الشعار النهائية', [{ data: await png(), name: 'delivery.png' }]);

    const delivered = await statusOf(deal.id);
    expect(delivered.deliveredAt).not.toBeNull();
    expect(delivered.deliveryBasis).toBe('SELLER_DECLARED');
    // The declaration opens the buyer window immediately: the deal never sits in ACTIVE waiting for an OTP.
    expect(delivered.status).toBe('BUYER_CONFIRMATION_PENDING');
    expect(delivered.buyerResponseDueAt).not.toBeNull();
    expect(delivered.handoverVerifiedAt).toBeNull();

    await confirmDealReceipt(buyer, deal.id);
    expect((await statusOf(deal.id)).status).toBe('BUYER_CONFIRMED_RECEIPT');

    const d = await statusOf(deal.id);
    const payout = d.buyerPays! - d.pendingBuyerRefund - Math.min(d.feeAmount, d.buyerPays! - d.pendingBuyerRefund);
    // Release is dual control: a maker request first, then the checker (same as the PRODUCT full path).
    await makerRequest('DEAL_RELEASE', deal.id, payout);
    await releaseDeal(admin, deal.id, { expectedPayout: payout, reason: 'المشتري أكد استلام الخدمة' });
    expect((await statusOf(deal.id)).status).toBe('COMPLETED');
  });

  it('PRODUCT is unchanged: a shipment does not start the window, only a verified code does', async () => {
    const buyer = customerActor((await makeUser()).id);
    const seller = customerActor((await makeUser()).id);
    const deal = await createDeal(buyer, { title: 'هاتف مستعمل', description: 'هاتف بحالة جيدة جدا ومعاه العلبة', condition: 'USED', quantity: 1 });
    await saveDealStep(buyer, deal.id, 2, { unitPrice: '9000' });
    await saveDealStep(buyer, deal.id, 3, { deliveryMethod: 'تسليم يد بيد', deliveryDeadline: new Date(Date.now() + 3 * 86400_000), inspectionDays: 2 });
    await saveDealStep(buyer, deal.id, 5, { loc_governorateId: '1', loc_building: '12', loc_city: 'القاهرة', loc_street: 'شارع التحرير' });
    const { link } = await inviteSeller(buyer, deal.id, true);
    await claimInvitation(seller, link.split('/').pop()!);
    const { version } = await submitSellerOffer(
      seller,
      deal.id,
      {
        details: { fullName: 'بائع' },
        location: { governorateId: 2, city: 'الجيزة', street: 'شارع الهرم', building: '12' },
        payout: { type: 'INSTAPAY', holderName: 'بائع', instapayAddress: 'p@instapay' },
        offer: { shippingFee: '0', deliveryMethod: 'تسليم يد بيد', deliveryMinDays: 1, deliveryMaxDays: 3, processingDays: 1, defects: 'لا يوجد' },
        returnPolicy: { type: 'NONE' },
      },
      true,
    );
    await respondToOffer(buyer, deal.id, version, 'ACCEPT');
    const p = await startDealPayment(buyer, deal.id, 'INSTAPAY');
    const { submission } = await submitProof(buyer, p.id, { claimedAmount: String(p.amountDue / 100), clientKey: randomUUID() }, { data: await png(), name: 'p.png' });
    await startReview(await makeAdmin(['PAYMENT_REVIEWER']), p.id);
    await confirmPayment(admin, p.id, submission.id);

    await markDealDelivered(seller, deal.id, 'تم الشحن');
    const shipped = await statusOf(deal.id);
    expect(shipped.status).toBe('DELIVERED');
    expect(shipped.buyerResponseDueAt).toBeNull();
    // No OTP means no confirmation and no release.
    await expect(confirmDealReceipt(buyer, deal.id)).rejects.toThrow();
  });
});

describe('SAFE-DEALS — a seller who never delivers cannot freeze the money', () => {
  it('the buyer can report non-delivery from ACTIVE only after deliverBy + grace', async () => {
    const { buyer, deal } = await activeDeal('SERVICE');
    await expect(reportNotReceived(buyer, deal.id, 'مفيش أي تسليم لحد دلوقتي')).rejects.toThrow();
    // Move the agreed deadline into the past (as if the grace period had elapsed).
    await db.update(externalDeals).set({ deliveryDeadline: new Date(Date.now() - 48 * 3600_000) }).where(eq(externalDeals.id, deal.id));
    const result = await reportNotReceived(buyer, deal.id, 'مفيش أي تسليم لحد دلوقتي');
    expect(result.conflict).toBe(false);
    expect((await statusOf(deal.id)).status).toBe('DISPUTED');
  });

  it('a non-delivery dispute decided for the seller stays payable without a declaration', async () => {
    const { buyer, deal } = await activeDeal('SERVICE');
    await db.update(externalDeals).set({ deliveryDeadline: new Date(Date.now() - 48 * 3600_000) }).where(eq(externalDeals.id, deal.id));
    const { dispute } = await reportNotReceived(buyer, deal.id, 'مفيش أي تسليم لحد دلوقتي');
    await resolveDispute(await makeAdmin(['DISPUTE_OFFICER']), dispute.id, { decision: 'RELEASE_TO_SELLER', reasonCode: 'DELIVERED_OFF_PLATFORM', note: 'الأدلة تثبت إن الخدمة اتسلمت خارج المنصة' });
    const d = await statusOf(deal.id);
    expect(d.status).toBe('ENTITLED_AWAITING_RELEASE');
    expect(d.receiptBasis).toBe('DISPUTE_DECISION');
    expect(d.deliveryBasis).toBeNull();
    const payout = d.buyerPays! - d.pendingBuyerRefund - Math.min(d.feeAmount, d.buyerPays! - d.pendingBuyerRefund);
    await makerRequest('DEAL_RELEASE', deal.id, payout);
    await releaseDeal(admin, deal.id, { expectedPayout: payout, reason: 'تنفيذ قرار النزاع لصالح مقدم الخدمة' });
    expect((await statusOf(deal.id)).status).toBe('COMPLETED');
  });

  it('PRODUCT still refuses that report from ACTIVE', async () => {
    const { buyer, deal } = await dealUntilOffer('SERVICE');
    // A PRODUCT deal in the same shape: the escalation rule must not apply to it.
    await db.update(externalDeals).set({ dealType: 'PRODUCT', status: 'ACTIVE', deliveryDeadline: new Date(Date.now() - 48 * 3600_000) }).where(eq(externalDeals.id, deal.id));
    await expect(reportNotReceived(buyer, deal.id, 'مفيش أي تسليم لحد دلوقتي')).rejects.toThrow();
  });
});

describe('SAFE-DEALS — unpaid deals expire', () => {
  it('cancels a SERVICE deal that accepted terms and never paid', async () => {
    const { deal } = await dealUntilOffer('SERVICE');
    await db.update(externalDeals).set({ status: 'PAYMENT_PENDING', acceptedAt: new Date(Date.now() - 96 * 3600_000) }).where(eq(externalDeals.id, deal.id));
    await expireUnpaidDeals();
    expect((await statusOf(deal.id)).status).toBe('CANCELLED');
  });

  it('never touches a PRODUCT deal, a deal with a payment under review, or a fresh window', async () => {
    const paid = await dealUntilOffer('SERVICE');
    await db.update(externalDeals).set({ status: 'PAYMENT_PENDING', acceptedAt: new Date(Date.now() - 96 * 3600_000) }).where(eq(externalDeals.id, paid.deal.id));
    const p = await startDealPayment(paid.buyer, paid.deal.id, 'INSTAPAY');
    await submitProof(paid.buyer, p.id, { claimedAmount: String(p.amountDue / 100), clientKey: randomUUID() }, { data: await png(), name: 'p.png' });

    const product = await dealUntilOffer('SERVICE');
    await db.update(externalDeals).set({ status: 'PAYMENT_PENDING', dealType: 'PRODUCT', acceptedAt: new Date(Date.now() - 96 * 3600_000) }).where(eq(externalDeals.id, product.deal.id));

    const fresh = await dealUntilOffer('SERVICE');
    await db.update(externalDeals).set({ status: 'PAYMENT_PENDING', acceptedAt: new Date() }).where(eq(externalDeals.id, fresh.deal.id));

    await expireUnpaidDeals();
    expect((await statusOf(paid.deal.id)).status).not.toBe('CANCELLED');
    expect((await statusOf(product.deal.id)).status).toBe('PAYMENT_PENDING');
    expect((await statusOf(fresh.deal.id)).status).toBe('PAYMENT_PENDING');
  });
});
