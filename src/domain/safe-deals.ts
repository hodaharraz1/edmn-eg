import { DEAL_TYPES, type DealType } from './machines';

/**
 * SAFE-DEALS: pure rules for the non-physical protected-deal types.
 *
 * A PRODUCT deal keeps the physical handover OTP: the buyer hands the code to the courier/seller and
 * only a verified code is delivery evidence. A SERVICE (online work) or ADVANCE (down payment on a
 * custom job) has no physical handover, so the OTP can never be verified and the deal would sit in
 * ACTIVE forever with the money held. Those two types use a documented seller declaration instead,
 * and this module holds every timing/eligibility rule so it can be unit-tested without a database.
 *
 * Nothing here changes PRODUCT behaviour: every branch that returns a PRODUCT answer reproduces the
 * pre-existing values exactly (`max(24h, inspectionDays)` after a verified OTP, no escalation, no
 * dispute-window cut-off).
 */

export type { DealType };
export { DEAL_TYPES };

/** PRODUCT buyer response window floor (hours) — unchanged from the original implementation. */
export const PRODUCT_RESPONSE_HOURS = 24;
/** Fallback for the configurable SERVICE/ADVANCE window when the setting is missing. */
export const DEFAULT_RESPONSE_WINDOW_HOURS = 48;
/** Fallback for the grace period after `deliverBy` before the buyer may report non-delivery. */
export const DEFAULT_DELIVERY_GRACE_HOURS = 24;

const HOUR_MS = 3_600_000;

/** PRODUCT keeps the OTP handover; the other two types never have a code to verify. */
export const usesHandoverOtp = (dealType: DealType): boolean => dealType === 'PRODUCT';

/** The delivery basis a deal of this type must carry before its funds can be released. */
export function requiredDeliveryBasis(dealType: DealType): 'OTP_VERIFIED' | 'SELLER_DECLARED' {
  return usesHandoverOtp(dealType) ? 'OTP_VERIFIED' : 'SELLER_DECLARED';
}

/** A release must be backed by the basis its type requires — never the other type's evidence. */
export function releaseBasisMatches(dealType: DealType, deliveryBasis: string | null | undefined): boolean {
  return deliveryBasis === requiredDeliveryBasis(dealType);
}

export interface ResponseWindowInput {
  dealType: DealType;
  /** PRODUCT: when the OTP handover was verified. SERVICE/ADVANCE: never used. */
  handoverVerifiedAt: Date | null;
  /** When the seller declared delivery (SERVICE/ADVANCE). */
  deliveredAt: Date | null;
  /** ADVANCE only: the agreed handover moment; the window can never start before it. */
  handoverAt: Date | null;
  inspectionDays: number;
  /** `safeDeals.responseWindowHours` (SERVICE/ADVANCE only). */
  responseWindowHours: number;
}

/**
 * The buyer's response deadline.
 * PRODUCT : handoverVerifiedAt + max(24h, inspectionDays)  — identical to the original job.
 * SERVICE : deliveredAt + responseWindowHours
 * ADVANCE : max(deliveredAt, handoverAt) + responseWindowHours
 * Returns null when the anchor that starts the window has not happened yet.
 */
export function dealResponseDueAt(i: ResponseWindowInput): Date | null {
  if (i.dealType === 'PRODUCT') {
    if (!i.handoverVerifiedAt) return null;
    const hours = Math.max(PRODUCT_RESPONSE_HOURS, i.inspectionDays * 24);
    return new Date(i.handoverVerifiedAt.getTime() + hours * HOUR_MS);
  }
  if (!i.deliveredAt) return null;
  let anchor = i.deliveredAt.getTime();
  if (i.dealType === 'ADVANCE' && i.handoverAt) anchor = Math.max(anchor, i.handoverAt.getTime());
  return new Date(anchor + Math.max(1, i.responseWindowHours) * HOUR_MS);
}

export interface EscalationInput {
  dealType: DealType;
  /** The agreed last moment for delivery (`deliveryDeadline`; for ADVANCE it mirrors `handoverAt`). */
  deliveryDeadline: Date | null;
  handoverAt: Date | null;
  graceHours: number;
}

/**
 * When a buyer may escalate "I never received it" from an ACTIVE deal. PRODUCT returns null: its
 * escalation path stays exactly as it was (only after DELIVERED).
 */
export function deliveryEscalationAt(i: EscalationInput): Date | null {
  if (i.dealType === 'PRODUCT') return null;
  const deadline = i.dealType === 'ADVANCE' ? (i.handoverAt ?? i.deliveryDeadline) : i.deliveryDeadline;
  if (!deadline) return null;
  return new Date(deadline.getTime() + Math.max(0, i.graceHours) * HOUR_MS);
}

export interface NotReceivedInput {
  dealType: DealType;
  status: string;
  deliveredAt: Date | null;
  escalationAt: Date | null;
  now: Date;
}

/**
 * May this buyer open a non-delivery claim right now, before the deal ever reached DELIVERED?
 * Only SERVICE/ADVANCE, only from ACTIVE, only when the seller never declared delivery, and only
 * after `deliverBy + grace`.
 */
export function canEscalateNotReceived(i: NotReceivedInput): boolean {
  if (i.dealType === 'PRODUCT') return false;
  if (i.status !== 'ACTIVE') return false;
  if (i.deliveredAt) return false;
  if (!i.escalationAt) return false;
  return i.now.getTime() >= i.escalationAt.getTime();
}

export interface DisputeWindowInput {
  dealType: DealType;
  buyerResponseDueAt: Date | null;
  now: Date;
}

/**
 * Whether a BUYER dispute is still inside the response window. PRODUCT is always true (its dispute
 * path is unchanged); SERVICE/ADVANCE close it once `buyerResponseDueAt` has passed, so a timeout
 * entitlement cannot be reopened forever.
 */
export function buyerDisputeWindowOpen(i: DisputeWindowInput): boolean {
  if (i.dealType === 'PRODUCT') return true;
  if (!i.buyerResponseDueAt) return true;
  return i.now.getTime() <= i.buyerResponseDueAt.getTime();
}

/** SERVICE/ADVANCE must carry a note and at least one proof file; PRODUCT keeps the OTP flow. */
export function deliveryDeclarationProblem(dealType: DealType, note: string, proofCount: number): string | null {
  if (usesHandoverOtp(dealType)) return null;
  if (note.trim().length < 5) return 'اكتب وصف قصير للتسليم (٥ أحرف على الأقل)';
  if (proofCount < 1) return 'ارفع إثبات واحد على الأقل للتسليم';
  return null;
}

/**
 * The fee split must add up to the total fee to the piastre. The pricing engine already rounds as
 * TOTAL_HALF_UP → BUYER_HALF_UP → SELLER_REMAINDER, so the odd piastre always lands on the seller.
 */
export function feeSplitBalances(buyerFee: number, sellerFee: number, feeAmount: number): boolean {
  return buyerFee + sellerFee === feeAmount;
}

/** Above the release threshold the payee must have an approved identity before the payout. */
export function kycReleaseRequired(receives: number, threshold: number, identityApproved: boolean): boolean {
  return receives > threshold && !identityApproved;
}

/* ─────────────── SERVICE/ADVANCE commission ─────────────── */

export const COMMISSION_PAYERS = ['SELLER', 'BUYER', 'SPLIT'] as const;
export type CommissionPayer = (typeof COMMISSION_PAYERS)[number];

export interface CommissionSplit {
  bps: number;
  payer: CommissionPayer;
  /** Whole fee in piastres. */
  total: number;
  buyer: number;
  seller: number;
}

/**
 * The SERVICE/ADVANCE fee is a percentage set per type, and the side that pays it is a setting too.
 * Rounding follows the same rule the pricing engine already uses: the total rounds half-up, the buyer's
 * share rounds half-up, and the seller always carries the odd piastre — so buyer + seller === total.
 */
export function splitCommission(amount: number, bps: number, payer: CommissionPayer): CommissionSplit {
  const safeBps = Math.max(0, Math.min(5000, Math.trunc(bps)));
  const total = Math.max(0, Math.round((amount * safeBps) / 10000));
  const buyer = payer === 'BUYER' ? total : payer === 'SPLIT' ? Math.round(total / 2) : 0;
  return { bps: safeBps, payer, total, buyer, seller: total - buyer };
}
