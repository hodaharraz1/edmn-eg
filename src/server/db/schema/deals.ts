import { sql } from 'drizzle-orm';
import { bigint, boolean, check, index, integer, jsonb, pgTable, text, uniqueIndex, uuid } from 'drizzle-orm/pg-core';
import { DEAL_INITIATORS, DEAL_STATUSES, DEAL_TYPES, INVITATION_STATUSES, PAYOUT_TYPES } from '@/domain/machines';
import { createdAt, enumCheck, money, ts, updatedAt } from './_helpers';
import { files } from './files';
import { users } from './identity';

/**
 * External protected deals: a buyer protects a purchase that originated outside the marketplace.
 * Wording is deliberately "protected deal" — EDMN does not claim to be a licensed escrow holder.
 */
export const externalDeals = pgTable(
  'external_deals',
  {
    id: uuid().primaryKey().defaultRandom(),
    number: bigint({ mode: 'number' })
      .notNull()
      .default(sql`nextval('doc_number_seq')`),
    buyerId: uuid()
      .notNull()
      .references(() => users.id),
    status: text({ enum: DEAL_STATUSES }).notNull().default('DRAFT'),
    /** SAFE-DEALS: PRODUCT (physical, handover OTP) · SERVICE (online work) · ADVANCE (down payment). */
    dealType: text({ enum: DEAL_TYPES }).notNull().default('PRODUCT'),
    /** Who created the deal: the payer (original flow) or the provider, whose link the payer claims. */
    initiatedBy: text({ enum: DEAL_INITIATORS }).notNull().default('BUYER'),
    /** The account that created the deal — the provider for a SERVICE/ADVANCE link the payer claims. */
    initiatorUserId: uuid().references(() => users.id),
    wizardStep: integer().notNull().default(1),
    // Step 1 — product
    title: text().notNull(),
    description: text(),
    productCategory: text(),
    condition: text(), // NEW | USED (free for external goods)
    sourceUrl: text(), // where the buyer found it (marketplace/social link) — display only
    quantity: integer().notNull().default(1),
    // Optional buyer-provided contact HINTS for the external seller — never treated as verified identity.
    sellerName: text(),
    sellerPhone: text(),
    sellerEmail: text(),
    // The seller account bound to this deal through the invitation (set once, on claim).
    sellerUserId: uuid().references(() => users.id),
    sellerJoinedAt: ts(),
    // Authoritative seller details, entered by the SELLER (phone copied from their verified account).
    sellerFullName: text(),
    sellerVerifiedPhone: text(),
    sellerContactEmail: text(),
    // Delivery locations: structured address + optional GPS, encrypted (AES-256-GCM) — sensitive PII.
    buyerLocationEnc: text(),
    sellerLocationEnc: text(),
    // Plain governorate ids for shipping calculation (origin = seller, destination = buyer).
    originGovernorateId: integer(),
    destinationGovernorateId: integer(),
    // Seller offer fields (set from the agreed terms version).
    shippingFee: money().notNull().default(0),
    processingDays: integer(),
    /** Immutable once set: the exact terms both parties accepted (DB trigger blocks any later change). */
    /** Marketplace category of the item — selects the used-condition policy when condition = USED. */
    categoryId: uuid(),
    agreedTerms: jsonb().$type<Record<string, unknown>>(),
    agreedVersion: integer(),
    agreedAt: ts(),
    // Delivery handover (OTP). Physical handover evidence only — never acceptance of the goods.
    deliveryAttempt: integer().notNull().default(0),
    handoverVerifiedAt: ts(),
    handoverOtpId: uuid(),
    /** How delivery was evidenced: OTP_VERIFIED (PRODUCT) | SELLER_DECLARED (SERVICE/ADVANCE). */
    deliveryBasis: text(),
    /** ADVANCE only: the agreed handover moment; the buyer response window never starts before it. */
    handoverAt: ts(),
    handoverPlace: text(),
    buyerConfirmedAt: ts(),
    deliveryConflictAt: ts(),
    /** Buyer response window after the verified OTP handover (server time; never restarted). */
    buyerResponseDueAt: ts(),
    /** BUYER_CONFIRMED | TIMEOUT_ENTITLEMENT | DISPUTE_DECISION — entitlement only; release needs Admin approval. */
    receiptBasis: text(),
    entitledAt: ts(),
    /** Refund to the buyer decided by a dispute, to be settled together with the Admin release. */
    pendingBuyerRefund: money().notNull().default(0),
    releaseApprovalId: uuid(),
    /** Operations hold: while true the buyer's confirmation cannot make the payout payable. */
    financialHold: boolean().notNull().default(false),
    // Step 3 — price & terms
    unitPrice: money(),
    totalAmount: money(),
    feeBps: integer().notNull().default(0),
    feeAmount: money().notNull().default(0),
    feePayer: text().notNull().default('SELLER'), // SELLER | BUYER
    buyerPays: money(), // total the buyer transfers
    sellerReceives: money(), // net the seller is paid on completion
    /** Fee-engine split of feeAmount (Fb + Fs = feeAmount). Legacy deals: the whole fee is on feePayer. */
    buyerFeeAmount: money().notNull().default(0),
    sellerFeeAmount: money().notNull().default(0),
    pricingSource: text().notNull().default('LEGACY_SNAPSHOT'),
    pricingVersionId: uuid(),
    pricingSnapshot: jsonb(),
    // Step 4 — delivery expectations
    deliveryMethod: text(),
    deliveryDeadline: ts(),
    inspectionDays: integer().notNull().default(2),
    // Step 5 — custom terms
    customTerms: text(),
    termsVersion: text(),
    // Seller payout destination (captured on acceptance; encrypted)
    sellerPayoutType: text({ enum: PAYOUT_TYPES }),
    sellerPayoutEnc: text(),
    sellerPayoutMasked: text(),
    // Lifecycle
    invitedAt: ts(),
    acceptedAt: ts(),
    activatedAt: ts(),
    deliveredAt: ts(),
    deliveryNote: text(),
    completedAt: ts(),
    cancelledAt: ts(),
    cancelReason: text(),
    createdAt: createdAt(),
    updatedAt: updatedAt(),
  },
  (t) => [
    uniqueIndex('external_deals_number_uq').on(t.number),
    index('external_deals_buyer_idx').on(t.buyerId, t.createdAt),
    index('external_deals_seller_idx').on(t.sellerUserId),
    index('external_deals_status_idx').on(t.status),
    enumCheck('external_deals_status_chk', t.status, DEAL_STATUSES),
    enumCheck('external_deals_type_chk', t.dealType, DEAL_TYPES),
    enumCheck('external_deals_initiator_chk', t.initiatedBy, DEAL_INITIATORS),
    check('external_deals_qty_chk', sql`${t.quantity} between 1 and 10000`),
    check('external_deals_amount_chk', sql`${t.totalAmount} is null or ${t.totalAmount} > 0`),
  ],
);

export const dealInvitations = pgTable(
  'deal_invitations',
  {
    id: uuid().primaryKey().defaultRandom(),
    dealId: uuid()
      .notNull()
      .references(() => externalDeals.id),
    /** sha256 of the random token; the raw token is only in the invitation link */
    tokenHash: text().notNull(),
    status: text({ enum: INVITATION_STATUSES }).notNull().default('PENDING'),
    expiresAt: ts().notNull(),
    /** First time the link was opened (audit INVITATION_OPENED). */
    openedAt: ts(),
    /** The single account this invitation is bound to once a seller claims it. */
    boundUserId: uuid().references(() => users.id),
    boundAt: ts(),
    respondedAt: ts(),
    respondedBy: uuid().references(() => users.id),
    rejectReason: text(),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('deal_invitations_token_uq').on(t.tokenHash),
    index('deal_invitations_deal_idx').on(t.dealId),
    enumCheck('deal_invitations_status_chk', t.status, INVITATION_STATUSES),
  ],
);

export const dealEvidence = pgTable(
  'deal_evidence',
  {
    id: uuid().primaryKey().defaultRandom(),
    dealId: uuid()
      .notNull()
      .references(() => externalDeals.id),
    fileId: uuid()
      .notNull()
      .references(() => files.id),
    kind: text().notNull(), // PRODUCT_PHOTO | DELIVERY_PROOF | OTHER
    uploadedBy: uuid()
      .notNull()
      .references(() => users.id),
    note: text(),
    createdAt: createdAt(),
  },
  (t) => [index('deal_evidence_deal_idx').on(t.dealId)],
);

/**
 * SAFE-DEALS: a participant's report on a deal (abuse / not as described / no delivery). It is a
 * complaint record only — it never moves money. Operations may turn it into a financial hold, and the
 * dispute path stays the only way funds are released or refunded.
 */
export const DEAL_REPORT_REASONS = ['NOT_AS_DESCRIBED', 'NO_DELIVERY', 'ABUSE', 'FRAUD', 'OTHER'] as const;
export type DealReportReason = (typeof DEAL_REPORT_REASONS)[number];
export const DEAL_REPORT_STATUSES = ['OPEN', 'REVIEWED', 'CLOSED'] as const;
export const dealReports = pgTable(
  'deal_reports',
  {
    id: uuid().primaryKey().defaultRandom(),
    dealId: uuid()
      .notNull()
      .references(() => externalDeals.id),
    reporterUserId: uuid()
      .notNull()
      .references(() => users.id),
    reason: text({ enum: DEAL_REPORT_REASONS }).notNull(),
    note: text(),
    status: text({ enum: DEAL_REPORT_STATUSES }).notNull().default('OPEN'),
    reviewedBy: uuid().references(() => users.id),
    reviewedAt: ts(),
    reviewNote: text(),
    createdAt: createdAt(),
  },
  (t) => [
    index('deal_reports_deal_idx').on(t.dealId),
    index('deal_reports_status_idx').on(t.status),
    enumCheck('deal_reports_reason_chk', t.reason, DEAL_REPORT_REASONS),
    enumCheck('deal_reports_status_chk', t.status, DEAL_REPORT_STATUSES),
  ],
);

export const DEAL_PAYOUT_STATUSES = ['PENDING', 'PAID'] as const;
export const dealPayouts = pgTable(
  'deal_payouts',
  {
    id: uuid().primaryKey().defaultRandom(),
    dealId: uuid()
      .notNull()
      .references(() => externalDeals.id),
    payeeUserId: uuid().references(() => users.id),
    amount: money().notNull(),
    status: text({ enum: DEAL_PAYOUT_STATUSES }).notNull().default('PENDING'),
    payoutApprovalId: uuid(),
    paidReference: text(),
    paidProofFileId: uuid().references(() => files.id),
    paidBy: uuid().references(() => users.id),
    paidAt: ts(),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('deal_payouts_deal_uq').on(t.dealId),
    enumCheck('deal_payouts_status_chk', t.status, DEAL_PAYOUT_STATUSES),
    check('deal_payouts_amount_chk', sql`${t.amount} > 0`),
  ],
);

/**
 * Deal terms versions: every seller offer, buyer change request and seller counter-offer is a NEW
 * row (never overwritten). Statuses: PROPOSED → ACCEPTED | REJECTED | SUPERSEDED.
 */
export const DEAL_TERMS_STATUSES = ['PROPOSED', 'ACCEPTED', 'REJECTED', 'SUPERSEDED'] as const;
export const dealTermsVersions = pgTable(
  'deal_terms_versions',
  {
    id: uuid().primaryKey().defaultRandom(),
    dealId: uuid()
      .notNull()
      .references(() => externalDeals.id),
    version: integer().notNull(),
    proposedBy: text().notNull(), // SELLER | BUYER
    proposedByUserId: uuid()
      .notNull()
      .references(() => users.id),
    terms: jsonb().$type<Record<string, unknown>>().notNull(),
    message: text(),
    status: text({ enum: DEAL_TERMS_STATUSES }).notNull().default('PROPOSED'),
    respondedAt: ts(),
    createdAt: createdAt(),
  },
  (t) => [
    uniqueIndex('deal_terms_versions_uq').on(t.dealId, t.version),
    enumCheck('deal_terms_versions_status_chk', t.status, DEAL_TERMS_STATUSES),
    check('deal_terms_versions_by_chk', sql`${t.proposedBy} in ('SELLER','BUYER')`),
  ],
);

/**
 * Delivery OTP: a one-time 6-digit code that the BUYER hands to the seller/courier at physical
 * handover. Only an HMAC of the code is stored (bound to deal + OTP id). `testCodeEnc` is filled only
 * on staging / development so the authenticated buyer can see a clearly-labelled test code while no
 * SMS provider is configured; it is never set in production.
 */
export const DELIVERY_OTP_INVALID_REASONS = ['REGENERATED', 'EXPIRED', 'LOCKED', 'CLOSED'] as const;
export const dealDeliveryOtps = pgTable(
  'deal_delivery_otps',
  {
    id: uuid().primaryKey(),
    dealId: uuid()
      .notNull()
      .references(() => externalDeals.id),
    buyerId: uuid()
      .notNull()
      .references(() => users.id),
    deliveryAttempt: integer().notNull(),
    codeHash: text().notNull(),
    /** 1 = legacy HMAC keyed with SESSION_SECRET (verify-only until expiry); 2 = dedicated DELIVERY_OTP_KEY material. */
    codeHashVersion: integer().notNull().default(1),
    testCodeEnc: text(),
    /**
     * The code sealed for the BUYER's in-app view (AES-256-GCM under the dedicated OTP encryption key, never the data key).
     * The database clears it the moment the code is used or invalidated (trigger edmn_delivery_otp_guard).
     */
    buyerCodeEnc: text(),
    expiresAt: ts().notNull(),
    attempts: integer().notNull().default(0),
    maxAttempts: integer().notNull(),
    lastAttemptAt: ts(),
    usedAt: ts(),
    usedBy: uuid().references(() => users.id),
    invalidatedAt: ts(),
    invalidReason: text({ enum: DELIVERY_OTP_INVALID_REASONS }),
    issuedBy: uuid().references(() => users.id),
    createdAt: createdAt(),
  },
  (t) => [
    index('deal_delivery_otps_deal_idx').on(t.dealId, t.createdAt),
    // At most one usable code per deal at any time.
    uniqueIndex('deal_delivery_otps_active_uq').on(t.dealId).where(sql`${t.usedAt} is null and ${t.invalidatedAt} is null`),
    check('deal_delivery_otps_attempts_chk', sql`${t.attempts} >= 0 and ${t.attempts} <= ${t.maxAttempts}`),
  ],
);
