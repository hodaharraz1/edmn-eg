import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { externalDeals } from '@/server/db/schema';
import { sellerBalances } from '@/server/modules/finance/ledger';
import { cancelDeal, claimInvitation, confirmDealReceipt, createDeal, deliveryOtpForBuyer, inviteSeller, markDealDelivered, reportNotReceived, respondToOffer, releaseDeal, saveDealStep, startDealPayment, submitSellerOffer, verifyDeliveryOtp } from '@/server/modules/deals/service';
import { confirmPayment, startReview, submitProof } from '@/server/modules/payments/service';
import { ensurePaymentSetup, makeAdmin, makeUser, png, makerRequest } from '../helpers/factory';
import type { Actor } from '@/server/core/actor';

let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

async function dealUntilOffer() {
  const buyer = customerActor((await makeUser()).id);
  const seller = customerActor((await makeUser()).id);
  const deal = await createDeal(buyer, { title: 'هاتف مستعمل من فيسبوك', description: 'هاتف بحالة جيدة جداً ومعاه العلبة', condition: 'USED', quantity: 1 });
  await saveDealStep(buyer, deal.id, 2, { unitPrice: '9000' });
  await saveDealStep(buyer, deal.id, 3, { deliveryMethod: 'تسليم يد بيد', deliveryDeadline: new Date(Date.now() + 3 * 86400_000), inspectionDays: 2 });
  await saveDealStep(buyer, deal.id, 5, { loc_governorateId: '1', loc_building: '12', loc_city: 'القاهرة', loc_street: 'شارع التحرير' });
  const { link } = await inviteSeller(buyer, deal.id, true);
  await claimInvitation(seller, link.split('/').pop()!);
  const { version } = await submitSellerOffer(
    seller,
    deal.id,
    {
      details: { fullName: 'بائع خارجي' },
      location: { governorateId: 2, city: 'الجيزة', street: 'شارع الهرم', building: '12' },
      payout: { type: 'INSTAPAY', holderName: 'بائع خارجي', instapayAddress: 'ext@instapay' },
      offer: { shippingFee: '0', deliveryMethod: 'تسليم يد بيد', deliveryMinDays: 1, deliveryMaxDays: 3, processingDays: 1, defects: 'لا يوجد' },
      returnPolicy: { type: 'NONE' },
    },
    true,
  );
  return { buyer, seller, deal, version };
}

async function activeDeal() {
  const ctx = await dealUntilOffer();
  await respondToOffer(ctx.buyer, ctx.deal.id, ctx.version, 'ACCEPT');
  const p = await startDealPayment(ctx.buyer, ctx.deal.id, 'INSTAPAY');
  const { submission } = await submitProof(ctx.buyer, p.id, { claimedAmount: String(p.amountDue / 100), clientKey: randomUUID() }, { data: await png(), name: 'p.png' });
  await startReview(await makeAdmin(['PAYMENT_REVIEWER']), p.id);
  await confirmPayment(admin, p.id, submission.id);
  return ctx;
}
const statusOf = async (id: string) => (await db.select().from(externalDeals).where(eq(externalDeals.id, id)))[0];

describe('protected deals — full path', () => {
  it('OTP path: a wrong code does not verify; the right code does; money moves only after the buyer confirms', async () => {
    const { buyer, seller, deal } = await activeDeal();
    await markDealDelivered(seller, deal.id, 'تم التسليم يداً بيد');
    await expect(verifyDeliveryOtp(seller, deal.id, '000000000')).rejects.toThrow();
    expect((await statusOf(deal.id)).handoverVerifiedAt).toBeNull();
    // seller cannot release or confirm for the buyer
    await expect(confirmDealReceipt(seller, deal.id)).rejects.toThrow();
    const code = (await deliveryOtpForBuyer(buyer, deal.id))!.testCode!;
    await verifyDeliveryOtp(seller, deal.id, code);
    expect((await statusOf(deal.id)).handoverVerifiedAt).not.toBeNull();
    // nothing is payable before the buyer's own confirmation
    const d0 = await statusOf(deal.id);
    await expect(releaseDeal(admin, deal.id, { expectedPayout: d0.buyerPays! - Math.min(d0.feeAmount, d0.buyerPays!), reason: 'محاولة قبل تأكيد المشتري' })).rejects.toThrow();
    expect((await statusOf(deal.id)).status).not.toBe('COMPLETED');
    await confirmDealReceipt(buyer, deal.id);
    const d = await statusOf(deal.id);
    expect(d.status).toBe('BUYER_CONFIRMED_RECEIPT');
    const payout = d.buyerPays! - Math.min(d.feeAmount, d.buyerPays!);
    await makerRequest('DEAL_RELEASE', deal.id, payout);
    await releaseDeal(admin, deal.id, { expectedPayout: payout, reason: 'إتاحة بعد تأكيد المشتري' });
    expect((await statusOf(deal.id)).status).toBe('COMPLETED');
    void sellerBalances;
  });

  it('cancel: allowed before payment is submitted, refused once the deal is active', async () => {
    const early = await dealUntilOffer();
    await cancelDeal(early.buyer, early.deal.id, 'غيرت رأيي قبل الدفع');
    expect((await statusOf(early.deal.id)).status).toBe('CANCELLED');
    const active = await activeDeal();
    await expect(cancelDeal(active.buyer, active.deal.id, 'محاولة إلغاء بعد الدفع')).rejects.toThrow(/نزاع|الدفع/);
    expect((await statusOf(active.deal.id)).status).toBe('ACTIVE');
    await expect(cancelDeal(active.seller, active.deal.id, 'البائع مش من حقه يلغي')).rejects.toThrow();
  });

  it('dispute: buyer reports not-received after delivery; the deal cannot be released while it is open', async () => {
    const { buyer, seller, deal } = await activeDeal();
    await markDealDelivered(seller, deal.id, 'تم التسليم');
    const r = await reportNotReceived(buyer, deal.id, 'لم أستلم أي شيء من البائع حتى الآن');
    expect(r.dispute).toBeTruthy();
    const d = await statusOf(deal.id);
    expect(d.status).not.toBe('COMPLETED');
    await expect(releaseDeal(admin, deal.id, { expectedPayout: d.buyerPays! - Math.min(d.feeAmount, d.buyerPays!), reason: 'محاولة أثناء النزاع' })).rejects.toThrow();
    expect((await statusOf(deal.id)).status).not.toBe('COMPLETED');
  });
});
