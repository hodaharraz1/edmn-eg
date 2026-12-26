import { randomUUID } from 'node:crypto';
import { beforeAll, describe, expect, it } from 'vitest';
import { eq, sql } from 'drizzle-orm';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { externalDeals } from '@/server/db/schema';
import { claimInvitation, confirmDealReceipt, createProviderDeal, markDealDelivered, releaseDeal, respondToOffer, startDealPayment } from '@/server/modules/deals/service';
import { confirmPayment, startReview, submitProof } from '@/server/modules/payments/service';
import { ensurePaymentSetup, makeAdmin, makeUser, makerRequest, png } from '../helpers/factory';
import type { Actor } from '@/server/core/actor';

/**
 * SERVICES-ANY-01: the services page starts a deal from an everyday kind ("شقة", "صنايعي"…) through the provider path.
 * The existing provider test stops at PAYMENT_PENDING; this one drives both provider-started types to COMPLETED:
 * provider creates → buyer claims the link → accepts the price → pays → a payment reviewer verifies → the provider
 * declares delivery with proof → the buyer confirms → a finance maker requests and a checker releases. Journal debits
 * and credits stay equal throughout.
 */
let admin: Actor;
beforeAll(async () => {
  admin = await makeAdmin();
  await ensurePaymentSetup();
});

const statusOf = async (id: string) => (await db.select().from(externalDeals).where(eq(externalDeals.id, id)))[0];

const ledger = async () => {
  const r = await db.execute<{ dr: string; cr: string }>(sql`select coalesce(sum(debit),0)::text dr, coalesce(sum(credit),0)::text cr from journal_lines`);
  return r.rows[0];
};

async function lifecycle(dealType: 'SERVICE' | 'ADVANCE', title: string, description: string) {
  const provider = customerActor((await makeUser()).id);
  const created = await createProviderDeal(provider, {
    dealType,
    title,
    description,
    unitPrice: '15000',
    deliveryMethod: dealType === 'ADVANCE' ? 'تسليم المفتاح في المعاينة' : 'تنفيذ في الموقع',
    deliverBy: new Date(Date.now() + 7 * 86400_000),
    handoverPlace: dealType === 'ADVANCE' ? 'مدينة نصر، القاهرة' : '',
    inspectionDays: 2,
    details: { fullName: 'مقدم الاتفاق' },
    location: { governorateId: 1, city: 'القاهرة', street: 'شارع عباس العقاد', building: '20' },
    payout: { type: 'INSTAPAY', holderName: 'مقدم الاتفاق', instapayAddress: 'owner@instapay' },
    returnPolicy: { type: 'NONE' },
    acceptTerms: true,
  });
  const buyer = customerActor((await makeUser()).id);
  await claimInvitation(buyer, created.token);
  expect((await statusOf(created.dealId)).status).toBe('OFFER_PENDING_BUYER');

  await respondToOffer(buyer, created.dealId, 1, 'ACCEPT');
  expect((await statusOf(created.dealId)).status).toBe('PAYMENT_PENDING');

  const payment = await startDealPayment(buyer, created.dealId, 'INSTAPAY');
  const { submission } = await submitProof(buyer, payment.id, { claimedAmount: String(payment.amountDue / 100), clientKey: randomUUID() }, { data: await png(), name: 'proof.png' });
  await startReview(await makeAdmin(['PAYMENT_REVIEWER']), payment.id);
  await confirmPayment(admin, payment.id, submission.id);
  expect((await statusOf(created.dealId)).status).toBe('ACTIVE');

  // The buyer cannot confirm before anything was delivered.
  await expect(confirmDealReceipt(buyer, created.dealId)).rejects.toThrow();
  if (dealType === 'ADVANCE') {
    // A deposit is released against the agreed handover moment: declaring it earlier is refused…
    await expect(markDealDelivered(provider, created.dealId, 'تم التسليم زي ما اتفقنا', [{ data: await png(), name: 'handover.png' }])).rejects.toThrow('لسه مجاش');
    // …so the clock is moved to the handover (the moment the parties agreed on has come).
    await db.update(externalDeals).set({ handoverAt: new Date(Date.now() - 60_000) }).where(eq(externalDeals.id, created.dealId));
  }
  await markDealDelivered(provider, created.dealId, 'تم التسليم زي ما اتفقنا', [{ data: await png(), name: 'handover.png' }]);
  expect((await statusOf(created.dealId)).status).toBe('BUYER_CONFIRMATION_PENDING');

  await confirmDealReceipt(buyer, created.dealId);
  expect((await statusOf(created.dealId)).status).toBe('BUYER_CONFIRMED_RECEIPT');

  const d = await statusOf(created.dealId);
  const payout = d.sellerReceives!;
  await makerRequest('DEAL_RELEASE', created.dealId, payout);
  await releaseDeal(admin, created.dealId, { expectedPayout: payout, reason: 'المشتري أكد الاستلام' });
  expect((await statusOf(created.dealId)).status).toBe('COMPLETED');
}

describe('SAFE-DEALS — a provider-started deal from the services page, start to finish', () => {
  it('ADVANCE: a deposit on an apartment is held, then released after the handover is confirmed', async () => {
    await lifecycle('ADVANCE', 'عربون شقة', 'عربون حجز شقة إيجار في مدينة نصر لحد المعاينة واستلام المفتاح');
    const { dr, cr } = await ledger();
    expect(dr).toBe(cr);
  });

  it('SERVICE: a tradesman job is paid into escrow and released after the buyer confirms', async () => {
    await lifecycle('SERVICE', 'صنايعي وتشطيب', 'تشطيب حمام كامل سباكة وسيراميك حسب المعاينة والاتفاق');
    const { dr, cr } = await ledger();
    expect(dr).toBe(cr);
  });
});
