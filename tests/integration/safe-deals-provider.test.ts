import { beforeAll, describe, expect, it } from 'vitest';
import { eq } from 'drizzle-orm';
import { customerActor } from '@/server/auth/actors';
import { db } from '@/server/db/client';
import { externalDeals, systemSettings } from '@/server/db/schema';
import { claimInvitation, createProviderDeal, respondToOffer, startDealPayment } from '@/server/modules/deals/service';
import { ensurePaymentSetup, makeUser } from '../helpers/factory';

beforeAll(async () => {
  await ensurePaymentSetup();
});

const statusOf = async (id: string) => (await db.select().from(externalDeals).where(eq(externalDeals.id, id)))[0];

async function setSetting(key: string, value: unknown) {
  await db.insert(systemSettings).values({ key, value: value as object }).onConflictDoUpdate({ target: systemSettings.key, set: { value: value as object } });
}

/** A provider starts a SERVICE deal and shares the link. */
async function providerDeal(dealType: 'SERVICE' | 'ADVANCE' = 'SERVICE', extra: Record<string, unknown> = {}) {
  const provider = customerActor((await makeUser()).id);
  const r = await createProviderDeal(provider, {
    dealType,
    title: 'تصميم شعار',
    description: 'تصميم شعار احترافي مع ملفات المصدر والتعديلات',
    unitPrice: '4000',
    deliveryMethod: 'تسليم ملفات أونلاين',
    processingDays: 2,
    deliveryMinDays: 1,
    deliveryMaxDays: 5,
    deliverBy: new Date(Date.now() + 5 * 86400_000),
    inspectionDays: 2,
    details: { fullName: 'مقدم الخدمة' },
    location: { governorateId: 2, city: 'الجيزة', street: 'شارع الهرم', building: '12' },
    payout: { type: 'INSTAPAY', holderName: 'مقدم الخدمة', instapayAddress: 'svc@instapay' },
    returnPolicy: { type: 'NONE' },
    acceptTerms: true,
    ...extra,
  });
  return { provider, dealId: r.dealId, token: r.token };
}

describe('SAFE-DEALS — provider-started deal', () => {
  it('the claimer becomes the buyer, and nothing can be paid before they accept the price', async () => {
    await setSetting('safeDeals.serviceCommissionBps', 500);
    await setSetting('safeDeals.commissionPayer', 'SELLER');
    const { provider, dealId, token } = await providerDeal('SERVICE');
    const claimer = customerActor((await makeUser()).id);

    // The creator cannot claim their own link.
    await expect(claimInvitation(provider, token)).rejects.toThrow();

    await claimInvitation(claimer, token);
    const claimed = await statusOf(dealId);
    expect(claimed.buyerId).toBe(claimer.userId);
    expect(claimed.sellerUserId).toBe(provider.userId);
    // The provider's price is an offer the buyer must accept: never straight to payment.
    expect(claimed.status).toBe('OFFER_PENDING_BUYER');
    await expect(startDealPayment(claimer, dealId, 'INSTAPAY')).rejects.toThrow();

    await respondToOffer(claimer, dealId, 1, 'ACCEPT');
    const accepted = await statusOf(dealId);
    expect(accepted.status).toBe('PAYMENT_PENDING');
    // Commission: 5% of 4,000 EGP on the seller; the buyer pays the price as shown.
    expect(accepted.feeAmount).toBe(20_000);
    expect(accepted.buyerFeeAmount).toBe(0);
    expect(accepted.sellerFeeAmount).toBe(20_000);
    expect(accepted.buyerPays).toBe(400_000);
    expect(accepted.sellerReceives).toBe(380_000);
    expect(accepted.pricingSource).toBe('SAFE_DEALS_SETTINGS');
  });

  it('charges the buyer when the payer setting says BUYER', async () => {
    await setSetting('safeDeals.advanceCommissionBps', 500);
    await setSetting('safeDeals.commissionPayer', 'BUYER');
    const { dealId, token } = await providerDeal('ADVANCE');
    const claimer = customerActor((await makeUser()).id);
    await claimInvitation(claimer, token);
    await respondToOffer(claimer, dealId, 1, 'ACCEPT');
    const d = await statusOf(dealId);
    expect(d.feeAmount).toBe(20_000);
    expect(d.buyerFeeAmount).toBe(20_000);
    expect(d.sellerFeeAmount).toBe(0);
    expect(d.buyerPays).toBe(420_000);
    expect(d.sellerReceives).toBe(400_000);
    // ADVANCE stores the agreed handover moment as the delivery deadline.
    expect(d.handoverAt).not.toBeNull();
    expect(d.deliveryDeadline?.getTime()).toBe(d.handoverAt?.getTime());
  });
});
