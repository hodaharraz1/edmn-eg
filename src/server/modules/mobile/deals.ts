import { asc, eq, sql } from 'drizzle-orm';
import { requireUser, type Actor } from '@/server/core/actor';
import { forbidden } from '@/server/core/errors';
import { db } from '@/server/db/client';
import { dealTermsVersions } from '@/server/db/schema';
import { dealAllowedActions, type DealRole } from '@/server/modules/allowed-actions';
import { dealMessagingAvailable } from '@/server/modules/messaging/service';
import {
  addDealPhotos,
  cancelDeal,
  claimInvitation,
  confirmDealReceipt,
  createDeal,
  createProviderDeal,
  dealGraph,
  dealRef,
  dealsForUser,
  inviteSeller,
  markDealDelivered,
  refreshInvitation,
  regenerateDeliveryOtp,
  rejectInvitation,
  reportDeal,
  reportNotReceived,
  respondToChangeRequest,
  respondToOffer,
  revealDeliveryOtpForBuyer,
  revokeInvitation,
  saveDealStep,
  startDealPayment,
  submitSellerOffer,
  verifyDeliveryOtp,
} from '@/server/modules/deals/service';
import { type PaymentMethodCode } from '@/domain/machines';
import { canEscalateNotReceived, deliveryEscalationAt } from '@/domain/safe-deals';
import { getSetting } from '@/server/modules/settings';

type Upload = { data: Buffer; name: string };

/**
 * Protected Deal (أضمن صفقة) for the Customer App — an escrow between two parties OUTSIDE the marketplace. The buyer
 * creates the deal and invites the seller by link; the seller joins, makes an offer; both agree; the buyer pays
 * (manual transfer reviewed by EDMN); the seller ships; the buyer gives the delivery code / confirms receipt; EDMN
 * releases or refunds. The app never releases or refunds money — those are staff (Maker/Checker) actions.
 */

export async function myDeals(actor: Actor) {
  const userId = requireUser(actor);
  const rows = await dealsForUser(userId);
  return {
    items: rows.map((d) => {
      // SAFE-DEALS: before a provider link is claimed the creator is stored as buyerId, so the role comes
      // from `initiatedBy` + `initiatorUserId` until the two sides have actually swapped.
      const preClaim = d.status === 'DRAFT' || d.status === 'INVITED';
      const role: DealRole = preClaim && d.initiatedBy === 'SELLER' ? ((d.initiatorUserId ?? d.buyerId) === userId ? 'SELLER' : 'BUYER') : d.buyerId === userId ? 'BUYER' : 'SELLER';
      return {
        id: d.id,
        ref: dealRef(d.number),
        title: d.title,
        status: d.status,
        role,
        counterparty: d.buyerId === userId ? (d.sellerFullName ?? d.sellerName ?? null) : null,
        totalPiastres: d.buyerPays ?? d.totalAmount ?? null,
        createdAt: d.createdAt.toISOString(),
        dealType: d.dealType,
        initiatedBy: d.initiatedBy,
      };
    }),
  };
}

/** Full deal view for one party: terms, money breakdown (server), timeline data and allowed actions. */
export async function dealView(actor: Actor, dealId: string) {
  const g = await dealGraph(actor, dealId);
  if (g.role === 'ADMIN') throw forbidden(); // staff use the admin console, not the Customer App
  const d = g.deal;
  const role = g.role as 'BUYER' | 'SELLER';
  const versions = await db.select().from(dealTermsVersions).where(eq(dealTermsVersions.dealId, d.id)).orderBy(asc(dealTermsVersions.version));
  const latest = versions.at(-1) ?? null;
  // SAFE-DEALS: the escalation rule needs server time and the configured grace period, never a client clock.
  const [{ now: dbNow }] = (await db.execute<{ now: Date }>(sql`select now() as now`)).rows;
  const graceHours = await getSetting('safeDeals.deliveryGraceHours');
  const loc = (l: typeof g.buyerLocation) => (l ? { governorateId: l.governorateId, city: l.city, street: l.street, building: l.building ?? null, landmark: l.landmark ?? null } : null);
  return {
    id: d.id,
    ref: g.ref,
    role,
    status: d.status,
    wizardStep: d.wizardStep,
    title: d.title,
    description: d.description,
    condition: d.condition,
    quantity: d.quantity,
    sourceUrl: d.sourceUrl,
    deliveryMethod: d.deliveryMethod,
    deliveryDeadline: d.deliveryDeadline?.toISOString() ?? null,
    inspectionDays: d.inspectionDays,
    customTerms: d.customTerms,
    buyerName: g.buyerName,
    sellerName: d.sellerFullName ?? null,
    /** Server-computed money (piastres): the agreed (frozen) price, else the pending offer's price, else the estimate. */
    money: dealMoney(d, latest),
    terms: {
      currentVersion: latest?.version ?? null,
      latestStatus: latest?.status ?? null,
      latestProposedBy: latest?.proposedBy ?? null,
      latestMessage: latest?.message ?? null,
      history: versions.map((v) => ({ version: v.version, proposedBy: v.proposedBy, status: v.status, message: v.message, createdAt: v.createdAt.toISOString(), terms: (v.terms ?? {}) as Record<string, unknown> })),
    },
    payment: g.payment ? { id: g.payment.id, status: g.payment.status, amountDuePiastres: g.payment.amountDue, isTest: g.payment.isTest } : null,
    evidenceCount: g.evidence.length,
    payout: g.payout && role === 'SELLER' ? { status: g.payout.status } : null,
    buyerLocation: loc(g.buyerLocation),
    sellerLocation: loc(g.sellerLocation),
    handoverVerified: !!d.handoverVerifiedAt,
    dealType: d.dealType,
    initiatedBy: d.initiatedBy,
    deliveryBasis: d.deliveryBasis,
    deliveredAt: d.deliveredAt?.toISOString() ?? null,
    handoverAt: d.handoverAt?.toISOString() ?? null,
    handoverPlace: d.handoverPlace,
    buyerResponseDueAt: d.buyerResponseDueAt?.toISOString() ?? null,
    financialHold: !!d.financialHold,
    createdAt: d.createdAt.toISOString(),
    allowedActions: [
      ...dealAllowedActions({
        status: d.status,
        role,
        handoverVerified: !!d.handoverVerifiedAt,
        dealType: d.dealType,
        delivered: !!d.deliveredAt,
        canEscalateNotReceived: canEscalateNotReceived({
          dealType: d.dealType,
          status: d.status,
          deliveredAt: d.deliveredAt,
          escalationAt: deliveryEscalationAt({ dealType: d.dealType, deliveryDeadline: d.deliveryDeadline, handoverAt: d.handoverAt, graceHours }),
          now: dbNow,
        }),
      }),
      ...(dealMessagingAvailable(d) ? ['MESSAGE'] : []),
    ],
  };
}

type Price = { unitPrice: number; goodsTotal?: number; shippingFee: number; totalAmount: number; buyerFee?: number; sellerFee?: number; buyerPays: number; sellerReceives: number };

/**
 * Before both parties agree the deal row holds an INDICATIVE quote (fees not yet split); each seller offer carries its
 * own server price; on acceptance the row is frozen with the split fees. The app shows exactly one of these and says
 * which — it never adds anything up itself.
 */
function dealMoney(d: Awaited<ReturnType<typeof dealGraph>>['deal'], latest: typeof dealTermsVersions.$inferSelect | null) {
  if (d.agreedVersion != null) {
    return { basis: 'AGREED' as const, unitPricePiastres: d.unitPrice ?? null, shippingFeePiastres: d.shippingFee ?? null, totalPiastres: d.totalAmount ?? null, goodsTotalPiastres: d.totalAmount != null ? d.totalAmount - (d.shippingFee ?? 0) : null, buyerFeePiastres: d.buyerFeeAmount, sellerFeePiastres: d.sellerFeeAmount, buyerPaysPiastres: d.buyerPays ?? null, sellerReceivesPiastres: d.sellerReceives ?? null };
  }
  const offer = latest && latest.status === 'PROPOSED' ? ((latest.terms ?? {}) as { price?: Price }).price : undefined;
  if (offer) {
    return { basis: 'OFFER' as const, unitPricePiastres: offer.unitPrice, shippingFeePiastres: offer.shippingFee, goodsTotalPiastres: offer.goodsTotal ?? offer.totalAmount - offer.shippingFee, totalPiastres: offer.totalAmount, buyerFeePiastres: offer.buyerFee ?? offer.buyerPays - offer.totalAmount, sellerFeePiastres: offer.sellerFee ?? offer.totalAmount - offer.sellerReceives, buyerPaysPiastres: offer.buyerPays, sellerReceivesPiastres: offer.sellerReceives };
  }
  const t = d.totalAmount ?? null;
  return {
    basis: 'INDICATIVE' as const,
    unitPricePiastres: d.unitPrice ?? null,
    shippingFeePiastres: d.shippingFee ?? null,
    goodsTotalPiastres: t != null ? t - (d.shippingFee ?? 0) : null,
    totalPiastres: t,
    buyerFeePiastres: t != null && d.buyerPays != null ? d.buyerPays - t : null,
    sellerFeePiastres: t != null && d.sellerReceives != null ? t - d.sellerReceives : null,
    buyerPaysPiastres: d.buyerPays ?? null,
    sellerReceivesPiastres: d.sellerReceives ?? null,
  };
}

export async function newDeal(actor: Actor, input: Parameters<typeof createDeal>[1]) {
  const d = await createDeal(actor, input);
  return dealView(actor, d.id);
}

/** SAFE-DEALS: start a SERVICE/ADVANCE deal as the provider and get the shareable link. */
export async function providerDeal(actor: Actor, input: Parameters<typeof createProviderDeal>[1]) {
  const r = await createProviderDeal(actor, input);
  return { ...(await dealView(actor, r.dealId)), inviteLink: r.link, inviteToken: r.token };
}

/** A participant reports a problem on the deal (a record only — no money moves). */
export async function reportDealView(actor: Actor, dealId: string, input: Parameters<typeof reportDeal>[2]) {
  await reportDeal(actor, dealId, input);
  return dealView(actor, dealId);
}

export async function saveStep(actor: Actor, dealId: string, step: number, input: Record<string, unknown>) {
  await saveDealStep(actor, dealId, step, input);
  return dealView(actor, dealId);
}

export async function addPhotos(actor: Actor, dealId: string, photos: Upload[]) {
  await addDealPhotos(actor, dealId, photos);
  return dealView(actor, dealId);
}

/** The invitation link is a bearer secret the BUYER shares with the seller; returned once, to the buyer only. */
export async function invite(actor: Actor, dealId: string) {
  const r = await inviteSeller(actor, dealId, true);
  return { link: r.link, deal: await dealView(actor, dealId) };
}

export async function refreshInvite(actor: Actor, dealId: string) {
  const r = await refreshInvitation(actor, dealId);
  return { link: r.link, deal: await dealView(actor, dealId) };
}

export async function revokeInvite(actor: Actor, dealId: string) {
  await revokeInvitation(actor, dealId);
  return dealView(actor, dealId);
}

/** The seller opens the link and joins the deal (token from the link; never stored by the app). */
export async function claim(actor: Actor, token: string) {
  const r = (await claimInvitation(actor, token)) as { id?: string; dealId?: string } | string | undefined;
  const dealId = typeof r === 'string' ? r : (r?.dealId ?? r?.id);
  if (!dealId) throw forbidden();
  return dealView(actor, dealId);
}

export async function declineInvitation(actor: Actor, dealId: string, reason: string) {
  await rejectInvitation(actor, { dealId }, reason);
  return myDeals(actor);
}

export async function offer(actor: Actor, dealId: string, input: Parameters<typeof submitSellerOffer>[2]) {
  await submitSellerOffer(actor, dealId, input, true);
  return dealView(actor, dealId);
}

export async function answerOffer(actor: Actor, dealId: string, version: number, decision: 'ACCEPT' | 'REQUEST_CHANGE' | 'REJECT', change?: { returnPolicy?: unknown; message: string }) {
  await respondToOffer(actor, dealId, version, decision, change);
  return dealView(actor, dealId);
}

export async function answerChangeRequest(actor: Actor, dealId: string, version: number, decision: 'ACCEPT' | 'REJECT') {
  await respondToChangeRequest(actor, dealId, version, decision);
  return dealView(actor, dealId);
}

export async function cancel(actor: Actor, dealId: string, reason: string) {
  await cancelDeal(actor, dealId, reason);
  return dealView(actor, dealId);
}

/** Opens (or returns) the deal's manual payment; the app then uses the shared payment screen / receipt upload. */
export async function pay(actor: Actor, dealId: string, method: PaymentMethodCode) {
  const p = await startDealPayment(actor, dealId, method);
  return { paymentId: (p as { id: string }).id, deal: await dealView(actor, dealId) };
}

export async function shipped(actor: Actor, dealId: string, note: string, proof: Upload[]) {
  await markDealDelivered(actor, dealId, note, proof);
  return dealView(actor, dealId);
}

/** Buyer-only: the current delivery code to give the seller at handover (expiry and attempts from the server). */
export async function deliveryCode(actor: Actor, dealId: string) {
  const r = await revealDeliveryOtpForBuyer(actor, dealId);
  return r ? { available: true, code: r.code, expiresAt: r.expiresAt.toISOString(), attemptsLeft: r.attemptsLeft } : { available: false, code: null, expiresAt: null, attemptsLeft: null };
}

export async function newDeliveryCode(actor: Actor, dealId: string) {
  await regenerateDeliveryOtp(actor, dealId);
  return dealView(actor, dealId);
}

/** Seller enters the code the buyer gives at handover (expiry, attempt limit and single use enforced by the service). */
export async function verifyCode(actor: Actor, dealId: string, code: string) {
  await verifyDeliveryOtp(actor, dealId, code);
  return dealView(actor, dealId);
}

export async function confirmReceived(actor: Actor, dealId: string) {
  await confirmDealReceipt(actor, dealId);
  return dealView(actor, dealId);
}

export async function notReceived(actor: Actor, dealId: string, description: string) {
  await reportNotReceived(actor, dealId, description);
  return dealView(actor, dealId);
}
